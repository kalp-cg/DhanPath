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
      merchantName: _displayMerchantName(merchant, bankName, type),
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

  /// Build a meaningful display name for the merchant
  /// Falls back to type-based names instead of "Unknown Merchant"
  String _displayMerchantName(
    String? merchant,
    String bankName,
    TransactionType txnType,
  ) {
    if (merchant != null && merchant.isNotEmpty) return merchant;

    // Contextual fallback based on transaction type
    switch (txnType) {
      case TransactionType.income:
        return 'Income - $bankName';
      case TransactionType.transfer:
        return 'Transfer - $bankName';
      case TransactionType.investment:
        return 'Investment - $bankName';
      case TransactionType.credit:
        return 'Credit - $bankName';
      case TransactionType.balance_update:
        return 'Balance Update';
      case TransactionType.expense:
        return 'Payment - $bankName';
    }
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

  // Helper method to check if SMS should be ignored
  bool shouldIgnoreSms(String smsBody) {
    final lowerBody = smsBody.toLowerCase();

    // Skip OTP messages
    if (lowerBody.contains('otp') ||
        lowerBody.contains('one time password') ||
        lowerBody.contains('verification code')) {
      return true;
    }

    // Skip recharge promotional messages (CRITICAL)
    if (lowerBody.contains('recharge') &&
        !lowerBody.contains('a/c') &&
        !lowerBody.contains('account') &&
        !lowerBody.contains('debited') &&
        !lowerBody.contains('credited')) {
      return true;
    }

    // Skip promotional messages
    if (lowerBody.contains('offer') ||
        lowerBody.contains('discount') ||
        lowerBody.contains('cashback offer') ||
        lowerBody.contains('win ') ||
        lowerBody.contains('show that you care') ||
        lowerBody.contains('enjoy special benefits') ||
        lowerBody.contains('click here') ||
        lowerBody.contains('tap here') ||
        lowerBody.contains('download') ||
        smsBody.contains('p.paytm.me') ||
        smsBody.contains('bit.ly') ||
        smsBody.contains('http://') ||
        smsBody.contains('https://')) {
      return true;
    }

    // Skip payment requests
    if (lowerBody.contains('has requested') ||
        lowerBody.contains('payment request') ||
        lowerBody.contains('collect request') ||
        lowerBody.contains('requesting payment') ||
        lowerBody.contains('requests rs') ||
        lowerBody.contains('ignore if already paid')) {
      return true;
    }

    // Skip payment acknowledgments
    if (lowerBody.contains('have received payment')) {
      return true;
    }

    // Skip payment reminders
    if (lowerBody.contains('is due') ||
        lowerBody.contains('min amount due') ||
        lowerBody.contains('minimum amount due') ||
        lowerBody.contains('in arrears') ||
        lowerBody.contains('is overdue') ||
        lowerBody.contains('ignore if paid') ||
        (lowerBody.contains('pls pay') && lowerBody.contains('min of'))) {
      return true;
    }

    // Must contain transaction keywords
    final hasTransactionKeyword =
        lowerBody.contains('debited') ||
        lowerBody.contains('credited') ||
        lowerBody.contains('withdrawn') ||
        lowerBody.contains('deposited') ||
        lowerBody.contains('spent') ||
        lowerBody.contains('received') ||
        lowerBody.contains('transferred') ||
        lowerBody.contains('paid');

    if (!hasTransactionKeyword) {
      return true;
    }

    return false; // Don't ignore - it's a valid transaction SMS
  }

  // Check if sender matches any of the known patterns
  bool matchesSender(
    String sender,
    List<String> keywords,
    List<RegExp> dltPatterns,
  ) {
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

  // Extract account number (last 4 digits) with smart validation
  String? extractAccountNumber(String smsBody) {
    for (var pattern in CompiledPatterns.accountPatterns) {
      final match = pattern.firstMatch(smsBody);
      if (match != null) {
        final extracted = match.group(1)!;
        if (_isValidAccountLast4(extracted, match.group(0)!, smsBody)) {
          return extracted;
        }
      }
    }
    return null;
  }

  // Smart validation to prevent dates/years being detected as accounts
  bool _isValidAccountLast4(
    String last4,
    String matchedText,
    String fullMessage,
  ) {
    // 1. Check if it matches a date pattern (e.g. 05/11/2025 where 2025 is captured)
    if (CompiledPatterns.dateGeneric.hasMatch(matchedText) ||
        CompiledPatterns.dateOn.hasMatch(fullMessage) ||
        CompiledPatterns.dateDated.hasMatch(fullMessage)) {
      // If the matched text is part of a date, reject it UNLESS it explicitly says "Account" nearby
      if (!matchedText.toLowerCase().contains('account') &&
          !matchedText.toLowerCase().contains('a/c') &&
          !matchedText.toLowerCase().contains('acct')) {
        // Context check: If "Account" keyword appears before this match?
        // This is complex regex, but for now, rely on strict patterns
        return false;
      }
    }

    // 2. Check year context (2024, 2025 etc)
    if (CompiledPatterns.yearContext.hasMatch(last4)) {
      // If it looks like a year, be very strict
      // Reject if "dated" or "on" is present near it
      if (fullMessage.toLowerCase().contains('dated $last4') ||
          fullMessage.toLowerCase().contains('on $last4')) {
        return false;
      }
    }

    // 3. Check RRN context
    final rrnMatch = CompiledPatterns.rrnPattern.firstMatch(fullMessage);
    if (rrnMatch != null) {
      if (rrnMatch.group(1)!.contains(last4)) return false;
    }

    return true;
  }

  // Strict Card Detection
  bool detectIsCard(String message) {
    final lowerMessage = message.toLowerCase();

    // 1. Explicit exclusion: If it says "Account" or "A/c", it's likely NOT a card
    // (Banks usually say 'A/c XX1234' OR 'Card XX1234', rarely both for the same entity)
    if (lowerMessage.contains('a/c') ||
        lowerMessage.contains('account') ||
        lowerMessage.contains('acct') ||
        lowerMessage.contains('savings') ||
        lowerMessage.contains('current')) {
      return false;
    }

    // 2. Check for explicit card keywords
    if (lowerMessage.contains('card') ||
        lowerMessage.contains('credit') ||
        lowerMessage.contains('debit')) {
      return true;
    }

    return false;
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

  // Extract merchant name - enhanced version with validation
  String? extractMerchant(String smsBody) {
    // Helper to check and return if valid
    String? check(Match? match) {
      if (match != null) {
        final raw = match.group(1)!;
        // Extract merchant from UPI VPA if present
        final extracted = _extractMerchantFromUpiVpa(raw);
        final cleaned = _cleanMerchantName(extracted);
        if (_isValidMerchantName(cleaned)) {
          return cleaned;
        }
      }
      return null;
    }

    // Try VPA with name first (most specific)
    String? merchant = check(
      CompiledPatterns.merchantVPAWithName.firstMatch(smsBody),
    );
    if (merchant != null) return merchant;

    // Try "credited to NAME" pattern
    merchant = check(CompiledPatterns.merchantTo.firstMatch(smsBody));
    if (merchant != null) return merchant;

    // Try "from NAME" pattern
    merchant = check(CompiledPatterns.merchantFrom.firstMatch(smsBody));
    if (merchant != null) return merchant;

    // Try VPA pattern (extract before @)
    merchant = check(CompiledPatterns.merchantVPA.firstMatch(smsBody));
    if (merchant != null) return merchant;

    // Try "at MERCHANT" pattern
    merchant = check(CompiledPatterns.merchantAt.firstMatch(smsBody));
    if (merchant != null) return merchant;

    return null;
  }

  /// Extracts merchant name from UPI VPA (Virtual Payment Address).
  /// Examples:
  /// - "paytmqr123@paytm" -> "Paytm"
  /// - "merchant@ybl" -> "Merchant"
  /// - "phonepe.12345@ybl" -> "PhonePe"
  /// - "swiggy.order@paytm" -> "Swiggy"
  /// - "Regular Merchant" -> "Regular Merchant"
  String _extractMerchantFromUpiVpa(String merchant) {
    if (!merchant.contains('@')) {
      return merchant;
    }

    // Extract the part before @ (the UPI handle)
    final upiHandle = merchant.split('@')[0].trim();

    if (upiHandle.isEmpty) {
      return merchant;
    }

    // Clean up common UPI prefixes/suffixes
    String cleanedName = upiHandle;

    // Remove common UPI QR suffixes (case insensitive)
    final qrSuffixes = ['qr', 'merchant', 'pay', 'payment', 'store', 'shop'];
    for (var suffix in qrSuffixes) {
      if (cleanedName.toLowerCase().endsWith(suffix) &&
          cleanedName.length > suffix.length) {
        // Only remove if there's something before the suffix
        final withoutSuffix = cleanedName.substring(
          0,
          cleanedName.length - suffix.length,
        );
        if (withoutSuffix.isNotEmpty &&
            RegExp(r'[a-zA-Z]').hasMatch(withoutSuffix)) {
          cleanedName = withoutSuffix;
          break;
        }
      }
    }

    // Remove trailing numbers (like qr codes: paytmqr12345 -> paytm)
    cleanedName = cleanedName.replaceAll(RegExp(r'\d+$'), '');

    // Replace dots and underscores with spaces for better readability
    cleanedName = cleanedName.replaceAll('.', ' ').replaceAll('_', ' ').trim();
    // Collapse multiple spaces
    cleanedName = cleanedName.replaceAll(RegExp(r'\s+'), ' ');

    // If the cleaned name is too short or has no letters, return the original handle
    if (cleanedName.length < 3 || !RegExp(r'[a-zA-Z]').hasMatch(cleanedName)) {
      return upiHandle;
    }

    // Capitalize first letter of each word for better display
    cleanedName = cleanedName
        .split(' ')
        .map((word) {
          if (word.isEmpty) return word;
          return word[0].toUpperCase() + word.substring(1).toLowerCase();
        })
        .join(' ');

    return cleanedName;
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

    return merchant; // Validation is done in extractMerchant/check
  }

  // Merchant Name Validator (Ported from Kotlin — enhanced)
  bool _isValidMerchantName(String name) {
    if (name.length < 3) return false;

    // Reject pure numbers
    if (RegExp(r'^\d+$').hasMatch(name)) return false;

    // Reject names containing @ (UPI IDs, not merchant names)
    if (name.contains('@')) return false;

    // Must contain at least one letter
    if (!RegExp(r'[a-zA-Z]').hasMatch(name)) return false;

    // Reject if starts with "UPI" followed by numbers (like UPI123, UPI 456)
    if (RegExp(r'^UPI\s*\d', caseSensitive: false).hasMatch(name)) {
      return false;
    }

    // Reject common invalid keywords (single words that are not merchant names)
    final invalid = {
      'via',
      'through',
      'by',
      'with',
      'for',
      'to',
      'from',
      'at',
      'the',
      'info',
      'neft',
      'imps',
      'rtgs',
      'txn',
      'transfer',
      'payment',
      'sent',
      'upi',
      'ref',
      'reference',
      'transaction',
      'using',
      'card',
      'account',
      'a c',
      // Reject bank names — not useful as merchant names
      'bank',
      'hdfc',
      'hdfc bank',
      'sbi',
      'state bank',
      'icici',
      'icici bank',
      'axis',
      'axis bank',
      'kotak',
      'kotak bank',
      'yes bank',
      'pnb',
      'bob',
      'canara',
      'idbi',
      'rbl',
      'indusind',
      'bandhan',
      'federal',
      'iob',
      'union bank',
      'boi',
      'uco',
      'credit card',
      'debit card',
      'savings',
      'current',
    };
    if (invalid.contains(name.toLowerCase().trim())) return false;

    // Reject names that are just "XXX Bank" / "Bank XXX"
    final lower = name.toLowerCase().trim();
    if (RegExp(
          r'^[\w\s]*\bbank\b[\w\s]*$',
          caseSensitive: false,
        ).hasMatch(lower) &&
        lower.split(' ').length <= 3) {
      return false;
    }

    // Reject account number patterns (X1234, XX5678, etc.)
    if (RegExp(r'^[xX*]+\d+$').hasMatch(name.replaceAll(' ', ''))) return false;

    // Reject A/c patterns
    if (RegExp(r'^a/?c\s', caseSensitive: false).hasMatch(name)) return false;

    return true;
  }

  // Legacy method kept for compatibility, now redirects to strict logic
  bool _isCardTransaction(String smsBody) {
    return detectIsCard(smsBody);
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
    return matchesSender(
      sender,
      CompiledPatterns.hdfcSenders,
      CompiledPatterns.hdfcDltPatterns,
    );
  }

  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) {
    // Filter promotional/spam messages FIRST
    if (shouldIgnoreSms(smsBody)) return null;

    final amount = extractAmount(smsBody);
    if (amount == null) return null;

    // HDFC-specific merchant extraction, validated through common filter
    String? merchant = _extractHDFCMerchant(smsBody);
    if (merchant != null && !_isValidMerchantName(merchant)) {
      merchant = null; // Reject invalid names from HDFC-specific patterns
    }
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
    // Pattern 1: "To [MERCHANT NAME]" followed by newline or end
    // Handles: "To YADAV   KALPESHBHAI\nOn 08/02/26"
    // This is the MOST SPECIFIC pattern for HDFC UPI sends, so check it FIRST
    final toNamePattern = RegExp(
      r'To\s+([A-Z][A-Za-z\s]+?)\s*\n',
      caseSensitive: false,
      multiLine: true,
    );
    var match = toNamePattern.firstMatch(smsBody);
    if (match != null) {
      final merchant = match
          .group(1)!
          .trim()
          .replaceAll(RegExp(r'\s+'), ' '); // Collapse multiple spaces
      if (merchant.isNotEmpty &&
          merchant.length > 2 &&
          !merchant.toLowerCase().contains('hdfc') &&
          !merchant.toLowerCase().contains('bank')) {
        return _cleanMerchantName(merchant);
      }
    }

    // Pattern 2: "from VPA [name]@[provider]" for credit alerts
    // Handles: "from VPA aryaunjha@okhdfcbank"
    final vpaPattern = RegExp(
      r'from\s+VPA\s+([a-z0-9\-\.]+)@',
      caseSensitive: false,
    );
    match = vpaPattern.firstMatch(smsBody);
    if (match != null) {
      final vpaName = match.group(1)!;
      // Clean up the VPA name (remove numbers, capitalize)
      final cleaned = _extractMerchantFromUpiVpa('$vpaName@temp');
      if (cleaned.isNotEmpty && cleaned.length > 2) {
        return cleaned;
      }
    }

    // Pattern 3: Original "To [MERCHANT] On" pattern (fallback)
    // SMS format: "Sent Rs.1000.00\nFrom HDFC Bank A/C *5410\nTo M S BLENDORA SERVICES PRI\nOn 31/01/26"
    final toOnPattern = RegExp(
      r'To\s+(.+?)(?:\s+On\s+\d|\nOn\s+\d)',
      caseSensitive: false,
      multiLine: true,
    );
    match = toOnPattern.firstMatch(smsBody);
    if (match != null) {
      final merchant = match
          .group(1)!
          .trim()
          .replaceAll('\n', ' ')
          .replaceAll(RegExp(r'\s+'), ' ');
      if (merchant.isNotEmpty &&
          merchant.length > 2 &&
          !merchant.toLowerCase().contains('hdfc')) {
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
    return matchesSender(
      sender,
      CompiledPatterns.iciciSenders,
      CompiledPatterns.iciciDltPatterns,
    );
  }

  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) {
    // Filter promotional/spam messages FIRST
    if (shouldIgnoreSms(smsBody)) return null;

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
    return matchesSender(
      sender,
      CompiledPatterns.sbiSenders,
      CompiledPatterns.sbiDltPatterns,
    );
  }

  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) {
    // Filter promotional/spam messages FIRST
    if (shouldIgnoreSms(smsBody)) return null;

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
    return matchesSender(
      sender,
      CompiledPatterns.axisSenders,
      CompiledPatterns.axisDltPatterns,
    );
  }

  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) {
    // Filter promotional/spam messages FIRST
    if (shouldIgnoreSms(smsBody)) return null;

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
    return matchesSender(
      sender,
      CompiledPatterns.kotakSenders,
      CompiledPatterns.kotakDltPatterns,
    );
  }

  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) {
    // Filter promotional/spam messages FIRST
    if (shouldIgnoreSms(smsBody)) return null;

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
    return matchesSender(
      sender,
      CompiledPatterns.boiSenders,
      CompiledPatterns.boiDltPatterns,
    );
  }

  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) {
    final amount = extractAmount(smsBody);
    if (amount == null) return null;

    // BOI-specific merchant extraction
    String? merchant = _extractBOIMerchant(smsBody);
    if (merchant != null && !_isValidMerchantName(merchant)) {
      merchant = null;
    }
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
      caseSensitive: false,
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
    return matchesSender(
      sender,
      CompiledPatterns.pnbSenders,
      CompiledPatterns.pnbDltPatterns,
    );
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
    return matchesSender(
      sender,
      CompiledPatterns.canaraSenders,
      CompiledPatterns.canaraDltPatterns,
    );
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
    return matchesSender(
      sender,
      CompiledPatterns.unionSenders,
      CompiledPatterns.unionDltPatterns,
    );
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
    return matchesSender(
      sender,
      CompiledPatterns.bobSenders,
      CompiledPatterns.bobDltPatterns,
    );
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
    return matchesSender(
      sender,
      CompiledPatterns.yesSenders,
      CompiledPatterns.yesDltPatterns,
    );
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
    return matchesSender(
      sender,
      CompiledPatterns.idfcSenders,
      CompiledPatterns.idfcDltPatterns,
    );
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
    return matchesSender(
      sender,
      CompiledPatterns.indusindSenders,
      CompiledPatterns.indusindDltPatterns,
    );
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
    return matchesSender(
      sender,
      CompiledPatterns.bandhanSenders,
      CompiledPatterns.bandhanDltPatterns,
    );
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
    return matchesSender(
      sender,
      CompiledPatterns.federalSenders,
      CompiledPatterns.federalDltPatterns,
    );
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
// BATCH 2 & 3 PARSERS (Payments & Major Intl)
// =====================================
class AirtelBankParser extends BankParser {
  @override
  String getBankName() => "Airtel Payments Bank";
  @override
  bool canHandle(String sender) => matchesSender(
    sender,
    CompiledPatterns.airtelSenders,
    CompiledPatterns.genericDltPatterns,
  );
  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) =>
      BankParserFactory._genericParse(
        smsBody,
        sender,
        timestamp,
        overrideBankName: getBankName(),
      );
}

class JioBankParser extends BankParser {
  @override
  String getBankName() => "Jio Payments Bank";
  @override
  bool canHandle(String sender) => matchesSender(
    sender,
    CompiledPatterns.jioSenders,
    CompiledPatterns.genericDltPatterns,
  );
  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) =>
      BankParserFactory._genericParse(
        smsBody,
        sender,
        timestamp,
        overrideBankName: getBankName(),
      );
}

class PaytmBankParser extends BankParser {
  @override
  String getBankName() => "Paytm Payments Bank";
  @override
  bool canHandle(String sender) => matchesSender(
    sender,
    CompiledPatterns.paytmSenders,
    CompiledPatterns.genericDltPatterns,
  );
  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) =>
      BankParserFactory._genericParse(
        smsBody,
        sender,
        timestamp,
        overrideBankName: getBankName(),
      );
}

class IPPBBankParser extends BankParser {
  @override
  String getBankName() => "IPPB";
  @override
  bool canHandle(String sender) => matchesSender(
    sender,
    CompiledPatterns.ippbSenders,
    CompiledPatterns.genericDltPatterns,
  );
  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) =>
      BankParserFactory._genericParse(
        smsBody,
        sender,
        timestamp,
        overrideBankName: getBankName(),
      );
}

class StandardCharteredParser extends BankParser {
  @override
  String getBankName() => "Standard Chartered";
  @override
  bool canHandle(String sender) => matchesSender(
    sender,
    CompiledPatterns.scSenders,
    CompiledPatterns.genericDltPatterns,
  );
  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) =>
      BankParserFactory._genericParse(
        smsBody,
        sender,
        timestamp,
        overrideBankName: getBankName(),
      );
}

class CitiBankParser extends BankParser {
  @override
  String getBankName() => "Citi Bank";
  @override
  bool canHandle(String sender) => matchesSender(
    sender,
    CompiledPatterns.citiSenders,
    CompiledPatterns.genericDltPatterns,
  );
  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) =>
      BankParserFactory._genericParse(
        smsBody,
        sender,
        timestamp,
        overrideBankName: getBankName(),
      );
}

class HSBCBankParser extends BankParser {
  @override
  String getBankName() => "HSBC";
  @override
  bool canHandle(String sender) => matchesSender(
    sender,
    CompiledPatterns.hsbcSenders,
    CompiledPatterns.genericDltPatterns,
  );
  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) =>
      BankParserFactory._genericParse(
        smsBody,
        sender,
        timestamp,
        overrideBankName: getBankName(),
      );
}

class DBSBankParser extends BankParser {
  @override
  String getBankName() => "DBS Bank";
  @override
  bool canHandle(String sender) => matchesSender(
    sender,
    CompiledPatterns.dbsSenders,
    CompiledPatterns.genericDltPatterns,
  );
  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) =>
      BankParserFactory._genericParse(
        smsBody,
        sender,
        timestamp,
        overrideBankName: getBankName(),
      );
}

class AMEXParser extends BankParser {
  @override
  String getBankName() => "American Express";
  @override
  bool canHandle(String sender) =>
      matchesSender(sender, CompiledPatterns.amexSenders, []);
  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) =>
      BankParserFactory._genericParse(
        smsBody,
        sender,
        timestamp,
        overrideBankName: getBankName(),
      );
}

class IDBIBankParser extends BankParser {
  @override
  String getBankName() => "IDBI Bank";
  @override
  bool canHandle(String sender) => matchesSender(
    sender,
    CompiledPatterns.idbiSenders,
    CompiledPatterns.genericDltPatterns,
  );
  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) =>
      BankParserFactory._genericParse(
        smsBody,
        sender,
        timestamp,
        overrideBankName: getBankName(),
      );
}

// =====================================
// BATCH 2 & 3 PARSERS (Small Finance & Regional)
// =====================================
class AUBankParser extends BankParser {
  @override
  String getBankName() => "AU Small Finance Bank";
  @override
  bool canHandle(String sender) => matchesSender(
    sender,
    CompiledPatterns.auSenders,
    CompiledPatterns.genericDltPatterns,
  );
  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) =>
      BankParserFactory._genericParse(
        smsBody,
        sender,
        timestamp,
        overrideBankName: getBankName(),
      );
}

class EquitasBankParser extends BankParser {
  @override
  String getBankName() => "Equitas Bank";
  @override
  bool canHandle(String sender) => matchesSender(
    sender,
    CompiledPatterns.equitasSenders,
    CompiledPatterns.genericDltPatterns,
  );
  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) =>
      BankParserFactory._genericParse(
        smsBody,
        sender,
        timestamp,
        overrideBankName: getBankName(),
      );
}

class UjjivanBankParser extends BankParser {
  @override
  String getBankName() => "Ujjivan Small Finance Bank";
  @override
  bool canHandle(String sender) => matchesSender(
    sender,
    CompiledPatterns.ujjivanSenders,
    CompiledPatterns.genericDltPatterns,
  );
  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) =>
      BankParserFactory._genericParse(
        smsBody,
        sender,
        timestamp,
        overrideBankName: getBankName(),
      );
}

class UtkarshBankParser extends BankParser {
  @override
  String getBankName() => "Utkarsh Small Finance Bank";
  @override
  bool canHandle(String sender) => matchesSender(
    sender,
    CompiledPatterns.utkarshSenders,
    CompiledPatterns.genericDltPatterns,
  );
  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) =>
      BankParserFactory._genericParse(
        smsBody,
        sender,
        timestamp,
        overrideBankName: getBankName(),
      );
}

class SouthIndianBankParser extends BankParser {
  @override
  String getBankName() => "South Indian Bank";
  @override
  bool canHandle(String sender) => matchesSender(
    sender,
    CompiledPatterns.southIndianSenders,
    CompiledPatterns.genericDltPatterns,
  );
  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) =>
      BankParserFactory._genericParse(
        smsBody,
        sender,
        timestamp,
        overrideBankName: getBankName(),
      );
}

class KarnatakaBankParser extends BankParser {
  @override
  String getBankName() => "Karnataka Bank";
  @override
  bool canHandle(String sender) => matchesSender(
    sender,
    CompiledPatterns.karnatakaSenders,
    CompiledPatterns.genericDltPatterns,
  );
  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) =>
      BankParserFactory._genericParse(
        smsBody,
        sender,
        timestamp,
        overrideBankName: getBankName(),
      );
}

class SaraswatBankParser extends BankParser {
  @override
  String getBankName() => "Saraswat Bank";
  @override
  bool canHandle(String sender) => matchesSender(
    sender,
    CompiledPatterns.saraswatSenders,
    CompiledPatterns.genericDltPatterns,
  );
  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) =>
      BankParserFactory._genericParse(
        smsBody,
        sender,
        timestamp,
        overrideBankName: getBankName(),
      );
}

class CityUnionBankParser extends BankParser {
  @override
  String getBankName() => "City Union Bank";
  @override
  bool canHandle(String sender) => matchesSender(
    sender,
    CompiledPatterns.cityUnionSenders,
    CompiledPatterns.genericDltPatterns,
  );
  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) =>
      BankParserFactory._genericParse(
        smsBody,
        sender,
        timestamp,
        overrideBankName: getBankName(),
      );
}

class JKBankParser extends BankParser {
  @override
  String getBankName() => "J&K Bank";
  @override
  bool canHandle(String sender) => matchesSender(
    sender,
    CompiledPatterns.jkSenders,
    CompiledPatterns.genericDltPatterns,
  );
  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) =>
      BankParserFactory._genericParse(
        smsBody,
        sender,
        timestamp,
        overrideBankName: getBankName(),
      );
}

class DhanlaxmiBankParser extends BankParser {
  @override
  String getBankName() => "Dhanlaxmi Bank";
  @override
  bool canHandle(String sender) => matchesSender(
    sender,
    CompiledPatterns.dhanlaxmiSenders,
    CompiledPatterns.genericDltPatterns,
  );
  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) =>
      BankParserFactory._genericParse(
        smsBody,
        sender,
        timestamp,
        overrideBankName: getBankName(),
      );
}

class IndianOverseasBankParser extends BankParser {
  @override
  String getBankName() => "Indian Overseas Bank";
  @override
  bool canHandle(String sender) => matchesSender(
    sender,
    CompiledPatterns.indianOverseasSenders,
    CompiledPatterns.genericDltPatterns,
  );
  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) =>
      BankParserFactory._genericParse(
        smsBody,
        sender,
        timestamp,
        overrideBankName: getBankName(),
      );
}

class UCOBankParser extends BankParser {
  @override
  String getBankName() => "UCO Bank";
  @override
  bool canHandle(String sender) => matchesSender(
    sender,
    CompiledPatterns.ucoSenders,
    CompiledPatterns.genericDltPatterns,
  );
  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) =>
      BankParserFactory._genericParse(
        smsBody,
        sender,
        timestamp,
        overrideBankName: getBankName(),
      );
}

class CentralBankParser extends BankParser {
  @override
  String getBankName() => "Central Bank of India";
  @override
  bool canHandle(String sender) => matchesSender(
    sender,
    CompiledPatterns.centralSenders,
    CompiledPatterns.genericDltPatterns,
  );
  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) =>
      BankParserFactory._genericParse(
        smsBody,
        sender,
        timestamp,
        overrideBankName: getBankName(),
      );
}

class RBLBankParser extends BankParser {
  @override
  String getBankName() => "RBL Bank";
  @override
  bool canHandle(String sender) => matchesSender(
    sender,
    CompiledPatterns.rblSenders,
    CompiledPatterns.genericDltPatterns,
  );
  @override
  ParsedTransaction? parse(String smsBody, String sender, int timestamp) =>
      BankParserFactory._genericParse(
        smsBody,
        sender,
        timestamp,
        overrideBankName: getBankName(),
      );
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
    BOIBankParser(), // Bank of India
    PNBBankParser(), // Punjab National Bank
    CanaraBankParser(), // Canara Bank
    UnionBankParser(), // Union Bank
    BOBBankParser(), // Bank of Baroda
    YesBankParser(), // Yes Bank
    IDFCBankParser(), // IDFC First Bank
    IndusIndBankParser(), // IndusInd Bank
    BandhanBankParser(), // Bandhan Bank
    FederalBankParser(), // Federal Bank
    // New Banks (Batch 2 & 3)
    AirtelBankParser(),
    JioBankParser(),
    PaytmBankParser(),
    IPPBBankParser(),

    StandardCharteredParser(),
    CitiBankParser(),
    HSBCBankParser(),
    DBSBankParser(),
    AMEXParser(),
    IDBIBankParser(),

    AUBankParser(),
    EquitasBankParser(),
    UjjivanBankParser(),
    UtkarshBankParser(),

    SouthIndianBankParser(),
    KarnatakaBankParser(),
    SaraswatBankParser(),
    CityUnionBankParser(),

    JKBankParser(),
    DhanlaxmiBankParser(),
    IndianOverseasBankParser(),
    UCOBankParser(),
    CentralBankParser(),
    RBLBankParser(),
  ];

  static ParsedTransaction? parseTransaction(
    String smsBody,
    String sender,
    int timestamp,
  ) {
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

  /// Static version of spam filter for use in _genericParse
  static bool _shouldIgnoreSmsStatic(String smsBody) {
    final lowerBody = smsBody.toLowerCase();

    // Skip OTP messages
    if (lowerBody.contains('otp') ||
        lowerBody.contains('one time password') ||
        lowerBody.contains('verification code')) {
      return true;
    }

    // Skip recharge promotional messages
    if (lowerBody.contains('recharge') &&
        !lowerBody.contains('a/c') &&
        !lowerBody.contains('account') &&
        !lowerBody.contains('debited') &&
        !lowerBody.contains('credited')) {
      return true;
    }

    // Skip promotional messages
    if (lowerBody.contains('offer') ||
        lowerBody.contains('discount') ||
        lowerBody.contains('cashback offer') ||
        lowerBody.contains('win ') ||
        lowerBody.contains('show that you care') ||
        lowerBody.contains('enjoy special benefits') ||
        lowerBody.contains('click here') ||
        lowerBody.contains('tap here') ||
        lowerBody.contains('download') ||
        smsBody.contains('p.paytm.me') ||
        smsBody.contains('bit.ly') ||
        smsBody.contains('http://') ||
        smsBody.contains('https://')) {
      return true;
    }

    // Skip payment requests
    if (lowerBody.contains('has requested') ||
        lowerBody.contains('payment request') ||
        lowerBody.contains('collect request')) {
      return true;
    }

    // Must contain transaction keywords
    final hasTransactionKeyword =
        lowerBody.contains('debited') ||
        lowerBody.contains('credited') ||
        lowerBody.contains('withdrawn') ||
        lowerBody.contains('deposited') ||
        lowerBody.contains('spent') ||
        lowerBody.contains('received') ||
        lowerBody.contains('transferred') ||
        lowerBody.contains('paid') ||
        lowerBody.contains('sent');

    if (!hasTransactionKeyword) {
      return true;
    }

    return false;
  }

  static ParsedTransaction? _genericParse(
    String smsBody,
    String sender,
    int timestamp, {
    String? overrideBankName,
  }) {
    // Filter promotional/spam messages using static spam check
    if (_shouldIgnoreSmsStatic(smsBody)) return null;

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

    // Determine bank name
    String bankName = overrideBankName ?? _extractBankName(sender);

    // Determine transaction type
    // Use instance method logic if possible, but this is static.
    // Duplicate simplified logic here:
    final lowerBody = smsBody.toLowerCase();
    TransactionType type;

    // Check investment
    bool isInvestment = false;
    for (var k in CompiledPatterns.investmentKeywords) {
      if (lowerBody.contains(k)) {
        isInvestment = true;
        break;
      }
    }

    if (isInvestment) {
      type = TransactionType.investment;
    } else if (lowerBody.contains('debited') ||
        lowerBody.contains('spent') ||
        lowerBody.contains('paid') ||
        lowerBody.contains('sent') ||
        lowerBody.contains('withdrawn') ||
        lowerBody.contains('purchase')) {
      type = TransactionType.expense;
    } else if (lowerBody.contains('credited') ||
        lowerBody.contains('received') ||
        lowerBody.contains('deposited') ||
        lowerBody.contains('refund') ||
        lowerBody.contains('cashback')) {
      type = TransactionType.income;
    } else {
      type = TransactionType.expense;
    }

    // Extract merchant
    String? merchant;
    // ... duplicate logic for merchant extraction ...
    // To strictly follow DRY, we should make _genericParse calling the helper methods of a Dummy parser instance?
    // Or just duplicate for static context. Duplication is safer for now.
    for (var pattern in CompiledPatterns.merchantPatterns) {
      final match = pattern.firstMatch(smsBody);
      if (match != null) {
        // Use clean logic from existing static context if any? No static clean.
        // Simplified clean:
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
    if (upperSender.contains('BOB') || upperSender.contains('BARODA'))
      return 'Bank of Baroda';
    if (upperSender.contains('YES')) return 'Yes Bank';
    if (upperSender.contains('IDFC')) return 'IDFC First Bank';
    if (upperSender.contains('INDUS')) return 'IndusInd Bank';
    if (upperSender.contains('BANDHAN')) return 'Bandhan Bank';
    if (upperSender.contains('FEDERAL')) return 'Federal Bank';

    // New Banks
    if (upperSender.contains('AIR')) return 'Airtel Payments Bank';
    if (upperSender.contains('JIO')) return 'Jio Payments Bank';
    if (upperSender.contains('PAYTM')) return 'Paytm Payments Bank';
    if (upperSender.contains('IPPB')) return 'IPPB';
    if (upperSender.contains('SC') || upperSender.contains('STAN'))
      return 'Standard Chartered';
    if (upperSender.contains('CITI')) return 'Citi Bank';
    if (upperSender.contains('HSBC')) return 'HSBC';
    if (upperSender.contains('DBS')) return 'DBS Bank';
    if (upperSender.contains('AMEX')) return 'American Express';
    if (upperSender.contains('AU')) return 'AU Small Finance Bank';
    if (upperSender.contains('EQ')) return 'Equitas Bank';
    if (upperSender.contains('RBL')) return 'RBL Bank';
    if (upperSender.contains('IDBI')) return 'IDBI Bank';
    if (upperSender.contains('JK')) return 'J&K Bank';
    if (upperSender.contains('SIB')) return 'South Indian Bank';
    if (upperSender.contains('KAR')) return 'Karnataka Bank';
    if (upperSender.contains('SAR')) return 'Saraswat Bank';
    if (upperSender.contains('CUB')) return 'City Union Bank';
    if (upperSender.contains('DHAN')) return 'Dhanlaxmi Bank';
    if (upperSender.contains('MAH') || upperSender.contains('BOM'))
      return 'Bank of Maharashtra';
    if (upperSender.contains('IOB')) return 'Indian Overseas Bank';
    if (upperSender.contains('UCO')) return 'UCO Bank';
    if (upperSender.contains('CBI') || upperSender.contains('CENT'))
      return 'Central Bank of India';

    return 'Unknown Bank';
  }

  static List<String> getSupportedBanks() {
    return _parsers.map((parser) => parser.getBankName()).toList();
  }
}
