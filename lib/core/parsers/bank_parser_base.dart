import 'dart:convert';
import 'package:crypto/crypto.dart';
import '../../models/transaction_model.dart';
import '../../services/compiled_patterns.dart';
import '../categories.dart';
import '../promo_detector.dart';

/// Parsed transaction data before converting to Transaction model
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
  final bool isFromCard;
  final String currency;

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
    this.isFromCard = false,
    this.currency = 'INR',
  });

  /// Generate unique hash for duplicate detection
  String generateHash() {
    final hashInput =
        '${amount}_${type.name}_${merchant ?? 'unknown'}_'
        '${accountLast4 ?? 'none'}_${timestamp ~/ 60000}'; // Group by minute
    final bytes = utf8.encode(hashInput);
    final digest = sha256.convert(bytes);
    return digest.toString();
  }

  /// Convert to Transaction model
  Transaction toTransaction() {
    return Transaction(
      amount: amount,
      merchantName: merchant ?? 'Unknown',
      category: _categorizeByType(type),
      type: _mapTransactionType(type),
      date: DateTime.fromMillisecondsSinceEpoch(timestamp),
      smsBody: smsBody,
      bankName: bankName,
      accountNumber: accountLast4,
      reference: reference,
      balance: balance,
      creditLimit: creditLimit,
      isFromCard: isFromCard,
      currency: currency,
      transactionHash: generateHash(),
    );
  }

  String _categorizeByType(TransactionType type) {
    switch (type) {
      case TransactionType.income:
        return Categories.income;
      default:
        // Resolved from the merchant at ingestion (RuleService.applyRules).
        return Categories.uncategorized;
    }
  }

  TransactionType _mapTransactionType(TransactionType type) {
    // Returns the same type - both enums match now
    return type;
  }
}

/// Base class for bank-specific SMS parsers
/// Each bank extends this and implements specific parsing logic
abstract class BankParser {
  /// Returns the name of the bank this parser handles
  String getBankName();

  /// Checks if this parser can handle messages from the given sender
  bool canHandle(String sender);

  /// Returns the currency used by this bank (defaults to INR for Indian banks)
  String getCurrency() => 'INR';

  /// Main parsing method - extracts transaction from SMS
  ParsedTransaction? parse(String originalBody, String sender, int timestamp) {
    final smsBody = _expandShorthand(originalBody);

    // Skip non-transaction messages
    if (!isTransactionMessage(smsBody)) {
      return null;
    }

    final amount = extractAmount(smsBody);
    if (amount == null || amount <= 0) {
      return null;
    }

    final type = extractTransactionType(smsBody);
    if (type == null) {
      return null;
    }

    final isCard = detectIsCard(smsBody);
    // Extract available limit for credit card or card transactions without
    // polluting bank account checking balance.
    final availableLimit =
        (type == TransactionType.credit || isCard)
            ? extractAvailableLimit(smsBody)
            : null;
    final balance =
        type == TransactionType.credit ? null : extractBalance(smsBody);

    return ParsedTransaction(
      amount: amount,
      type: type,
      merchant: extractMerchant(smsBody, sender),
      reference: extractReference(smsBody),
      accountLast4: extractAccountLast4(smsBody),
      balance: balance,
      creditLimit: availableLimit,
      smsBody: originalBody,
      sender: sender,
      timestamp: timestamp,
      bankName: getBankName(),
      isFromCard: isCard,
      currency: getCurrency(),
    );
  }

  /// "Dr INR 50", "DEBIT:Rs.50", "CREDIT with amount Rs. 50". Not "Avl Credit".
  static final _shortDebitCredit = RegExp(
    r'(?<!\b(?:avl|avbl|avail|available|total)\.?\s*)\b(dr|debit|cr|credit)\b'
    r'\s*[.:]?\s*(?:with\s+amount\s+)?(?=inr|rs|₹)',
    caseSensitive: false,
  );
  static final _transferCredit = RegExp(
    r'\b(neft|rtgs|imps|upi)\s+credit\s+of\b',
    caseSensitive: false,
  );

  /// Banks abbreviate the same statement in many ways. Spelling it out once
  /// lets every rule below be written for the long form only.
  static String _expandShorthand(String message) => message
      .replaceAllMapped(
        _shortDebitCredit,
        (m) => m[1]!.toLowerCase().startsWith('d') ? 'debited ' : 'credited ',
      )
      .replaceAllMapped(_transferCredit, (m) => '${m[1]} credited with');

  /// Opens with money that has already moved: "INR 500 debited ...",
  /// "Sent Rs.500 ...". A "due on" further along then names the bill it paid.
  static final _opensSettled = RegExp(
    r'^(?:update!?\s+)?(?:sent\s+(?:inr|rs|₹)|(?:inr|rs\.?|₹)\s*[\d,.]+\s+(?:debited|credited|deposited|withdrawn))',
    caseSensitive: false,
  );
  static final _dueOn = RegExp(r'\bdue\s+on\b', caseSensitive: false);
  static final _otp = RegExp(
    r'\botp(?![a-z])|\bone[\s-]time\s+password\b|\bverification code\b',
    caseSensitive: false,
  );
  /// An actual code, even if it ends with "Do not share OTP".
  static final _otpIssued = RegExp(
    r'\bis\s+(?:your\s+|the\s+)?otp\b|\botp\s+(?:is|for|to)\b',
    caseSensitive: false,
  );
  static final _marketing = RegExp(
    r'\b(?:offers?|discounts?|win)\b',
    caseSensitive: false,
  );

  /// Receipts for money already recorded from the paying account's own alert:
  /// a card bill that was paid, a transfer that reached the other person.
  static final _receiptOnly = RegExp(
    r'payment\b.*\b(?:received|credited)\b.*(?:credit\s*card|bobcard)\b'
    r'|\breceived\b.*\bpayment\b.*\bcredit\s*card\b'
    r'|\bcredited\s+to\s+(?:the\s+)?beneficiary\b'
    r'|\binterest\b.*\bpaid\s+on\s+your\b.*\bdeposit\b',
    caseSensitive: false,
    dotAll: true,
  );

  /// Checks if the message is a transaction (not OTP, promotional, etc.)
  bool isTransactionMessage(String message) {
    final lowerMessage = message.toLowerCase();

    // Skip OTP messages (but not "Never Share OTP" disclaimers in transaction SMS)
    // Whole words only: "otp" is also inside names such as "Hotplate".
    if (_otpIssued.hasMatch(message)) return false;
    if (_otp.hasMatch(message) &&
        !lowerMessage.contains('share otp') &&
        !lowerMessage.contains('share your otp')) {
      return false;
    }

    // Skip adverts that mention amounts ("get Rs.100 CashBack", "T&C").
    if (PromoDetector.isPromotional(message)) {
      return false;
    }

    // Skip promotional messages
    if (_marketing.hasMatch(message)) return false;

    // Failed, declined, pending or upcoming: no money moved.
    final statement = _opensSettled.hasMatch(message)
        ? message.replaceAll(_dueOn, '')
        : message;
    if (PromoDetector.isNotMoved(statement)) {
      return false;
    }

    if (_receiptOnly.hasMatch(message)) return false;

    // Skip payment request messages
    if (lowerMessage.contains('has requested') ||
        lowerMessage.contains('payment request') ||
        lowerMessage.contains('collect request') ||
        lowerMessage.contains('requesting payment') ||
        lowerMessage.contains('requests rs') ||
        lowerMessage.contains('ignore if already paid')) {
      return false;
    }

    // Skip merchant payment acknowledgments
    if (lowerMessage.contains('have received payment')) {
      return false;
    }

    // Skip payment reminder/due messages
    if (lowerMessage.contains('is due') ||
        lowerMessage.contains('min amount due') ||
        lowerMessage.contains('minimum amount due') ||
        lowerMessage.contains('in arrears') ||
        lowerMessage.contains('is overdue') ||
        lowerMessage.contains('ignore if paid') ||
        (lowerMessage.contains('pls pay') && lowerMessage.contains('min of'))) {
      return false;
    }

    // Skip spam / scam / fake SMS (gambling, loan scams, phishing, etc.)
    for (final pattern in CompiledPatterns.allSpamBodyPatterns) {
      if (pattern.hasMatch(message)) {
        return false;
      }
    }

    // Must contain transaction keywords
    const transactionKeywords = [
      'debited',
      'credited',
      'withdrawn',
      'deposited',
      'spent',
      'received',
      'transferred',
      'paid',
      'used',
      'purchase',
      'transaction',
      'payment',
      'sent',
      'refunded',
      'txn of',
      'thank you for using',
    ];

    if (transactionKeywords.any((keyword) => lowerMessage.contains(keyword))) {
      return true;
    }

    // Dr./Cr. abbreviations used by BOB and other banks
    // e.g. "Rs.34.00 Dr. from A/C" or "Cr. to gsrtc111@icici"
    if (RegExp(r'\b(?:dr|cr)\.\s', caseSensitive: false).hasMatch(message)) {
      return true;
    }

    return false;
  }

  /// SBI and others leave the currency out: "debited by 60.0".
  static final _bareAmount = RegExp(
    r'\b(?:debited|credited)\s+(?:by|with)\s+([0-9][0-9,]*(?:\.[0-9]{1,2})?)(?![0-9])',
    caseSensitive: false,
  );
  static final _balanceLabel = RegExp(
    r'\b(?:bal|balance|limit|lmt|avlbl\s+amt)\b\s*(?:is|of)?\s*[:.\-]?\s*$',
    caseSensitive: false,
  );

  /// Extract transaction amount from SMS
  double? extractAmount(String message) {
    final stated = _bareAmount.firstMatch(message);
    if (stated != null) {
      return double.tryParse(stated.group(1)!.replaceAll(',', ''));
    }

    // Common patterns for amount extraction
    // rs[.:] handles both "Rs.207" and "Rs:207" (Union Bank uses colon)
    final patterns = [
      RegExp(
        r'(?:rs[.:]?|inr|₹)\s*([0-9,]+(?:\.[0-9]{1,2})?)',
        caseSensitive: false,
      ),
      RegExp(
        r'([0-9,]+(?:\.[0-9]{1,2})?)\s*(?:rs[.:]?|inr|₹)',
        caseSensitive: false,
      ),
      RegExp(
        r'(?:amount|amt)\s*(?:of)?\s*(?:rs[.:]?|inr|₹)?\s*([0-9,]+(?:\.[0-9]{1,2})?)',
        caseSensitive: false,
      ),
    ];

    for (final pattern in patterns) {
      for (final match in pattern.allMatches(message)) {
        // What is left is not what was spent.
        if (_balanceLabel.hasMatch(message.substring(0, match.start))) continue;
        final amountStr = match.group(1)!.replaceAll(',', '');
        final amount = double.tryParse(amountStr);
        if (amount != null && amount > 0) {
          return amount;
        }
      }
    }

    return null;
  }

  static final _yourAccountDebited = RegExp(
    r'\b(?:your|ur)\s+(?:a/?c|acct|account)\b.{0,60}?\bdebited\b.*\bcredited\b',
    caseSensitive: false,
  );
  static final _receivedFromYou = RegExp(
    r'\breceived\s+(?:rs|inr|₹).*\bfrom\s+(?:your|ur)\b',
    caseSensitive: false,
  );
  static final _sentOut = RegExp(
    r'\b(?:sent|transferred)\b(?!\s+to\s+(?:your|ur)\b)',
    caseSensitive: false,
  );

  /// Extract transaction type (debit/credit/income)
  TransactionType? extractTransactionType(String message) {
    final lowerMessage = message.toLowerCase();

    // Credit card transactions
    if (lowerMessage.contains('block cc') ||
        lowerMessage.contains('block pcc')) {
      return TransactionType.credit;
    }

    // Normalize Dr./Cr. abbreviations to debited/credited for unified handling
    // e.g. "Rs.34.00 Dr. from A/C" → "Rs.34.00 debited from A/C"
    //       "Cr. to gsrtc111@icici" → "credited to gsrtc111@icici"
    String normalizedMessage = lowerMessage;
    normalizedMessage = normalizedMessage.replaceAll(
      RegExp(r'\bdr\.\s'),
      'debited ',
    );
    normalizedMessage = normalizedMessage.replaceAll(
      RegExp(r'\bcr\.\s'),
      'credited ',
    );

    // When BOTH "debited" and "credited" appear, use position & context:
    //   "Rs.450 debited A/c...credited to Faisal" → expense (your money left)
    //   "Rs.450 credited...debited from sender"   → income  (rare, but possible)
    final hasDebited = normalizedMessage.contains('debited');
    final hasCredited = normalizedMessage.contains('credited');
    if (hasDebited && hasCredited) {
      final debitIdx = normalizedMessage.indexOf('debited');
      final creditIdx = normalizedMessage.indexOf('credited');
      // "credited to <name>" means money went TO someone else → expense
      // "credited to your" means money came TO you → income
      // "Your a/c XX1 is debited ... credited to a/c XX2": theirs, not yours.
      if (_yourAccountDebited.hasMatch(normalizedMessage)) {
        return TransactionType.expense;
      }
      final creditedToYour = RegExp(
        r'credited\s+to\s+(?:your|ur|a/?c|ac\b)',
        caseSensitive: false,
      ).hasMatch(normalizedMessage);
      if (creditedToYour) {
        return TransactionType.income;
      }
      // Whichever keyword appears first describes YOUR account
      return debitIdx < creditIdx
          ? TransactionType.expense
          : TransactionType.income;
    }

    // "<name> has received Rs 21 from your A/c"
    if (_receivedFromYou.hasMatch(normalizedMessage)) {
      return TransactionType.expense;
    }

    // Income keywords
    if (hasCredited ||
        normalizedMessage.contains('deposited') ||
        normalizedMessage.contains('received') ||
        normalizedMessage.contains('refund')) {
      return TransactionType.income;
    }

    // Expense keywords
    if (hasDebited ||
        normalizedMessage.contains('withdrawn') ||
        normalizedMessage.contains('spent') ||
        normalizedMessage.contains('used') ||
        normalizedMessage.contains('paid') ||
        normalizedMessage.contains('purchase') ||
        normalizedMessage.contains('payment') ||
        normalizedMessage.contains('transaction') ||
        normalizedMessage.contains('txn of') ||
        normalizedMessage.contains('thank you for using') ||
        _sentOut.hasMatch(normalizedMessage)) {
      return TransactionType.expense;
    }

    return null;
  }

  /// Extract merchant name from SMS
  String? extractMerchant(String message, String sender) {
    // Match Kotlin's CompiledPatterns.Merchant.ALL_PATTERNS order
    // But handle UPI VPAs with dots better
    final patterns = [
      // VPA pattern: "credited to VPA GSRTC111@icici" - highest priority
      RegExp(r'VPA\s+([^@\s]+)@', caseSensitive: false),
      // UPI path: "UPI/DR/634900000007/Asha Foods Value 14-DEC-2026"
      RegExp(
        r'UPI/(?:DR|CR|P2M|P2A)/\w+/([^/\n]+?)(?:\s+Value\b|\s+on\s+\d|/|\.|$)',
        caseSensitive: false,
      ),
      // TO_PATTERN: to [MERCHANT] followed by (UPI, on, was, or end/dot)
      RegExp(
        r'\bto[:\s]\s*([^(\n]+?)(?:\s+\(UPI|\s+on\s+\d{2}|\s+was|\s+Ref|[\.$])',
        caseSensitive: false,
      ),
      // FROM_PATTERN
      RegExp(
        r'from\s+([^(\n]+?)(?:\s+\(UPI|\s+on\s+\d{2}|\s+was|[\.$])',
        caseSensitive: false,
      ),
      // AT_PATTERN: at [MERCHANT] followed by (on, made, Ref, or end/dot)
      RegExp(
        r'at\s+([^\.\n]+?)(?:\s+on|\s+made|\s+Ref|[\.$])',
        caseSensitive: false,
      ),
      // FOR_PATTERN
      RegExp(
        r'for\s+([^\.\n]+?)(?:\s+on|\s+at|\s+Ref|[\.$])',
        caseSensitive: false,
      ),
    ];

    for (final pattern in patterns) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        final rawMerchant = match.group(1)!.trim();
        // Skip if this looks like an account reference (e.g. "A/c ...3")
        if (RegExp(r'^A/c\b', caseSensitive: false).hasMatch(rawMerchant)) {
          continue;
        }
        // Extract merchant from UPI VPA if present (handles user@bank format)
        final extractedMerchant = extractMerchantFromUpiVpa(rawMerchant);
        final cleanedMerchant = cleanMerchantName(extractedMerchant);
        if (isValidMerchant(cleanedMerchant)) {
          return cleanedMerchant;
        }
      }
    }

    return null;
  }

  /// Extracts merchant name from UPI VPA (Virtual Payment Address).
  /// Examples:
  /// - "paytmqr123@paytm" -> "paytm123"
  /// - "merchant@ybl" -> "merchant"
  /// - "phonepe.12345@ybl" -> "phonepe 12345"
  /// - "Regular Merchant" -> "Regular Merchant"
  String extractMerchantFromUpiVpa(String merchant) {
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
    final qrSuffixes = ['qr', 'merchant', 'pay'];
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

    // Replace dots and underscores with spaces for better readability
    cleanedName = cleanedName.replaceAll('.', ' ').replaceAll('_', ' ').trim();
    // Collapse multiple spaces
    cleanedName = cleanedName.replaceAll(RegExp(r'\s+'), ' ');

    // If the cleaned name is too short or has no letters, return the original handle
    if (cleanedName.length < 3 || !RegExp(r'[a-zA-Z]').hasMatch(cleanedName)) {
      return upiHandle;
    }

    return cleanedName;
  }

  static final _notAPayee = RegExp(
    r'^(?:your\b|a/?c\b|(?:rs|inr)\b|\d{6,}\s)|\bto\s+report\b',
    caseSensitive: false,
  );

  /// Validates if extracted merchant name is useful
  bool isValidMerchant(String name) {
    if (name.length < 3) return false;
    if (RegExp(r'^\d+$').hasMatch(name)) return false;
    // The user's own account, an amount or a helpline number is not a payee.
    if (_notAPayee.hasMatch(name)) return false;
    if (name.contains('@')) return false;
    if (!RegExp(r'[a-zA-Z]').hasMatch(name)) return false;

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
      'using',
      'upi',
      'ref',
      'reference',
      'transaction',
      'card',
      'account',
      'bank',
      'hdfc',
      'hdfc bank',
      'sbi',
      'icici',
      'icici bank',
      'axis',
      'axis bank',
      'kotak',
      'yes bank',
      'pnb',
      'bob',
      'credit card',
      'debit card',
    };

    if (invalid.contains(name.toLowerCase().trim())) return false;

    // Reject "XXX Bank" patterns
    final lower = name.toLowerCase().trim();
    if (RegExp(
          r'^[\w\s]*\bbank\b[\w\s]*$',
          caseSensitive: false,
        ).hasMatch(lower) &&
        lower.split(' ').length <= 3) {
      return false;
    }

    return true;
  }

  /// Clean merchant name by removing common suffixes
  String cleanMerchantName(String merchant) {
    return merchant
        .replaceAll(
          RegExp(
            r'\s+(?:on|at|via|using|thru|through)\s+.*|\s*/\s*UPI\b.*',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(
          RegExp(
            r'\s+(?:avbl|avl|available)\s+(?:bal|balance|limit|lmt).*',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(RegExp(r'[^\w\s&\-]'), '')
        .trim();
  }

  /// Extract reference/transaction ID
  String? extractReference(String message) {
    final patterns = [
      // "UPI Ref:DR/979247477" - extract numeric part after DR/
      RegExp(r'UPI\s+Ref[:\s]+DR/([0-9]+)', caseSensitive: false),
      // "UPI Ref no 979247477496" or "UPI Ref:979247477"
      RegExp(r'UPI\s+Ref\s+(?:no\.?\s+)?([a-z0-9]+)', caseSensitive: false),
      RegExp(
        r'(?:ref|reference|txn|transaction|upi\s*ref)[\s:]+([a-z0-9]+)',
        caseSensitive: false,
      ),
      RegExp(r'(?:id|ref):\s*([a-z0-9]+)', caseSensitive: false),
    ];

    for (final pattern in patterns) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        return match.group(1);
      }
    }

    return null;
  }

  /// Extract account last 4 digits
  String? extractAccountLast4(String message) {
    final patterns = [
      // Explicit ending format: a/c ending 1234 or A/c ending in 1234
      RegExp(
        r'a/c\s*(?:no\.?\s*)?(?:ending|ends|end)\s*(?:in\s+)?(?:x+|\*+)?(\d{3,4})',
        caseSensitive: false,
      ),
      // Standard masked: a/c XX1234 or a/c XXXX1234 or a/c no. XXXXXXXXXXX0693
      RegExp(r'a/c\s*(?:no\.?\s*)?(?:x+|\*+)(\d{3,4})', caseSensitive: false),
      // Ellipsis format: A/c ...3 or A/c ....0693
      RegExp(r'a/c\s*(?:no\.?\s*)?\.{2,}(\d{1,4})', caseSensitive: false),
      RegExp(r'card\s*(?:x+|\*+)?(\d{4})', caseSensitive: false),
      RegExp(r'xx(\d{4})', caseSensitive: false),
    ];

    for (final pattern in patterns) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        return match.group(1);
      }
    }

    return null;
  }

  /// Extract account balance
  double? extractBalance(String message) {
    final patterns = [
      // "Clear Bal Rs.8168.15" format used by some banks (e.g. BGGB)
      RegExp(
        r'Clear\s+Bal\s+Rs[.:]?\s*([0-9,]+(?:\.[0-9]{2})?)',
        caseSensitive: false,
      ),
      RegExp(
        r'(?:balance|bal|avl\s*bal|clear\s*bal)(?!\s*(?:limit|lmt))[:\s]*(?:rs[.:]?|inr|₹)?\s*([0-9,]+(?:\.[0-9]{1,2})?)',
        caseSensitive: false,
      ),
    ];

    for (final pattern in patterns) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        final balanceStr = match.group(1)!.replaceAll(',', '');
        return double.tryParse(balanceStr);
      }
    }

    return null;
  }

  /// Extract available credit limit
  double? extractAvailableLimit(String message) {
    final patterns = [
      RegExp(
        r'(?:available|avl\.?|curr(?:ent)?\s*avl\.?)\s*(?:cr\.?\s*|credit\s*|bal\s*/?\s*)?(?:limit|lmt)(?:\s+is)?[:\s]*(?:rs\.?|inr|₹)?\s*([0-9,]+(?:\.[0-9]{1,2})?)',
        caseSensitive: false,
      ),
      RegExp(
        r'(?:credit\s*)?limit\s+avail(?:able)?(?:\s+is)?[:\s]*(?:rs\.?|inr|₹)?\s*([0-9,]+(?:\.[0-9]{1,2})?)',
        caseSensitive: false,
      ),
      RegExp(
        r'(?:available|avl\.?)\s*(?:bal\s*/?\s*limit|balance\s*/?\s*limit)[:\s]*(?:rs\.?|inr|₹)?\s*([0-9,]+(?:\.[0-9]{1,2})?)',
        caseSensitive: false,
      ),
    ];

    for (final pattern in patterns) {
      final match = pattern.firstMatch(message);
      if (match != null) {
        final limitStr = match.group(1)!.replaceAll(',', '');
        return double.tryParse(limitStr);
      }
    }

    return null;
  }

  /// Detect if transaction is from a card
  bool detectIsCard(String message) {
    final lowerMessage = message.toLowerCase();
    return lowerMessage.contains('card') ||
        lowerMessage.contains('block cc') ||
        lowerMessage.contains('block dc');
  }
}
