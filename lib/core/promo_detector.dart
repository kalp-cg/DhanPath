/// Tells adverts apart from completed transactions.
///
/// Banks and payment apps send marketing that mentions amounts ("get Rs.100
/// CashBack", "Rs. 6 instant discount"). Recording those as spending would put
/// money in the ledger that never moved, so both the SMS and the notification
/// parsers reject anything this flags.
class PromoDetector {
  /// Phrases that only appear in marketing. Any one is enough.
  static final RegExp _advert = RegExp(
    [
      r"don'?t\s+miss",
      r'instant\s+discount',
      r'no\s+hidden\s+(?:fee|charge|cost)',
      r'\bt\s*&\s*c\b',
      r'\btc$',
      r'get\s+(?:rs\.?|₹|inr)\s*\d[\d,]*\s*(?:cash\s*back|off)',
      r'cash\s*back\s+on\s+\d+\s+payments?',
      r'make\s+\d+\s+payments?',
      r'\bshop\s+at\b',
      r'\bpay\s+via\b',
      r'use\s+(?:promo\s+)?code',
      r'\bcoupon\b',
      r'limited\s+(?:period|time)',
      r'\bhurry\b',
      r'offer\s+valid',
      r'valid\s+till',
      r'\byou\s+can\s+convert\b',
      r'apply\s+now',
      r'pre-?approved',
      r'click\s+here',
      r'recharge\s+now',
      r'(?:best|exclusive|special)\s+offer',
      r'earn\s+up\s*to',
      r'\bwin\s+(?:rs|₹|up\s*to)',
      r'flat\s+\d+\s*%',
      r'\d+\s*%\s+(?:off|discount|cash\s*back)',
    ].join('|'),
    caseSensitive: false,
    multiLine: true,
  );

  /// Words that suggest marketing but also appear in real alerts
  /// ("cashback credited"). Rejected only without a completed-payment verb.
  static final RegExp _soft = RegExp(
    r'\b(?:offers?|discounts?|cash\s*back|spin|rating|reward\s+points)\b',
    caseSensitive: false,
  );

  /// Whole words only: "prepaid" is not "paid", "present" is not "sent".
  static final RegExp _completed = RegExp(
    r'\b(?:debited|credited|spent|withdrawn|paid|sent|received|transferred|deducted)\b',
    caseSensitive: false,
  );

  /// Money that has not moved (yet): failed, declined, requested, upcoming.
  /// Payment apps notify all of these with an amount and often with "paid" or
  /// "debited" in the text, so they must never reach the ledger.
  static final RegExp _notMoved = RegExp(
    [
      r'\b(?:failed|failure|declined|unsuccessful|rejected)\b',
      r'\bcould\s+not\s+be\s+(?:processed|completed)\b',
      r'\b(?:pending|on\s+hold|in\s+progress)\b',
      r'\bblocked\s+in\s+your\b',
      r'\btransactions?\s+above\b',
      r'\bmandate\b.*\breceived\b.*\bfor\s+processing\b',
      r'\b(?:has\s+requested|requested|requesting|collect\s+request|payment\s+request)\b',
      r'\brequests?\s+(?:₹|rs\.?|inr)',
      r'\bwill\s+be\s+(?:auto[\s-]*)?(?:debited|deducted|credited|charged)\b',
      r'\b(?:is|are|was)\s+due\b',
      r'\bdue\s+(?:on|by|today|tomorrow|date)\b',
      r'\b(?:upcoming|scheduled)\s+(?:payment|debit|autopay|mandate)\b',
      r'\b(?:autopay|mandate|e-?mandate)\s+(?:set\s*up|created|registered|activated)\b',
    ].join('|'),
    caseSensitive: false,
  );

  static bool hasCompletedVerb(String text) => _completed.hasMatch(text);

  /// True when the message is about money that did not actually move.
  static bool isNotMoved(String text) => _notMoved.hasMatch(text);

  static bool isPromotional(String text) {
    if (_advert.hasMatch(text)) return true;
    return _soft.hasMatch(text) && !hasCompletedVerb(text);
  }
}
