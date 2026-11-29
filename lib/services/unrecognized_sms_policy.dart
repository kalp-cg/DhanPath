/// Which SMS the parsers could not read are worth keeping for user review.
///
/// The review list exists to surface bank/UPI messages the parsers missed. It
/// must not become a copy of the inbox: OTPs and personal conversations are
/// never stored, and only messages that mention an amount are kept.
class UnrecognizedSmsPolicy {
  /// Upper bound on rows kept; oldest are pruned beyond this.
  static const maxRows = 500;

  static final _amount = RegExp(
    r'(?:rs\.?|inr|₹)\s*[\d,]+(?:\.\d+)?',
    caseSensitive: false,
  );
  static final _otp = RegExp(
    r'\botp\b|one[\s-]time password|verification code|\bpasscode\b',
    caseSensitive: false,
  );

  /// Personal senders are plain phone numbers (e.g. +919812345678); banks and
  /// apps use alphanumeric headers such as VM-HDFCBK or short codes.
  static bool isPersonalSender(String? sender) {
    final s = (sender ?? '').replaceAll(RegExp(r'[\s-]'), '');
    return RegExp(r'^\+?\d{10,13}$').hasMatch(s);
  }

  static bool shouldKeep({required String? sender, required String? body}) {
    final b = body ?? '';
    if (b.trim().isEmpty) return false;
    if (isPersonalSender(sender)) return false;
    if (_otp.hasMatch(b)) return false;
    return _amount.hasMatch(b);
  }
}
