import 'package:flutter/foundation.dart';
import '../models/transaction_model.dart';
import 'database_helper.dart';
import 'bank_parser.dart';

class ParseResult {
  final Transaction? transaction;
  final bool isIgnored;
  final String? failureReason;

  ParseResult({this.transaction, this.isIgnored = false, this.failureReason});
}

class SmsParser {
  // Enhanced keywords for transaction type detection
  // NOTE: 'credit' is removed because it matches 'credit card' which is usually a DEBIT
  static const _creditKeywords = [
    'credited',
    'deposited',
    'received',
    'refund',
    'cashback',
    'added',
    'unblocked',
    'released',
    'lien removed',
    'revoked',
  ];
  static const _debitKeywords = [
    'debited',
    'spent',
    'purchased',
    'paid',
    'sent',
    'withdrawn',
    'transfer',
    'debit',
    'payment',
    'blocked',
    'lien marked',
    'asba',
  ];

  // Category keywords for smart categorization
  static const Map<String, List<String>> _categoryKeywords = {
    'Food & Dining': [
      'swiggy',
      'zomato',
      'restaurant',
      'cafe',
      'food',
      'dominos',
      'pizza',
      'mcdonald',
      'kfc',
      'burger',
    ],
    'Transportation': [
      'uber',
      'ola',
      'rapido',
      'metro',
      'petrol',
      'fuel',
      'parking',
      'fastag',
      'toll',
    ],
    'Shopping': [
      'amazon',
      'flipkart',
      'myntra',
      'ajio',
      'mall',
      'store',
      'shop',
      'retail',
    ],
    'Entertainment': [
      'netflix',
      'prime',
      'hotstar',
      'spotify',
      'youtube',
      'movie',
      'cinema',
      'bookmyshow',
    ],
    'Utilities': [
      'electricity',
      'water',
      'gas',
      'internet',
      'broadband',
      'mobile',
      'recharge',
      'bill',
    ],
    'Healthcare': [
      'hospital',
      'pharmacy',
      'medical',
      'doctor',
      'clinic',
      'apollo',
      'medicine',
    ],
    'Education': [
      'school',
      'college',
      'university',
      'course',
      'tuition',
      'book',
    ],
    'Fitness': ['gym', 'cultfit', 'yoga', 'sports', 'fitness'],
    'Banking': ['atm', 'bank', 'transfer', 'upi', 'imps', 'neft', 'rtgs'],
    'IPO': ['ipo', 'asba', 'lien', 'blocked', 'allotment'],
  };

  // ... (Bank patterns remain) ...
  static const Map<String, String> _bankPatterns = {
    'HDFCBK': 'HDFC Bank',
    'ICICIB': 'ICICI Bank',
    'SBIINB': 'SBI',
    'AXISBK': 'Axis Bank',
    'KOTAKB': 'Kotak Bank',
    'PNBSMS': 'PNB',
    'BOISMS': 'Bank of India',
    'CANBNK': 'Canara Bank',
    'UNIONB': 'Union Bank',
    // UPI App patterns
    'PHONPE': 'PhonePe',
    'GOOGLEPAY': 'Google Pay',
    'GPAY': 'Google Pay',
    'BHIMUPI': 'BHIM',
    'PAYTM': 'Paytm',
  };

  ParseResult parse(String sender, String body, int timestamp) {
    // First try the enhanced bank parser system
    final parsedTransaction = BankParserFactory.parseTransaction(
      body,
      sender,
      timestamp,
    );
    if (parsedTransaction != null) {
      final transaction = parsedTransaction.toTransaction();
      // Apply smart categorization
      final category = _categorizeTransaction(
        transaction.merchantName,
        body.toLowerCase(),
      );
      // Return new transaction with updated category
      final updatedTransaction = Transaction(
        id: transaction.id,
        amount: transaction.amount,
        merchantName: transaction.merchantName,
        category: category,
        type: transaction.type,
        date: transaction.date,
        description: transaction.description,
        smsBody: transaction.smsBody,
        bankName: transaction.bankName,
        accountNumber: transaction.accountNumber,
        isRecurring: transaction.isRecurring,
        isDeleted: transaction.isDeleted,
        reference: transaction.reference,
        balance: transaction.balance,
        creditLimit: transaction.creditLimit,
        isFromCard: transaction.isFromCard,
        currency: transaction.currency,
        fromAccount: transaction.fromAccount,
        toAccount: transaction.toAccount,
        transactionHash: transaction.transactionHash,
      );
      return ParseResult(transaction: updatedTransaction);
    }

    // Fallback to original parser for unrecognized banks
    return _fallbackParse(sender, body, timestamp);
  }

  ParseResult _fallbackParse(String sender, String body, int timestamp) {
    // 1. Check if it is a transactional message
    final lowerBody = body.toLowerCase();

    // Check for investment/mandate SMS (should be holdings, not transactions)
    if (_isInvestmentSMS(lowerBody)) {
      _parseInvestmentSMS(sender, body, timestamp).catchError((e) {
        if (kDebugMode) print('❌ Error parsing investment SMS: $e');
      });
      return ParseResult(isIgnored: true, failureReason: 'Investment');
    }

    // Skip OTP messages (like Kotlin code)
    if (lowerBody.contains('otp') ||
        lowerBody.contains('one time password') ||
        lowerBody.contains('verification code')) {
      return ParseResult(isIgnored: true, failureReason: 'OTP');
    }

    // Skip recharge promotional messages (CRITICAL FIX)
    // Pattern: "Recharge your..." or "Recharge family member..." without actual account debit
    if (lowerBody.contains('recharge') && 
        !lowerBody.contains('a/c') && 
        !lowerBody.contains('account') &&
        !lowerBody.contains('debited') &&
        !lowerBody.contains('credited')) {
      return ParseResult(isIgnored: true, failureReason: 'Recharge promotional');
    }

    // Skip promotional messages (like Kotlin code)
    if (lowerBody.contains('offer') ||
        lowerBody.contains('discount') ||
        lowerBody.contains('cashback offer') ||
        lowerBody.contains('win ') ||
        lowerBody.contains('show that you care') ||
        lowerBody.contains('enjoy special benefits') ||
        lowerBody.contains('click here') ||
        lowerBody.contains('tap here') ||
        lowerBody.contains('download') ||
        body.contains('p.paytm.me') ||
        body.contains('bit.ly') ||
        body.contains('http://') ||
        body.contains('https://')) {
      return ParseResult(isIgnored: true, failureReason: 'Promotional');
    }

    // Skip payment request messages (like Kotlin code)
    if (lowerBody.contains('has requested') ||
        lowerBody.contains('payment request') ||
        lowerBody.contains('collect request') ||
        lowerBody.contains('requesting payment') ||
        lowerBody.contains('requests rs') ||
        lowerBody.contains('ignore if already paid')) {
      return ParseResult(isIgnored: true, failureReason: 'Payment request');
    }

    // Skip merchant payment acknowledgments (like Kotlin code)
    if (lowerBody.contains('have received payment')) {
      return ParseResult(isIgnored: true, failureReason: 'Payment acknowledgment');
    }

    // Skip payment reminder/due messages (like Kotlin code)
    if (lowerBody.contains('is due') ||
        lowerBody.contains('min amount due') ||
        lowerBody.contains('minimum amount due') ||
        lowerBody.contains('in arrears') ||
        lowerBody.contains('is overdue') ||
        lowerBody.contains('ignore if paid') ||
        (lowerBody.contains('pls pay') && lowerBody.contains('min of'))) {
      return ParseResult(isIgnored: true, failureReason: 'Payment reminder');
    }

    // Must contain transaction keywords (like Kotlin code)
    bool isCredit = _creditKeywords.any(
      (keyword) => lowerBody.contains(keyword),
    );
    bool isDebit = _debitKeywords.any((keyword) => lowerBody.contains(keyword));

    if (!isCredit && !isDebit) {
      return ParseResult(
        isIgnored: true,
        failureReason: 'No debit/credit keywords',
      );
    }

    // 2. Extract Amount with improved patterns
    double? amount;

    // Try multiple amount patterns
    final amountPatterns = [
      RegExp(
        r'(?:rs\.?|inr|₹)\s*([0-9,]+(?:\.[0-9]{1,2})?)',
        caseSensitive: false,
      ),
      RegExp(
        r'([0-9,]+(?:\.[0-9]{1,2})?)\s*(?:rs\.?|inr|₹)',
        caseSensitive: false,
      ),
      RegExp(
        r'(?:amount|amt|sum)(?:\s+of)?\s+(?:rs\.?|inr|₹)?\s*([0-9,]+(?:\.[0-9]{1,2})?)',
        caseSensitive: false,
      ),
    ];

    for (var pattern in amountPatterns) {
      final match = pattern.firstMatch(body);
      if (match != null) {
        String amountStr = match.group(1)!.replaceAll(',', '');
        amount = double.tryParse(amountStr);
        if (amount != null && amount > 0) break;
      }
    }

    if (amount == null || amount == 0) {
      return ParseResult(
        isIgnored: false,
        failureReason: 'Could not extract amount',
      );
    }

    // 3. Extract Merchant with improved logic
    String merchant = _extractMerchant(body, lowerBody);

    // 4. Extract Bank Name
    String bankName = _extractBankName(sender);

    // 5. Extract Account Info
    String? accountLast4 = _extractAccountNumber(body);

    // 6. Extract UPI/Transaction Reference (optional, like Kotlin code)
    String? reference = _extractReference(body);

    // 7. Determine Category based on merchant and body
    String category = _categorizeTransaction(merchant, lowerBody);

    // 8. Determine Type (handle special cases)
    TransactionType type = _determineTransactionType(
      isCredit,
      isDebit,
      lowerBody,
    );

    // Create transaction
    final transaction = Transaction(
      amount: amount,
      merchantName: merchant,
      category: category,
      type: type,
      date: DateTime.fromMillisecondsSinceEpoch(timestamp),
      smsBody: body,
      bankName: bankName,
      accountNumber: accountLast4,
      isRecurring: _detectRecurring(lowerBody),
      reference: reference, // Include transaction reference
    );

    return ParseResult(transaction: transaction);
  }

  String _extractMerchant(String body, String lowerBody) {
    String merchant = "Unknown";

    // IPO Blocked Pattern: "blocked for [NAME]" or "lien marked for [NAME]"
    final ipoPattern = RegExp(
      r'(?:blocked|lien marked|lien|asba)\s+(?:for|against)\s+([A-Za-z0-9\s&\.\-]{3,40})(?:\s+application|ipo|\.|$)',
      caseSensitive: false,
    );
    var match = ipoPattern.firstMatch(body);
    if (match != null) {
      merchant = match.group(1)!.trim();
      return _cleanMerchantName(merchant);
    }

    // UPI-Specific Patterns (PhonePe, GPay, BHIM)
    // ... existing patterns ...

    // Pattern 1: PhonePe format - "paid to MERCHANT" or "sent to MERCHANT"
    final phonepePattern = RegExp(
      r'(?:paid|sent)\s+to\s+([A-Za-z0-9\s@\.\-]{3,40})(?:\s+via|\s+using|\s+on|\.)',
      caseSensitive: false,
    );
    match = phonepePattern.firstMatch(body);
    if (match != null) {
      merchant = match.group(1)!.trim();
      if (merchant.contains('@')) {
        merchant = merchant.split('@')[0];
      }
      return _cleanMerchantName(merchant);
    }

    // Pattern 2: GPay format - "You paid MERCHANT" or "Payment to MERCHANT"
    final gpayPattern = RegExp(
      r'(?:you paid|payment to|paid to)\s+([A-Za-z0-9\s@\.\-]{3,40})(?:\s+via|\s+using|\s+on|\.)',
      caseSensitive: false,
    );
    match = gpayPattern.firstMatch(body);
    if (match != null) {
      merchant = match.group(1)!.trim();
      if (merchant.contains('@')) {
        merchant = merchant.split('@')[0];
      }
      return _cleanMerchantName(merchant);
    }

    // Pattern 3: BHIM format - "Transfer to MERCHANT" or "UPI transfer to MERCHANT"
    final bhimPattern = RegExp(
      r'(?:transfer|upi)\s+to\s+([A-Za-z0-9\s@\.\-]{3,40})(?:\s+via|\s+using|\s+on|\.)',
      caseSensitive: false,
    );
    match = bhimPattern.firstMatch(body);
    if (match != null) {
      merchant = match.group(1)!.trim();
      if (merchant.contains('@')) {
        merchant = merchant.split('@')[0];
      }
      return _cleanMerchantName(merchant);
    }

    // Pattern 4: VPA/UPI ID patterns - "merchant@paytm" or "merchant@ybl"
    final upiIdPattern = RegExp(
      r'(?:to|vpa:?|id:?)\s*([a-z0-9\-\.]{3,30})@(?:paytm|ybl|okaxis|okhdfcbank|okicici|oksbi)',
      caseSensitive: false,
    );
    match = upiIdPattern.firstMatch(body);
    if (match != null) {
      merchant = match.group(1)!;
      return _cleanMerchantName(merchant);
    }

    // Pattern 5: UPI Reference Pattern (Common in Bank SMS)
    // "UPI-PIN ... to MERCHANT (UPI Ref ...)" or "UPI/1234/MERCHANT/..."
    final upiRefPattern = RegExp(
      r'UPI/(?:[0-9]+)/([A-Za-z0-9\s\.]+)/(?:[A-Za-z0-9]+)',
      caseSensitive: false,
    );
    match = upiRefPattern.firstMatch(body);
    if (match != null) {
      merchant = match.group(1)!.trim();
      return _cleanMerchantName(merchant);
    }

    // Pattern 6: "Info: UPI/MERCHANT/..." or "Ref: ... sent to MERCHANT"
    // Handle "sent to X via UPI" generic case
    final sentToUpiPattern = RegExp(
      r'(?:sent|paid|transfer)\s+(?:Rs\.?|INR|₹)?\s*[\d,.]+\s+to\s+([A-Za-z0-9\s\.]+?)\s+(?:via|using)?\s*UPI',
      caseSensitive: false,
    );
    match = sentToUpiPattern.firstMatch(body);
    if (match != null) {
      merchant = match.group(1)!.trim();
      return _cleanMerchantName(merchant);
    }

    // Pattern 5: "at MERCHANT" or "to MERCHANT" (general)
    final atPattern = RegExp(
      r'\b(?:at|to)\s+([A-Z][A-Za-z0-9\s&\-]{2,30})',
      caseSensitive: true,
    );
    match = atPattern.firstMatch(body);
    if (match != null) {
      merchant = match.group(1)!.trim();
      return _cleanMerchantName(merchant);
    }

    // Pattern 6: "on MERCHANT" (for card transactions)
    final onPattern = RegExp(
      r'\bon\s+([A-Z][A-Za-z0-9\s&\-]{2,30})',
      caseSensitive: true,
    );
    match = onPattern.firstMatch(body);
    if (match != null) {
      merchant = match.group(1)!.trim();
      return _cleanMerchantName(merchant);
    }

    // Pattern 7: Look for capitalized words after transaction keywords
    final merchantPattern = RegExp(
      r'(?:debited|credited|paid|sent|received)(?:\s+(?:from|to|at|on))?\s+([A-Z][A-Za-z0-9\s&\-]{2,30})',
    );
    match = merchantPattern.firstMatch(body);
    if (match != null) {
      merchant = match.group(1)!.trim();
      return _cleanMerchantName(merchant);
    }

    // Fallback: Check for known merchants
    for (var category in _categoryKeywords.values) {
      for (var keyword in category) {
        if (lowerBody.contains(keyword)) {
          return keyword.toUpperCase();
        }
      }
    }

    return "Unknown Merchant";
  }

  String _cleanMerchantName(String merchant) {
    // Remove common suffixes and clean up
    merchant = merchant
        .replaceAll(
          RegExp(
            r'\s+(?:on|at|via|using|through|from)\s+.*',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(RegExp(r'\s+A/C\s+.*', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+XX\d+', caseSensitive: false), '')
        .replaceAll(RegExp(r'[^\w\s&\-]'), '')
        .trim();

    if (merchant.length > 30) {
      merchant = merchant.substring(0, 30);
    }

    return merchant.isEmpty ? "Unknown Merchant" : merchant;
  }

  String _extractBankName(String sender) {
    // Check against known bank patterns
    for (var entry in _bankPatterns.entries) {
      if (sender.toUpperCase().contains(entry.key)) {
        return entry.value;
      }
    }

    // Return sender if no match
    return sender;
  }

  String? _extractAccountNumber(String body) {
    // Pattern for account numbers (last 4 digits)
    final patterns = [
      RegExp(r'A/C\s*(?:X+|x+|\*+)?(\d{4})', caseSensitive: false),
      RegExp(r'account\s*(?:X+|x+|\*+)?(\d{4})', caseSensitive: false),
      RegExp(r'card\s*(?:X+|x+|\*+)?(\d{4})', caseSensitive: false),
      RegExp(r'XX(\d{4})', caseSensitive: false),
    ];

    for (var pattern in patterns) {
      final match = pattern.firstMatch(body);
      if (match != null) {
        return match.group(1);
      }
    }

    return null;
  }

  String? _extractReference(String body) {
    // Extract UPI reference number or transaction ID
    final patterns = [
      RegExp(r'UPI\s*(?:Ref|Reference|ID|Trans)\.?\s*(?:No\.?|Number)?\s*:?\s*([A-Z0-9]{8,16})', caseSensitive: false),
      RegExp(r'(?:Ref|Reference|Trans(?:action)?)\s*(?:No\.?|Number|ID)?\s*:?\s*([A-Z0-9]{6,20})', caseSensitive: false),
      RegExp(r'(?:UTR|RRN)\s*:?\s*([A-Z0-9]{10,16})', caseSensitive: false),
      RegExp(r'Transaction\s*ID\s*:?\s*([A-Z0-9]{8,20})', caseSensitive: false),
    ];

    for (var pattern in patterns) {
      final match = pattern.firstMatch(body);
      if (match != null) {
        return match.group(1);
      }
    }

    return null;
  }

  String _categorizeTransaction(String merchant, String lowerBody) {
    // Check for IPO specific
    if (lowerBody.contains('ipo') ||
        lowerBody.contains('asba') ||
        lowerBody.contains('blocked') ||
        lowerBody.contains('lien')) {
      if (lowerBody.contains('unblocked') ||
          lowerBody.contains('revoked') ||
          lowerBody.contains('removed')) {
        return 'IPO Refund';
      }
      return 'IPO Application';
    }

    final merchantLower = merchant.toLowerCase();

    // Check merchant name and body against category keywords
    for (var entry in _categoryKeywords.entries) {
      for (var keyword in entry.value) {
        if (merchantLower.contains(keyword) || lowerBody.contains(keyword)) {
          return entry.key;
        }
      }
    }

    return 'Uncategorized';
  }

  TransactionType _determineTransactionType(
    bool isCredit,
    bool isDebit,
    String lowerBody,
  ) {
    // IPO Unblock = Income (Refund)
    if (lowerBody.contains('unblocked') ||
        lowerBody.contains('revoked') ||
        lowerBody.contains('lien removed')) {
      return TransactionType.income;
    }

    // IPO Block = Expense
    if (lowerBody.contains('blocked') ||
        lowerBody.contains('lien marked') ||
        lowerBody.contains('asba')) {
      return TransactionType.expense;
    }

    // Special case: Refunds are credits
    if (lowerBody.contains('refund') || lowerBody.contains('cashback')) {
      return TransactionType.credit;
    }

    // IMPORTANT: If BOTH credit and debit keywords found, DEBIT takes priority
    // This handles cases like "credit card debited" correctly
    if (isDebit && isCredit) {
      return TransactionType.expense;
    }

    // Special case: Transfers
    if (lowerBody.contains('transfer') || lowerBody.contains('upi')) {
      return isCredit ? TransactionType.income : TransactionType.expense;
    }

    // Default logic - debit first, then credit
    if (isDebit) return TransactionType.expense;
    if (isCredit) return TransactionType.income;

    // Fallback to expense if unclear
    return TransactionType.expense;
  }

  // Investment SMS detection - UPDATED
  bool _isInvestmentSMS(String lowerBody) {
    // Exclude IPO Blocks/Unblocks - we want them as Transactions now!
    if ((lowerBody.contains('blocked') ||
            lowerBody.contains('lien') ||
            lowerBody.contains('asba')) &&
        lowerBody.contains('ipo')) {
      return false; // Handle in main parse() as transaction
    }

    // Check for allotment/credited shares - this IS an investment entry
    if (lowerBody.contains('allotted') ||
        lowerBody.contains('shares credited')) {
      return true;
    }

    // Check for mandate/SIP/investment keywords (but not if it's a revocation)
    return lowerBody.contains('mandate') ||
        lowerBody.contains('sip') ||
        lowerBody.contains('mutual fund') ||
        lowerBody.contains('units allotted') ||
        lowerBody.contains('shares allotted') ||
        lowerBody.contains('stock purchase') ||
        lowerBody.contains('funds unblocked') ||
        (lowerBody.contains('upi') && lowerBody.contains('mandate'));
  }

  Future<void> _parseInvestmentSMS(String sender, String body, int timestamp) async {
    final lowerBody = body.toLowerCase();

    // Extract investment details - inline amount extraction
    double? amount;

    // Extract amount using same patterns as main parser
    final amountPatterns = [
      RegExp(
        r'(?:rs\.?|inr|₹)\s*(\d+(?:,\d+)*(?:\.\d{1,2})?)',
        caseSensitive: false,
      ),
      RegExp(
        r'(\d+(?:,\d+)*(?:\.\d{1,2})?)\s*(?:rs\.?|inr|₹)',
        caseSensitive: false,
      ),
    ];

    for (var pattern in amountPatterns) {
      final match = pattern.firstMatch(body);
      if (match != null) {
        String amountStr = match.group(1)!.replaceAll(',', '');
        amount = double.tryParse(amountStr);
        if (amount != null && amount > 0) break;
      }
    }

    // For share allotment, amount might be "XX shares" not currency.
    // If currency not found, maybe default to 0 for tracking?
    // Or if it says "debited for allotment", we trap amount.
    if (amount == null) amount = 0.0;

    // Extract company/fund name with multiple patterns
    String name = 'Unknown Investment';

    // Pattern 1: "towards COMPANY NAME for/from"
    var match = RegExp(
      r'(?:to|towards)\s+([A-Za-z\s&.]+?)\s+(?:for|from|via)',
      caseSensitive: false,
    ).firstMatch(body);
    if (match != null) {
      name = match.group(1)!.trim();
    } else {
      // Pattern for Allotment: "shares of COMPANY credited" or "COMPANY shares allotted"
      match = RegExp(
        r'shares\s+of\s+([A-Za-z\s&.]+?)\s+(?:credited|allotted)',
        caseSensitive: false,
      ).firstMatch(body);
      if (match != null) {
        name = match.group(1)!.trim();
      } else {
        match = RegExp(
          r'([A-Za-z\s&.]+?)\s+(?:shares|units)\s+(?:credited|allotted)',
          caseSensitive: false,
        ).firstMatch(body);
        if (match != null) {
          name = match.group(1)!.trim();
        }
      }
    }

    // Fallback patterns...
    if (name == 'Unknown Investment') {
      // ... existing patterns ...
      // Pattern 2: "User: Paid Rs XX to MERCHANT"
      match = RegExp(
        r'Paid\s+(?:Rs\.?|INR|₹)\s*[\d,.]+\s+to\s+([A-Za-z\s&.]+?)(?:\s+on|\.|$)',
        caseSensitive: false,
      ).firstMatch(body);
      if (match != null) {
        name = match.group(1)!.trim();
      } else {
        // Pattern 3: "Debited using ... to MERCHANT"
        match = RegExp(
          r'to\s+([A-Za-z\s&.]+?)\s+(?:on|Ref|Balance)',
          caseSensitive: false,
        ).firstMatch(body);
        if (match != null) {
          name = match.group(1)!.trim();
        }
      }
    }

    // Cleanup name
    name = name
        .replaceAll(
          RegExp(r'(?:Ref|Bal|Avl|Xs|Xxx).*', caseSensitive: false),
          '',
        )
        .trim();
    if (name.isEmpty) name = 'Unknown Investment';

    if (kDebugMode) print('📈 Extracted investment: $name - ₹$amount');

    // Extract bank name
    String bankName = 'Unknown';
    for (var entry in _bankPatterns.entries) {
      if (sender.toUpperCase().contains(entry.key)) {
        bankName = entry.value;
        break;
      }
    }

    // Check if this is a mandate (subscription) or investment (holding)
    final isMandate =
        lowerBody.contains('mandate') ||
        lowerBody.contains('upi autopay') ||
        lowerBody.contains('recurring payment');

    // Check if this is a REVOCATION (cancellation) message
    final isRevocation =
        lowerBody.contains('revoked') ||
        lowerBody.contains('cancelled') ||
        lowerBody.contains('successfully revoked');

    if (isMandate) {
      // ... existing subscription logic ...
      if (isRevocation) {
        try {
          final subscriptions = await DatabaseHelper.instance
              .readActiveSubscriptions();
          for (var sub in subscriptions) {
            final subName = sub['merchant_name'].toString().toLowerCase();
            final searchName = name.toLowerCase();
            if (subName.contains(searchName) || searchName.contains(subName)) {
              await DatabaseHelper.instance.deleteSubscription(sub['id']);
              if (kDebugMode)
                print('✅ Revoked subscription: ${sub['merchant_name']}');
              break;
            }
          }
        } catch (e) {
          if (kDebugMode) print('❌ Error revoking subscription: $e');
        }
      } else {
        final subscription = {
          'merchant_name': name,
          'amount': amount,
          'next_payment_date': null,
          'state': 'ACTIVE',
          'bank_name': bankName,
          'umn': null,
          'category': 'Subscription',
          'sms_body': body,
          'created_at': DateTime.fromMillisecondsSinceEpoch(
            timestamp,
          ).toIso8601String(),
          'updated_at': DateTime.fromMillisecondsSinceEpoch(
            timestamp,
          ).toIso8601String(),
        };

        try {
          await DatabaseHelper.instance.createSubscription(subscription);
          if (kDebugMode) print('✅ Created subscription: $name - ₹$amount');
        } catch (e) {
          if (kDebugMode) print('⚠️ Subscription already exists: $name');
        }
      }
    } else {
      // Create Transaction entry for investments (Stocks / Mutual Funds)
      // Map to Expense but category 'Investment'
      String type = 'Stock';
      if (lowerBody.contains('mutual fund') || lowerBody.contains('folio'))
        type = 'Mutual Fund';

      final transaction = Transaction(
        amount: amount,
        merchantName: name, // Investment Name
        category: 'Investment',
        type: TransactionType.expense, // Treat as expense (money out)
        date: DateTime.fromMillisecondsSinceEpoch(timestamp),
        smsBody: body,
        bankName: bankName,
        isRecurring: false, // Unless SIP?
        // If SIP, it might have been caught by 'isMandate' above?
        // Logic above handles mandate creation. Here is "Purchase/Allotment".
      );

      try {
        await DatabaseHelper.instance.create(transaction);
        if (kDebugMode)
          print('✅ Created investment transaction: $name - ₹$amount');
      } catch (e) {
        // Ignore duplicate errors
      }
    }
  }

  bool _detectRecurring(String lowerBody) {
    return lowerBody.contains('auto-debit') ||
        lowerBody.contains('recurring') ||
        lowerBody.contains('subscription') ||
        lowerBody.contains('si ') || // Standing Instruction
        lowerBody.contains('standing instruction');
  }
}
