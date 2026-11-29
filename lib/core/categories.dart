import '../models/transaction_model.dart';

/// The single category vocabulary for the app.
///
/// Every picker offers [expense]; every write passes through [normalize] so
/// legacy and parser-specific names (Food, Fuel, Grocery, ...) collapse onto
/// these, and budgets always match the transactions they track.
class Categories {
  static const uncategorized = 'Uncategorized';
  static const income = 'Income';
  static const others = 'Others';

  static const List<String> expense = [
    'Food & Dining',
    'Groceries',
    'Transportation',
    'Shopping',
    'Bills & Utilities',
    'Entertainment',
    'Healthcare',
    'Education',
    'Travel',
    'Rent & Housing',
    'Personal Care',
    'Investment',
    'Transfers',
    others,
  ];

  /// Names written by older versions or by individual parsers.
  static const Map<String, String> _synonyms = {
    'food': 'Food & Dining',
    'food delivery': 'Food & Dining',
    'restaurant': 'Food & Dining',
    'grocery': 'Groceries',
    'fuel': 'Transportation',
    'fuel & transport': 'Transportation',
    'auto / transport': 'Transportation',
    'transport': 'Transportation',
    'ride': 'Transportation',
    'bills': 'Bills & Utilities',
    'utilities': 'Bills & Utilities',
    'medical': 'Healthcare',
    'health': 'Healthcare',
    'health & medical': 'Healthcare',
    'trip': 'Travel',
    'rent': 'Rent & Housing',
    'transfer': 'Transfers',
    'personal & family': 'Transfers', // voice: money given to a friend or family
    'other': others,
    // Placeholders: the parser knew the direction, not the category.
    'expense': uncategorized,
    'unknown': uncategorized,
    '': uncategorized,
  };

  /// Canonical name for [raw]. Unknown names (user-created categories) are
  /// returned unchanged.
  static String normalize(String raw) =>
      _synonyms[raw.trim().toLowerCase()] ?? raw.trim();

  static bool isPlaceholder(String category) =>
      normalize(category) == uncategorized;

  /// Keyword rules over the merchant name. Order matters: first match wins
  /// (wallet top-ups before Shopping, Instamart before Swiggy's Food rule).
  /// Only well-known brands and unambiguous words; anything else stays
  /// uncategorised rather than guessed.
  static final List<(RegExp, String)> _rules = [
    (_r(r'amazon pay balance|amazon pay|wallet reload|wallet top.?up|add money to wallet|paytm wallet'), 'Transfers'),
    (_r(r'blinkit|zepto|instamart|bigbasket|big basket|dmart|d mart|avenue supermarts|jiomart|reliance fresh|reliance smart|more retail|spencer|nature.?s basket|kirana|supermarket|grocer|dairy|milk'), 'Groceries'),
    (_r(r'swiggy|zomato|eatsure|domino|pizza|mcdonald|kfc|burger king|starbucks|cafe|coffee|chai|tea|tea stall|restaurant|dhaba|bakery|bakers|canteen|haldiram|faasos|box8|biryani|amul|ice cream'), 'Food & Dining'),
    (_r(r'irctc|makemytrip|goibibo|cleartrip|ixigo|redbus|indigo|interglobe|air india|akasa|spicejet|vistara|oyo|airbnb|booking\.com|agoda'), 'Travel'),
    (_r(r'uber|ola cabs|olacabs|rapido|namma yatri|auto|rickshaw|taxi|cab|metro|fastag|petrol|diesel|fuel|hpcl|bpcl|iocl|indian oil|hindustan petroleum|bharat petroleum|shell|parking|road transp|srtc|bus stand'), 'Transportation'),
    (_r(r'netflix|prime video|hotstar|disney|spotify|youtube premium|bookmyshow|pvr|inox|cinepolis|sonyliv|zee5|jiocinema|steam|playstation'), 'Entertainment'),
    (_r(r'jio|airtel|vodafone|vi postpaid|bsnl|act fibernet|tata play|dish tv|d2h|electricity|bescom|msedcl|mseb|torrent power|adani electricity|tneb|uppcl|bses|tata power|mahanagar gas|indraprastha gas|water bill|broadband|recharge|postpaid|prepaid|indane|bharat gas|hp gas|lpg'), 'Bills & Utilities'),
    (_r(r'apollo|pharmeasy|1mg|netmeds|medplus|pharmacy|chemist|medical store|hospital|clinic|diagnostic|pathlab|practo'), 'Healthcare'),
    (_r(r'amazon|flipkart|myntra|ajio|meesho|nykaa|tata cliq|decathlon|croma|reliance digital|ikea|zara|lifestyle|westside|pantaloons|shoppers stop'), 'Shopping'),
    (_r(r'udemy|coursera|byju|unacademy|school|college|university|tuition'), 'Education'),
    (_r(r'zerodha|groww|upstox|angel one|angelone|kite|mutual fund|indmoney|smallcase|kuvera|paytm money'), 'Investment'),
    (_r(r'nobroker|house rent|room rent'), 'Rent & Housing'),
    (_r(r'salon|beauty parlou?r|urban company|barber'), 'Personal Care'),
  ];

  static RegExp _r(String alternatives) =>
      RegExp('(?:^|[^a-z0-9])(?:$alternatives)(?:[^a-z0-9]|\$)', caseSensitive: false);

  /// Category for [merchant], or null if no rule is confident.
  static String? fromMerchant(String merchant) {
    final m = merchant.trim();
    if (m.isEmpty) return null;
    for (final (pattern, category) in _rules) {
      if (pattern.hasMatch(m)) return category;
    }
    return null;
  }

  /// Ingestion-time category: keeps any real category, otherwise derives one
  /// from the merchant, otherwise income/uncategorised. Never invents one.
  static String resolve({
    required String current,
    required String merchant,
    required TransactionType type,
  }) {
    final normalized = normalize(current);
    if (normalized != uncategorized) return normalized;
    if (type == TransactionType.income) return income;
    return fromMerchant(merchant) ?? uncategorized;
  }
}
