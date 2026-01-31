import '../models/transaction_model.dart';
import 'compiled_patterns.dart';

class ParsedTransaction {
  final double amount;
  final TransactionType type;
  final String? merchant;
  final String? reference;
  final String? accountLast4;
  final double? balance;
  final double? creditLimit;
  final String smsBody;
  final String sender;
  final int timestamp;
  final String bankName;
  final String? transactionHash;
  final bool isFromCard;
  final String currency;
  final String? fromAccount;
  final String? toAccount;

  ParsedTransaction({
    required this.amount,
    required this.type,
    this.merchant,
    this.reference,
    this.accountLast4,
    this.balance,
    this.creditLimit,
    required this.smsBody,
    required this.sender,
    required this.timestamp,
    required this.bankName,
    this.transactionHash,
    this.isFromCard = false,
    this.currency = "INR",
    this.fromAccount,
    this.toAccount,
  });

  Transaction toTransaction() {
    return Transaction(
      amount: amount,
      merchantName: merchant ?? "Unknown Merchant",
      category: _getDefaultCategory(),
      type: type,
      date: DateTime.fromMillisecondsSinceEpoch(timestamp),
      smsBody: smsBody,
      bankName: bankName,
      accountNumber: accountLast4,
      reference: reference,
      balance: balance,
      creditLimit: creditLimit,
      isFromCard: isFromCard,
      currency: currency,
      fromAccount: fromAccount,
      toAccount: toAccount,
      transactionHash: transactionHash ?? _generateTransactionHash(),
    );
  }

  String _getDefaultCategory() {
    switch (type) {
      case TransactionType.income:
        return 'Income';
      case TransactionType.expense:
        return 'Uncategorized';
      case TransactionType.credit:
        return 'Credit';
      case TransactionType.transfer:
        return 'Transfer';
      case TransactionType.investment:
        return 'Investment';
      case TransactionType.balance_update:
        return 'Balance Update';
    }
  }

  String _generateTransactionHash() {
    final normalizedAmount = amount.toStringAsFixed(2);
    final smsBodyHash = smsBody.hashCode.abs().toString();
    final data = "$sender|$normalizedAmount|$smsBodyHash";
    return data.hashCode.abs().toString();
  }
}

// =====================================
// BASE BANK PARSER
// =====================================
abstract class BankParser {
  String getBankName();
  bool canHandle(String sender);
  ParsedTransaction? parse(String smsBody, String sender, int timestamp);
  
  // Check if sender matches any of the known patterns
  bool matchesSender(String sender, List<String> keywords, List<RegExp> dltPatterns) {
    final upperSender = sender.toUpperCase();
    
    // Direct keyword match
    for (var keyword in keywords) {
      if (upperSender.contains(keyword)) return true;
    }
    
    // DLT pattern match (e.g., VM-HDFCBK, BZ-ICICI)
    for (var pattern in dltPatterns) {
      if (pattern.hasMatch(upperSender)) return true;
    }
    
    return false;
  }

  // Extract amount using compiled patterns
  double? extractAmount(String smsBody) {
    for (var pattern in CompiledPatterns.amountPatterns) {
      final match = pattern.firstMatch(smsBody);
      if (match != null) {
        String amountStr = match.group(1)!.replaceAll(',', '');
        final amount = double.tryParse(amountStr);
        if (amount != null && amount > 0) return amount;
      }
    }
    return null;
  }

  // Extract reference number
  String? extractReference(String smsBody) {
    for (var pattern in CompiledPatterns.refPatterns) {
      final match = pattern.firstMatch(smsBody);
      if (match != null) {
        return match.group(1);
      }
    }
    return null;
  }

  // Extract account number (last 4 digits)
  String? extractAccountNumber(String smsBody) {
    for (var pattern in CompiledPatterns.accountPatterns) {
      final match = pattern.firstMatch(smsBody);
      if (match != null) {
        return match.group(1);
      }
    }
    return null;
  }

  // Extract balance
  double? extractBalance(String smsBody) {
    for (var pattern in CompiledPatterns.balancePatterns) {
      final match = pattern.firstMatch(smsBody);
      if (match != null) {
        String balStr = match.group(1)!.replaceAll(',', '');
        return double.tryParse(balStr);
      }
    }
    return null;
  }

  // Extract merchant name - enhanced version
  String? extractMerchant(String smsBody) {
    // Try VPA with name first (most specific)
    var match = CompiledPatterns.merchantVPAWithName.firstMatch(smsBody);
    if (match != null) {
      return _cleanMerchantName(match.group(1)!);
    }

    // Try "credited to NAME" pattern (for BOI style)
    match = CompiledPatterns.merchantTo.firstMatch(smsBody);
    if (match != null) {
      return _cleanMerchantName(match.group(1)!);
    }

    // Try "from NAME" pattern
    match = CompiledPatterns.merchantFrom.firstMatch(smsBody);
    if (match != null) {
      return _cleanMerchantName(match.group(1)!);
    }

    // Try VPA pattern (extract before @)
    match = CompiledPatterns.merchantVPA.firstMatch(smsBody);
    if (match != null) {
      return _cleanMerchantName(match.group(1)!);
    }

    // Try "at MERCHANT" pattern
    match = CompiledPatterns.merchantAt.firstMatch(smsBody);
    if (match != null) {
      return _cleanMerchantName(match.group(1)!);
    }

    return null;
  }

  // Determine transaction type
  TransactionType determineTransactionType(String smsBody) {
    final lowerBody = smsBody.toLowerCase();
    
    // Check for investment keywords first
    if (_isInvestmentTransaction(lowerBody)) {
      return TransactionType.investment;
    }

    // Debit indicators (expense)
    if (lowerBody.contains('debited') || 
        lowerBody.contains('spent') ||
        lowerBody.contains('paid') ||
        lowerBody.contains('sent') ||
        lowerBody.contains('withdrawn') ||
        lowerBody.contains('purchase')) {
      return TransactionType.expense;
    }

    // Credit indicators (income)
    if (lowerBody.contains('credited') || 
        lowerBody.contains('received') ||
        lowerBody.contains('deposited') ||
        lowerBody.contains('refund') ||
        lowerBody.contains('cashback')) {
      return TransactionType.income;
    }

    // Default to expense if unclear
    return TransactionType.expense;
  }

  bool _isInvestmentTransaction(String lowerBody) {
    for (var keyword in CompiledPatterns.investmentKeywords) {
      if (lowerBody.contains(keyword)) return true;
    }
    return false;
  }

  String _cleanMerchantName(String merchant) {
    merchant = merchant
        .replaceAll(CompiledPatterns.cleanRefSuffix, '')
        .replaceAll(CompiledPatterns.cleanDateSuffix, '')
        .replaceAll(CompiledPatterns.cleanUpiSuffix, '')
        .replaceAll(CompiledPatterns.cleanTimeSuffix, '')
        .replaceAll(CompiledPatterns.cleanPvtLtd, '')
        .replaceAll(CompiledPatterns.cleanLtd, '')
        .replaceAll(CompiledPatterns.cleanTrailingParens, '')
        .replaceAll(RegExp(r'[^\w\s&\-]'), ' ')
        .trim();
    
    // Collapse multiple spaces
    merchant = merchant.replaceAll(RegExp(r'\s+'), ' ');
    
    if (merchant.length > 40) {
      merchant = merchant.substring(0, 40);
    }
    
    return merchant.isEmpty ? "Unknown Merchant" : merchant;
  }

  bool _isCardTransaction(String smsBody) {
    return smsBody.toLowerCase().contains('card');
  }
}

// =====================================
// HDFC BANK PARSER
// =====================================
class HDFCBankParser extends BankParser {
  @override
  String getBankName() => "HDFC Bank";

  @override
  bool canHandle(String sender) {
    return matchesSender(sender, CompiledPatterns.hdfcSenders, CompiledPatterns.hdfcDltPatterns);
  }

  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) {
    final amount = extractAmount(smsBody);
    if (amount == null) return null;

    // HDFC-specific merchant extraction
    String? merchant = _extractHDFCMerchant(smsBody);
    merchant ??= extractMerchant(smsBody);

    return ParsedTransaction(
      amount: amount,
      type: determineTransactionType(smsBody),
      merchant: merchant,
      accountLast4: extractAccountNumber(smsBody),
      balance: extractBalance(smsBody),
      reference: extractReference(smsBody),
      smsBody: smsBody,
      sender: sender,
      timestamp: timestamp,
      bankName: getBankName(),
      isFromCard: _isCardTransaction(smsBody),
    );
  }

  String? _extractHDFCMerchant(String smsBody) {
    // Pattern: "To [MERCHANT] On" or "To [MERCHANT]\nOn" 
    // SMS format: "Sent Rs.1000.00\nFrom HDFC Bank A/C *5410\nTo M S BLENDORA SERVICES PRI\nOn 31/01/26"
    // Use multiLine and dotAll to handle newlines
    final toOnPattern = RegExp(
      r'To\s+(.+?)(?:\s+On\s+\d|\nOn\s+\d)',
      caseSensitive: false,
      multiLine: true,
    );
    var match = toOnPattern.firstMatch(smsBody);
    if (match != null) {
      final merchant = match.group(1)!.trim().replaceAll('\n', ' ').replaceAll(RegExp(r'\s+'), ' ');
      if (merchant.isNotEmpty && merchant.length > 2 && !merchant.toLowerCase().contains('hdfc')) {
        return _cleanMerchantName(merchant);
      }
    }

    // Try HDFC card "At MERCHANT On" pattern
    match = CompiledPatterns.hdfcCardAt.firstMatch(smsBody);
    if (match != null) {
      return _cleanMerchantName(match.group(1)!);
    }

    // Try salary pattern
    match = CompiledPatterns.hdfcSalary.firstMatch(smsBody);
    if (match != null) {
      return 'Salary - ${_cleanMerchantName(match.group(1)!)}';
    }

    // Try Info pattern
    match = CompiledPatterns.hdfcInfo.firstMatch(smsBody);
    if (match != null) {
      final info = match.group(1)!.trim();
      if (info.isNotEmpty && info.toUpperCase() != 'UPI') {
        return _cleanMerchantName(info);
      }
    }

    // Try spent at pattern
    match = CompiledPatterns.hdfcSpentAt.firstMatch(smsBody);
    if (match != null) {
      return _cleanMerchantName(match.group(1)!);
    }

    // Try debit for pattern
    match = CompiledPatterns.hdfcDebitFor.firstMatch(smsBody);
    if (match != null) {
      return _cleanMerchantName(match.group(1)!);
    }

    return null;
  }
}

// =====================================
// ICICI BANK PARSER
// =====================================
class ICICIBankParser extends BankParser {
  @override
  String getBankName() => "ICICI Bank";

  @override
  bool canHandle(String sender) {
    return matchesSender(sender, CompiledPatterns.iciciSenders, CompiledPatterns.iciciDltPatterns);
  }

  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) {
    final amount = extractAmount(smsBody);
    if (amount == null) return null;

    return ParsedTransaction(
      amount: amount,
      type: determineTransactionType(smsBody),
      merchant: extractMerchant(smsBody),
      accountLast4: extractAccountNumber(smsBody),
      balance: extractBalance(smsBody),
      reference: extractReference(smsBody),
      smsBody: smsBody,
      sender: sender,
      timestamp: timestamp,
      bankName: getBankName(),
      isFromCard: _isCardTransaction(smsBody),
    );
  }
}

// =====================================
// SBI BANK PARSER
// =====================================
class SBIBankParser extends BankParser {
  @override
  String getBankName() => "State Bank of India";

  @override
  bool canHandle(String sender) {
    return matchesSender(sender, CompiledPatterns.sbiSenders, CompiledPatterns.sbiDltPatterns);
  }

  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) {
    final amount = extractAmount(smsBody);
    if (amount == null) return null;

    return ParsedTransaction(
      amount: amount,
      type: determineTransactionType(smsBody),
      merchant: extractMerchant(smsBody),
      accountLast4: extractAccountNumber(smsBody),
      balance: extractBalance(smsBody),
      reference: extractReference(smsBody),
      smsBody: smsBody,
      sender: sender,
      timestamp: timestamp,
      bankName: getBankName(),
      isFromCard: _isCardTransaction(smsBody),
    );
  }
}

// =====================================
// AXIS BANK PARSER
// =====================================
class AxisBankParser extends BankParser {
  @override
  String getBankName() => "Axis Bank";

  @override
  bool canHandle(String sender) {
    return matchesSender(sender, CompiledPatterns.axisSenders, CompiledPatterns.axisDltPatterns);
  }

  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) {
    final amount = extractAmount(smsBody);
    if (amount == null) return null;

    return ParsedTransaction(
      amount: amount,
      type: determineTransactionType(smsBody),
      merchant: extractMerchant(smsBody),
      accountLast4: extractAccountNumber(smsBody),
      balance: extractBalance(smsBody),
      reference: extractReference(smsBody),
      smsBody: smsBody,
      sender: sender,
      timestamp: timestamp,
      bankName: getBankName(),
      isFromCard: _isCardTransaction(smsBody),
    );
  }
}

// =====================================
// KOTAK BANK PARSER
// =====================================
class KotakBankParser extends BankParser {
  @override
  String getBankName() => "Kotak Bank";

  @override
  bool canHandle(String sender) {
    return matchesSender(sender, CompiledPatterns.kotakSenders, CompiledPatterns.kotakDltPatterns);
  }

  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) {
    final amount = extractAmount(smsBody);
    if (amount == null) return null;

    return ParsedTransaction(
      amount: amount,
      type: determineTransactionType(smsBody),
      merchant: extractMerchant(smsBody),
      accountLast4: extractAccountNumber(smsBody),
      balance: extractBalance(smsBody),
      reference: extractReference(smsBody),
      smsBody: smsBody,
      sender: sender,
      timestamp: timestamp,
      bankName: getBankName(),
      isFromCard: _isCardTransaction(smsBody),
    );
  }
}

// =====================================
// BOI (BANK OF INDIA) PARSER
// =====================================
class BOIBankParser extends BankParser {
  @override
  String getBankName() => "Bank of India";

  @override
  bool canHandle(String sender) {
    return matchesSender(sender, CompiledPatterns.boiSenders, CompiledPatterns.boiDltPatterns);
  }

  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) {
    final amount = extractAmount(smsBody);
    if (amount == null) return null;

    // BOI-specific merchant extraction
    String? merchant = _extractBOIMerchant(smsBody);
    merchant ??= extractMerchant(smsBody);

    return ParsedTransaction(
      amount: amount,
      type: determineTransactionType(smsBody),
      merchant: merchant,
      accountLast4: extractAccountNumber(smsBody),
      balance: extractBalance(smsBody),
      reference: extractReference(smsBody),
      smsBody: smsBody,
      sender: sender,
      timestamp: timestamp,
      bankName: getBankName(),
      isFromCard: _isCardTransaction(smsBody),
    );
  }

  String? _extractBOIMerchant(String smsBody) {
    // Pattern: "credited to NAME via UPI"
    // Rs.80.00 debited A/cXX0155 and credited to YADAV KALPESHBHAI via UPI
    final creditedToPattern = RegExp(
      r'credited\s+to\s+([A-Za-z\s]+?)(?:\s+via|\s+on)', 
      caseSensitive: false
    );
    var match = creditedToPattern.firstMatch(smsBody);
    if (match != null) {
      return _cleanMerchantName(match.group(1)!);
    }

    // Pattern: "Credited...by UPI" (for incoming)
    // When money is credited, extract sender info if available
    if (smsBody.toLowerCase().contains('credited') && 
        smsBody.toLowerCase().contains('by upi')) {
      return 'UPI Transfer';
    }

    return null;
  }
}

// =====================================
// PNB (PUNJAB NATIONAL BANK) PARSER
// =====================================
class PNBBankParser extends BankParser {
  @override
  String getBankName() => "Punjab National Bank";

  @override
  bool canHandle(String sender) {
    return matchesSender(sender, CompiledPatterns.pnbSenders, CompiledPatterns.pnbDltPatterns);
  }

  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) {
    final amount = extractAmount(smsBody);
    if (amount == null) return null;

    return ParsedTransaction(
      amount: amount,
      type: determineTransactionType(smsBody),
      merchant: extractMerchant(smsBody),
      accountLast4: extractAccountNumber(smsBody),
      balance: extractBalance(smsBody),
      reference: extractReference(smsBody),
      smsBody: smsBody,
      sender: sender,
      timestamp: timestamp,
      bankName: getBankName(),
      isFromCard: _isCardTransaction(smsBody),
    );
  }
}

// =====================================
// CANARA BANK PARSER
// =====================================
class CanaraBankParser extends BankParser {
  @override
  String getBankName() => "Canara Bank";

  @override
  bool canHandle(String sender) {
    return matchesSender(sender, CompiledPatterns.canaraSenders, CompiledPatterns.canaraDltPatterns);
  }

  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) {
    final amount = extractAmount(smsBody);
    if (amount == null) return null;

    return ParsedTransaction(
      amount: amount,
      type: determineTransactionType(smsBody),
      merchant: extractMerchant(smsBody),
      accountLast4: extractAccountNumber(smsBody),
      balance: extractBalance(smsBody),
      reference: extractReference(smsBody),
      smsBody: smsBody,
      sender: sender,
      timestamp: timestamp,
      bankName: getBankName(),
      isFromCard: _isCardTransaction(smsBody),
    );
  }
}

// =====================================
// UNION BANK PARSER
// =====================================
class UnionBankParser extends BankParser {
  @override
  String getBankName() => "Union Bank";

  @override
  bool canHandle(String sender) {
    return matchesSender(sender, CompiledPatterns.unionSenders, CompiledPatterns.unionDltPatterns);
  }

  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) {
    final amount = extractAmount(smsBody);
    if (amount == null) return null;

    return ParsedTransaction(
      amount: amount,
      type: determineTransactionType(smsBody),
      merchant: extractMerchant(smsBody),
      accountLast4: extractAccountNumber(smsBody),
      balance: extractBalance(smsBody),
      reference: extractReference(smsBody),
      smsBody: smsBody,
      sender: sender,
      timestamp: timestamp,
      bankName: getBankName(),
      isFromCard: _isCardTransaction(smsBody),
    );
  }
}

// =====================================
// BANK OF BARODA PARSER
// =====================================
class BOBBankParser extends BankParser {
  @override
  String getBankName() => "Bank of Baroda";

  @override
  bool canHandle(String sender) {
    return matchesSender(sender, CompiledPatterns.bobSenders, CompiledPatterns.bobDltPatterns);
  }

  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) {
    final amount = extractAmount(smsBody);
    if (amount == null) return null;

    return ParsedTransaction(
      amount: amount,
      type: determineTransactionType(smsBody),
      merchant: extractMerchant(smsBody),
      accountLast4: extractAccountNumber(smsBody),
      balance: extractBalance(smsBody),
      reference: extractReference(smsBody),
      smsBody: smsBody,
      sender: sender,
      timestamp: timestamp,
      bankName: getBankName(),
      isFromCard: _isCardTransaction(smsBody),
    );
  }
}

// =====================================
// YES BANK PARSER
// =====================================
class YesBankParser extends BankParser {
  @override
  String getBankName() => "Yes Bank";

  @override
  bool canHandle(String sender) {
    return matchesSender(sender, CompiledPatterns.yesSenders, CompiledPatterns.yesDltPatterns);
  }

  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) {
    final amount = extractAmount(smsBody);
    if (amount == null) return null;

    return ParsedTransaction(
      amount: amount,
      type: determineTransactionType(smsBody),
      merchant: extractMerchant(smsBody),
      accountLast4: extractAccountNumber(smsBody),
      balance: extractBalance(smsBody),
      reference: extractReference(smsBody),
      smsBody: smsBody,
      sender: sender,
      timestamp: timestamp,
      bankName: getBankName(),
      isFromCard: _isCardTransaction(smsBody),
    );
  }
}

// =====================================
// IDFC FIRST BANK PARSER
// =====================================
class IDFCBankParser extends BankParser {
  @override
  String getBankName() => "IDFC First Bank";

  @override
  bool canHandle(String sender) {
    return matchesSender(sender, CompiledPatterns.idfcSenders, CompiledPatterns.idfcDltPatterns);
  }

  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) {
    final amount = extractAmount(smsBody);
    if (amount == null) return null;

    return ParsedTransaction(
      amount: amount,
      type: determineTransactionType(smsBody),
      merchant: extractMerchant(smsBody),
      accountLast4: extractAccountNumber(smsBody),
      balance: extractBalance(smsBody),
      reference: extractReference(smsBody),
      smsBody: smsBody,
      sender: sender,
      timestamp: timestamp,
      bankName: getBankName(),
      isFromCard: _isCardTransaction(smsBody),
    );
  }
}

// =====================================
// INDUSIND BANK PARSER
// =====================================
class IndusIndBankParser extends BankParser {
  @override
  String getBankName() => "IndusInd Bank";

  @override
  bool canHandle(String sender) {
    return matchesSender(sender, CompiledPatterns.indusindSenders, CompiledPatterns.indusindDltPatterns);
  }

  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) {
    final amount = extractAmount(smsBody);
    if (amount == null) return null;

    return ParsedTransaction(
      amount: amount,
      type: determineTransactionType(smsBody),
      merchant: extractMerchant(smsBody),
      accountLast4: extractAccountNumber(smsBody),
      balance: extractBalance(smsBody),
      reference: extractReference(smsBody),
      smsBody: smsBody,
      sender: sender,
      timestamp: timestamp,
      bankName: getBankName(),
      isFromCard: _isCardTransaction(smsBody),
    );
  }
}

// =====================================
// BANDHAN BANK PARSER
// =====================================
class BandhanBankParser extends BankParser {
  @override
  String getBankName() => "Bandhan Bank";

  @override
  bool canHandle(String sender) {
    return matchesSender(sender, CompiledPatterns.bandhanSenders, CompiledPatterns.bandhanDltPatterns);
  }

  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) {
    final amount = extractAmount(smsBody);
    if (amount == null) return null;

    return ParsedTransaction(
      amount: amount,
      type: determineTransactionType(smsBody),
      merchant: extractMerchant(smsBody),
      accountLast4: extractAccountNumber(smsBody),
      balance: extractBalance(smsBody),
      reference: extractReference(smsBody),
      smsBody: smsBody,
      sender: sender,
      timestamp: timestamp,
      bankName: getBankName(),
      isFromCard: _isCardTransaction(smsBody),
    );
  }
}

// =====================================
// FEDERAL BANK PARSER
// =====================================
class FederalBankParser extends BankParser {
  @override
  String getBankName() => "Federal Bank";

  @override
  bool canHandle(String sender) {
    return matchesSender(sender, CompiledPatterns.federalSenders, CompiledPatterns.federalDltPatterns);
  }

  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) {
    final amount = extractAmount(smsBody);
    if (amount == null) return null;

    return ParsedTransaction(
      amount: amount,
      type: determineTransactionType(smsBody),
      merchant: extractMerchant(smsBody),
      accountLast4: extractAccountNumber(smsBody),
      balance: extractBalance(smsBody),
      reference: extractReference(smsBody),
      smsBody: smsBody,
      sender: sender,
      timestamp: timestamp,
      bankName: getBankName(),
      isFromCard: _isCardTransaction(smsBody),
    );
  }
}

// =====================================
// BANK PARSER FACTORY
// =====================================
class BankParserFactory {
  static final List<BankParser> _parsers = [
    HDFCBankParser(),
    ICICIBankParser(),
    SBIBankParser(),
    AxisBankParser(),
    KotakBankParser(),
    BOIBankParser(),         // Bank of India
    PNBBankParser(),         // Punjab National Bank
    CanaraBankParser(),      // Canara Bank
    UnionBankParser(),       // Union Bank
    BOBBankParser(),         // Bank of Baroda
    YesBankParser(),         // Yes Bank
    IDFCBankParser(),        // IDFC First Bank
    IndusIndBankParser(),    // IndusInd Bank
    BandhanBankParser(),     // Bandhan Bank
    FederalBankParser(),     // Federal Bank
  ];

  static ParsedTransaction? parseTransaction(String smsBody, String sender, int timestamp) {
    // First check if this is a message we should skip
    if (_shouldSkipMessage(smsBody)) {
      return null;
    }

    // Try bank-specific parsers
    for (var parser in _parsers) {
      if (parser.canHandle(sender)) {
        return parser.parse(smsBody, sender, timestamp);
      }
    }
    
    // Fallback: try generic parsing if sender contains bank-like keywords
    return _genericParse(smsBody, sender, timestamp);
  }

  static bool _shouldSkipMessage(String smsBody) {
    final lowerBody = smsBody.toLowerCase();
    
    // Skip OTP messages
    if (CompiledPatterns.skipOTP.hasMatch(lowerBody)) return true;
    
    // Skip promotional messages
    if (CompiledPatterns.skipPromo.hasMatch(lowerBody)) return true;
    
    // Skip mandate notifications
    if (CompiledPatterns.skipMandate.hasMatch(lowerBody)) return true;
    
    // Skip future debit notifications
    if (CompiledPatterns.skipFutureDebit.hasMatch(lowerBody)) return true;
    
    // Skip bill alerts
    if (CompiledPatterns.skipBillAlert.hasMatch(lowerBody)) return true;
    
    // Skip payment requests
    if (CompiledPatterns.skipPaymentRequest.hasMatch(lowerBody)) return true;
    
    return false;
  }

  static ParsedTransaction? _genericParse(String smsBody, String sender, int timestamp) {
    // Extract amount
    double? amount;
    for (var pattern in CompiledPatterns.amountPatterns) {
      final match = pattern.firstMatch(smsBody);
      if (match != null) {
        String amountStr = match.group(1)!.replaceAll(',', '');
        amount = double.tryParse(amountStr);
        if (amount != null && amount > 0) break;
      }
    }
    
    if (amount == null) return null;

    // Determine bank name from sender
    String bankName = _extractBankName(sender);

    // Determine transaction type
    final lowerBody = smsBody.toLowerCase();
    TransactionType type;
    
    if (lowerBody.contains('debited') || lowerBody.contains('spent') || 
        lowerBody.contains('paid') || lowerBody.contains('sent')) {
      type = TransactionType.expense;
    } else if (lowerBody.contains('credited') || lowerBody.contains('received') ||
               lowerBody.contains('deposited')) {
      type = TransactionType.income;
    } else {
      type = TransactionType.expense;
    }

    // Extract merchant
    String? merchant;
    for (var pattern in CompiledPatterns.merchantPatterns) {
      final match = pattern.firstMatch(smsBody);
      if (match != null) {
        merchant = match.group(1)?.trim();
        if (merchant != null && merchant.isNotEmpty) break;
      }
    }

    // Extract account
    String? accountLast4;
    for (var pattern in CompiledPatterns.accountPatterns) {
      final match = pattern.firstMatch(smsBody);
      if (match != null) {
        accountLast4 = match.group(1);
        break;
      }
    }

    // Extract balance
    double? balance;
    for (var pattern in CompiledPatterns.balancePatterns) {
      final match = pattern.firstMatch(smsBody);
      if (match != null) {
        String balStr = match.group(1)!.replaceAll(',', '');
        balance = double.tryParse(balStr);
        break;
      }
    }

    return ParsedTransaction(
      amount: amount,
      type: type,
      merchant: merchant,
      accountLast4: accountLast4,
      balance: balance,
      smsBody: smsBody,
      sender: sender,
      timestamp: timestamp,
      bankName: bankName,
    );
  }

  static String _extractBankName(String sender) {
    final upperSender = sender.toUpperCase();
    
    if (upperSender.contains('HDFC')) return 'HDFC Bank';
    if (upperSender.contains('ICICI')) return 'ICICI Bank';
    if (upperSender.contains('SBI')) return 'SBI';
    if (upperSender.contains('AXIS')) return 'Axis Bank';
    if (upperSender.contains('KOTAK')) return 'Kotak Bank';
    if (upperSender.contains('BOI')) return 'Bank of India';
    if (upperSender.contains('PNB')) return 'PNB';
    if (upperSender.contains('CANARA')) return 'Canara Bank';
    if (upperSender.contains('UNION')) return 'Union Bank';
    if (upperSender.contains('BOB') || upperSender.contains('BARODA')) return 'Bank of Baroda';
    if (upperSender.contains('YES')) return 'Yes Bank';
    if (upperSender.contains('IDFC')) return 'IDFC First Bank';
    if (upperSender.contains('INDUS')) return 'IndusInd Bank';
    if (upperSender.contains('BANDHAN')) return 'Bandhan Bank';
    if (upperSender.contains('FEDERAL')) return 'Federal Bank';
    
    return 'Unknown Bank';
  }

  static List<String> getSupportedBanks() {
    return _parsers.map((parser) => parser.getBankName()).toList();
  }
}