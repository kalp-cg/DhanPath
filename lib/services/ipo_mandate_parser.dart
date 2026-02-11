import '../models/ipo_mandate_model.dart';

class IpoMandateParser {
  /// Parse IPO/Mandate SMS messages
  static IpoMandate? parseIpoMandate(
    String smsBody,
    DateTime receivedDate,
    String sender,
  ) {
    if (!_isIpoMandateMessage(smsBody)) return null;

    // Extract company name
    final companyName = _extractCompanyName(smsBody);
    if (companyName == null) return null;

    // Extract amount (Kotlin-style: Rs13800.00 or Rs 13800.00)
    final amount = _extractAmount(smsBody);
    if (amount == null) return null;

    // Determine status
    final status = _determineStatus(smsBody);

    // Extract account number
    final accountNumber = _extractAccountNumber(smsBody);

    // Extract UPI ID
    final upiId = _extractUpiId(smsBody);

    // Bank name from sender
    final bankName = _extractBankName(sender, smsBody);

    // Revoked date (only if revoked)
    final revokedDate = status == 'REVOKED' ? receivedDate : null;

    return IpoMandate(
      companyName: companyName,
      amount: amount,
      status: status,
      appliedDate: receivedDate,
      revokedDate: revokedDate,
      accountNumber: accountNumber,
      upiId: upiId,
      bankName: bankName,
      smsBody: smsBody,
    );
  }

  static bool _isIpoMandateMessage(String sms) {
    final lower = sms.toLowerCase();

    // STRICT RULES - Must match EXACTLY IPO/Mandate patterns
    // Rule 1: UPI Mandate with company name (not just "mandate")
    final hasUpiMandate =
        lower.contains('upi-mandate') ||
        (lower.contains('upi') && lower.contains('mandate'));
    final hasTowards = lower.contains('towards');
    final hasCompanyIndicator =
        lower.contains('limited') ||
        lower.contains('ltd') ||
        lower.contains('coal') ||
        lower.contains('technologies');

    // Rule 2: IPO specific keywords
    final hasIpoKeyword =
        lower.contains('ipo allot') || lower.contains('ipo application');

    // EXCLUSIONS - NOT an IPO if it contains these
    final isSubscription =
        lower.contains('subscription') ||
        lower.contains('amazon pay') ||
        lower.contains('netflix') ||
        lower.contains('prime') ||
        lower.contains('spotify') ||
        lower.contains('youtube');

    if (isSubscription) return false;

    // Must have UPI mandate structure with company name
    return (hasUpiMandate && hasTowards && hasCompanyIndicator) ||
        hasIpoKeyword;
  }

  static String? _extractCompanyName(String sms) {
    // Pattern: "towards [Company Name] for Rs"
    final towardsMatch = RegExp(
      r'towards\s+([A-Z][A-Za-z\s&.,()-]+?)\s+for\s+Rs',
      caseSensitive: false,
    ).firstMatch(sms);

    if (towardsMatch != null) {
      return towardsMatch.group(1)!.trim();
    }

    // Pattern: "IPO [Company Name]"
    final ipoMatch = RegExp(
      r'IPO\s+([A-Z][A-Za-z\s&.,()-]+)',
      caseSensitive: false,
    ).firstMatch(sms);

    if (ipoMatch != null) {
      // Clean up company name (remove extra words like "application")
      var name = ipoMatch.group(1)!.trim();
      name = name.replaceAll(
        RegExp(r'\s+(application|mandate).*$', caseSensitive: false),
        '',
      );
      return name;
    }

    return null;
  }

  static double? _extractAmount(String sms) {
    // Kotlin-style amount extraction
    // Pattern 1: Rs13800.00 (no space)
    // Pattern 2: Rs 13800.00 (with space)
    // Pattern 3: Rs.13800.00
    // Pattern 4: INR 13800.00

    final patterns = [
      RegExp(r'Rs\.?\s?(\d+(?:,\d+)*(?:\.\d{2})?)'),
      RegExp(r'INR\s?(\d+(?:,\d+)*(?:\.\d{2})?)'),
      RegExp(r'₹\s?(\d+(?:,\d+)*(?:\.\d{2})?)'),
    ];

    for (var pattern in patterns) {
      final match = pattern.firstMatch(sms);
      if (match != null) {
        final amountStr = match.group(1)!.replaceAll(',', '');
        return double.tryParse(amountStr);
      }
    }

    return null;
  }

  static String _determineStatus(String sms) {
    final lower = sms.toLowerCase();

    if (lower.contains('revoked') ||
        lower.contains('unblocked') ||
        lower.contains('released') ||
        lower.contains('cancelled')) {
      return 'REVOKED';
    }

    if (lower.contains('allotted') || lower.contains('allotment')) {
      return 'ALLOTTED';
    }

    if (lower.contains('blocked') ||
        lower.contains('reserved') ||
        lower.contains('created')) {
      return 'ACTIVE';
    }

    // Default to ACTIVE for mandate creation
    return 'ACTIVE';
  }

  static String? _extractAccountNumber(String sms) {
    // Pattern: A/cXXXXXX0445 or A/c XXXXXX0445
    final match = RegExp(r'A/c\s?X+(\d{4})').firstMatch(sms);
    if (match != null) {
      return 'XXXXXX${match.group(1)}';
    }

    // Pattern: XXXXXX0445
    final match2 = RegExp(r'X{4,}(\d{4})').firstMatch(sms);
    if (match2 != null) {
      return 'XXXXXX${match2.group(1)}';
    }

    return null;
  }

  static String? _extractUpiId(String sms) {
    // Pattern: 4bb5d62b6ecc42ff9940a4fd30a044ea@ybl
    final match = RegExp(r'([a-z0-9.]+@[a-z0-9]+)').firstMatch(sms);
    return match?.group(1);
  }

  static String _extractBankName(String sender, String sms) {
    // From sender ID
    if (sender.toUpperCase().contains('SBI')) return 'SBI';
    if (sender.toUpperCase().contains('HDFC')) return 'HDFC Bank';
    if (sender.toUpperCase().contains('ICICI')) return 'ICICI Bank';
    if (sender.toUpperCase().contains('AXIS')) return 'Axis Bank';
    if (sender.toUpperCase().contains('KOTAK')) return 'Kotak Bank';

    // From SMS body
    if (sms.contains('-SBI')) return 'SBI';
    if (sms.contains('-HDFC')) return 'HDFC Bank';
    if (sms.contains('-ICICI')) return 'ICICI Bank';
    if (sms.contains('-AXIS')) return 'Axis Bank';
    if (sms.contains('-KOTAK')) return 'Kotak Bank';

    return 'Unknown Bank';
  }
}
