import '../core/categories.dart';
import '../models/transaction_model.dart';
import 'awaaz/indic_text.dart';

class ParsedVoiceItem {
  final double amount;
  final String merchant;
  final String category;
  final String paymentMode; // 'CASH', 'UPI', 'CARD'
  final TransactionType type;
  final String rawClause;

  ParsedVoiceItem({
    required this.amount,
    required this.merchant,
    required this.category,
    required this.paymentMode,
    required this.type,
    required this.rawClause,
  });

  Transaction toTransaction({DateTime? date}) {
    return Transaction(
      amount: amount,
      merchantName: merchant,
      category: category,
      type: type,
      date: date ?? DateTime.now(),
      fromAccount: paymentMode,
      description: 'Voice: $rawClause',
      currency: 'INR',
    );
  }

  @override
  String toString() {
    return 'ParsedVoiceItem(amount: $amount, merchant: $merchant, category: $category, mode: $paymentMode, type: $type)';
  }
}

class CompoundVoiceParser {
  /// Parses single or compound multi-expense / income voice speech into discrete transactions.
  /// Handles Hinglish inputs such as:
  /// - "Add 20 chai, add 100 bike petrol, I received 2000 from my friend"
  /// - "100 to my friend, 20 chai, 20 idli, 50 mendu vada, 100 eggs"
  /// - "Chai 20 aur 100 petrol aur 500 swiggy card"
  /// - "Dinner 450 card, 30 auto cash, received 1500 from rahul"
  static List<ParsedVoiceItem> parse(String speech, {String? customWakeWord}) {
    if (speech.trim().isEmpty) return [];
    // "पाँच सौ", "૫૦૦", "paanch sau" -> "500"; Hindi/Gujarati "and" -> comma.
    speech = IndicText.normalize(speech).text.replaceAll(
      RegExp(r'(?<=^|\s)(?:और|तथा|फिर|અને|પછી|ane)(?=\s|$)', caseSensitive: false),
      ',',
    );

    final clauses = _splitIntoClauses(speech, customWakeWord: customWakeWord);
    final items = <ParsedVoiceItem>[];

    for (final rawClause in clauses) {
      final item = _parseSingleClause(rawClause);
      if (item != null && item.amount > 0) {
        items.add(item);
      }
    }

    return items;
  }

  /// Splits speech by punctuation, conjunctions, or repeated action verbs.
  static List<String> _splitIntoClauses(String text, {String? customWakeWord}) {
    final customPattern =
        (customWakeWord != null && customWakeWord.trim().isNotEmpty)
        ? '${RegExp.escape(customWakeWord.trim().toLowerCase())}|'
        : '';
    String normalized = text
        .replaceAll(
          RegExp(
            '^(?:hey|ok|hello|hi|arre|sun|listen)?\\s*(?:$customPattern'
            r'general|gentle|jinder|boss|dhanpath|assistant)[,\s]*',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll('₹', ' ₹ ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    // 1. Split by punctuation (, ; \n) but preserve number thousands separators like 2,000
    final commaRegex = RegExp(r'(?<!\d)[,;\n]+|[,;\n]+(?!\d)');
    List<String> rawParts = normalized.split(commaRegex);
    List<String> clauses = [];

    // 2. Further split by conjunctions and action verbs
    final splitRegex = RegExp(
      r'\b(?:and|aur|then|fir|phir|plus|also)\b|(?<=\S)\s+(?=(?:add\s+\d|paid\s+\d|spent\s+\d|received\s+\d|got\s+\d|i\s+received|received\s+₹|add\s+₹))',
      caseSensitive: false,
    );

    for (final part in rawParts) {
      final subParts = part.split(splitRegex);
      for (final s in subParts) {
        final trimmed = s.trim();
        if (trimmed.isNotEmpty) {
          final multiSplits = _splitMultiAmountClause(trimmed);
          clauses.addAll(multiSplits);
        }
      }
    }

    return _joinNamelessPieces(clauses);
  }

  /// Speech engines add punctuation: "Sujal, give me ₹500." splits into
  /// "Sujal" and "give me ₹500", and the name was lost. A piece without an
  /// amount belongs to the next piece (or, at the end, to the previous one).
  static List<String> _joinNamelessPieces(List<String> pieces) {
    final hasAmount = RegExp(r'\d');
    final out = <String>[];
    var carry = '';
    for (final piece in pieces) {
      if (!hasAmount.hasMatch(piece)) {
        carry = carry.isEmpty ? piece : '$carry $piece';
        continue;
      }
      out.add(carry.isEmpty ? piece : '$carry $piece');
      carry = '';
    }
    if (carry.isNotEmpty && out.isNotEmpty) out[out.length - 1] = '${out.last} $carry';
    return out;
  }

  /// Splits seamless un-punctuated multi-expense phrases like "100 to my friend 20 chai 20 idli 50 mendu vada 100 eggs"
  static List<String> _splitMultiAmountClause(String clause) {
    final amountPattern = RegExp(
      r'(?:₹|rs\.?|inr)?\s*(\d+(?:,\d+)*(?:\.\d{1,2})?)',
      caseSensitive: false,
    );
    final matches = amountPattern.allMatches(clause).toList();
    if (matches.length <= 1) return [clause];

    final firstMatch = matches.first;
    final prefix = clause.substring(0, firstMatch.start).trim();

    // If prefix is empty or action verb, split at each subsequent amount position
    if (prefix.isEmpty ||
        RegExp(
          r'^(?:add|paid|spent|got|received|i\s+received|and|aur)$',
          caseSensitive: false,
        ).hasMatch(prefix)) {
      final result = <String>[];
      for (int i = 0; i < matches.length; i++) {
        final start = matches[i].start;
        final end = (i + 1 < matches.length)
            ? matches[i + 1].start
            : clause.length;
        final sub = clause.substring(start, end).trim();
        if (sub.isNotEmpty) result.add(sub);
      }
      return result;
    }

    return [clause];
  }

  /// Hindi, Gujarati and romanised words mapped onto the English keywords
  /// the rules below already understand, so there is one rule set to keep.
  static const Map<String, String> _hintWords = {
    // food
    'चाय': 'chai', 'चाए': 'chai', 'ચા': 'chai', 'ચાના': 'chai', 'ચાનો': 'chai',
    'ચાની': 'chai', 'नाश्ता': 'nashta', 'नाश्ते': 'nashta', 'નાસ્તો': 'nashta',
    'નાસ્તા': 'nashta', 'खाना': 'khana', 'खाने': 'khana', 'भोजन': 'khana',
    'જમવાનું': 'khana', 'જમવા': 'khana', 'જમણ': 'khana', 'ખાવાનું': 'khana',
    'ખાવા': 'khana', 'khane': 'khana', 'jamvanu': 'khana', 'jamva': 'khana',
    'समोसा': 'samosa', 'समोसे': 'samosa', 'ભજીયા': 'snack', 'भजिया': 'snack',
    'कॉफी': 'coffee', 'કોફી': 'coffee',
    // transport
    'पेट्रोल': 'petrol', 'પેટ્રોલ': 'petrol', 'डीजल': 'diesel', 'ડીઝલ': 'diesel',
    'ऑटो': 'auto', 'ओटो': 'auto', 'ઓટો': 'auto', 'રિક્ષા': 'auto',
    'रिक्शा': 'auto', 'riksha': 'auto', 'टैक्सी': 'taxi', 'मेट्रो': 'metro',
    'મેટ્રો': 'metro', 'ट्रेन': 'train', 'ટ્રેન': 'train',
    // groceries
    'सब्ज़ी': 'sabzi', 'सब्जी': 'sabzi', 'શાક': 'sabzi', 'શાકભાજી': 'sabzi',
    'sabji': 'sabzi', 'shaak': 'sabzi', 'दूध': 'milk', 'દૂધ': 'milk',
    'dudh': 'milk', 'किराना': 'kirana', 'કરિયાણું': 'kirana', 'kariyana': 'kirana',
    'राशन': 'ration', 'अंडे': 'egg', 'अंडा': 'egg', 'ઈંડા': 'egg',
    'फल': 'fruit', 'ફળ': 'fruit',
    // health
    'दवा': 'medicine', 'दवाई': 'medicine', 'દવા': 'medicine', 'davai': 'medicine',
    'dawa': 'medicine', 'dava': 'medicine', 'डॉक्टर': 'doctor', 'डाक्टर': 'doctor',
    'ડૉક્ટર': 'doctor', 'ડોક્ટર': 'doctor', 'अस्पताल': 'hospital',
    'હોસ્પિટલ': 'hospital', 'દવાખાનું': 'hospital',
    // shopping
    'कपड़े': 'kapde', 'कपड़ा': 'kapde', 'કપડાં': 'kapde', 'કપડા': 'kapde',
    // rent and bills
    'किराया': 'rent', 'kiraya': 'rent', 'ભાડું': 'rent', 'bhadu': 'rent',
    'बिजली': 'electricity', 'વીજળી': 'electricity', 'bijli': 'electricity',
    'बिल': 'bill', 'બિલ': 'bill', 'रिचार्ज': 'recharge', 'રિચાર્જ': 'recharge',
    // payment mode
    'नकद': 'cash', 'कैश': 'cash', 'રોકડા': 'cash', 'રોકડ': 'cash',
    'यूपीआई': 'upi', 'યુપીઆઈ': 'upi', 'कार्ड': 'card', 'કાર્ડ': 'card',
    // income
    'मिले': 'received', 'मिला': 'received', 'मिली': 'received',
    'મળ્યા': 'received', 'મળ્યો': 'received', 'મળી': 'received',
    'mile': 'received', 'malya': 'received', 'पगार': 'salary', 'પગાર': 'salary',
    'वेतन': 'salary', 'तनख्वाह': 'salary', 'pagar': 'salary',
  };

  static final RegExp _tokenSplit = RegExp(r'[\s,.;!?।"]+');

  static String _hints(String lower) {
    final found = <String>{};
    for (final token in lower.split(_tokenSplit)) {
      final hint = _hintWords[token];
      if (hint != null) found.add(hint);
    }
    return found.join(' ');
  }

  /// Canonical expense category for [text] ("is hafte khane pe" -> Food &
  /// Dining), or null when no rule is confident.
  static String? detectCategory(String text) {
    var lower = IndicText.normalize(text).text.toLowerCase();
    lower = '$lower ${_hints(lower)}';
    final category = _extractExpenseCategoryAndMerchant(text, lower).category;
    return category.isEmpty ? null : Categories.normalize(category);
  }

  static ParsedVoiceItem? _parseSingleClause(String clause) {
    var lower = clause.toLowerCase();
    lower = '$lower ${_hints(lower)}';

    // 1. Detect Amount (handles formats like ₹20, 20, rs 20, 2,000, 55000, 2000.50)
    final amountMatch = RegExp(
      r'(?:rs\.?|inr|₹)?\s*(\d+(?:,\d+)*(?:\.\d{1,2})?)',
      caseSensitive: false,
    ).firstMatch(lower);

    if (amountMatch == null) return null;

    final rawAmountStr = amountMatch.group(1)?.replaceAll(',', '') ?? '0';
    final amount = double.tryParse(rawAmountStr) ?? 0.0;
    if (amount <= 0) return null;

    // 2. Detect Transaction Type (Income vs Expense)
    final isIncome = _detectIsIncome(lower);
    final type = isIncome ? TransactionType.income : TransactionType.expense;

    // 3. Detect Payment Mode
    String paymentMode = 'CASH'; // Default to cash for voice as per spec
    if (RegExp(r'\b(card|credit card|debit card|debit)\b').hasMatch(lower) &&
        !lower.contains('credited')) {
      paymentMode = 'CARD';
    } else if (RegExp(
      r'\b(upi|gpay|google pay|phonepe|paytm|bhim|netbanking)\b',
    ).hasMatch(lower)) {
      paymentMode = 'UPI';
    } else if (RegExp(r'\b(cash|rokda|roka)\b').hasMatch(lower)) {
      paymentMode = 'CASH';
    }

    // 4. Extract Category and Merchant
    String category = '';
    String merchant = '';

    if (isIncome) {
      merchant = _extractIncomeMerchant(clause);
    } else {
      final detected = _extractExpenseCategoryAndMerchant(clause, lower);
      category = detected.category;
      merchant = detected.merchant;
      // Spoken in Hindi or Gujarati: keep the speaker's own word ("ચા", not
      // "Chai / Tea") so the read-back sounds like what they said.
      if (category.isNotEmpty && _indicScript.hasMatch(clause)) {
        final own = _cleanName(clause);
        if (own.isNotEmpty) merchant = own;
      }
    }

    return ParsedVoiceItem(
      amount: amount,
      merchant: merchant,
      category: category,
      paymentMode: paymentMode,
      type: type,
      rawClause: clause.trim(),
    );
  }

  // ── Who gave money to whom ──
  // "ને/ने" means opposite things: Gujarati "દોસ્ત ને આપ્યા" = gave TO the
  // friend (out), Hindi "दोस्त ने दिए" = the friend gave (in). The verb tells
  // the language apart, also when Gujarati is transcribed in Devanagari.

  /// "to me": money came in.
  static const _toMe = {
    'મને', 'અમને', 'मने', 'मुझे', 'मुझको', 'हमें', 'mane', 'amne', 'mujhe',
    'muje', 'mujhko', 'hume', 'humein',
  };

  /// "I gave": money went out.
  static const _iGave = {'મેં', 'मैंने', 'मैने', 'हमने', 'maine', 'mene', 'humne'};

  static const _gujaratiGive = {
    'આપ્યા', 'આપ્યો', 'આપી', 'આપ્યું', 'આપ્યાં', 'દીધા', 'મોકલ્યા',
    'आप्या', 'आप्यो', 'आपी', 'आप्यां', 'आपया', 'दीधा', 'मोकल्या',
    'aapya', 'apya', 'aapyo', 'aapi', 'didha', 'mokalya',
  };

  static const _hindiGive = {
    'दिए', 'दिये', 'दिया', 'दी', 'भेजे', 'भेजा', 'diye', 'diya', 'dia', 'bheje', 'bheja',
  };

  /// Indian English as phones transcribe it: "Sujal give me Rs 20",
  /// "Jatin gave me 100", "sent 100 to me" (in) and "I gave Sujal 500" (out).
  static final RegExp _englishToMe = RegExp(
    r' (?:give|gives|gave|given|giving|pay|pays|paid|send|sends|sent|transfer|transferred|return|returned)(?: back)? (?:me|us) | to (?:me|us) ',
  );
  static final RegExp _englishIGave = RegExp(
    r' (?:i|we) (?:have |had )?(?:give|gave|given|pay|paid|send|sent|transfer|transferred|spent|spend|lent) ',
  );

  /// +1 money in, -1 money out, 0 when the words do not say.
  static int _direction(String lower) {
    final tokens = lower.split(_tokenSplit).where((t) => t.isNotEmpty).toList();
    bool any(Set<String> words) => tokens.any(words.contains);
    if (any(_toMe)) return 1;
    if (any(_iGave)) return -1;
    final spaced = ' ${tokens.join(' ')} ';
    if (_englishToMe.hasMatch(spaced)) return 1;
    if (_englishIGave.hasMatch(spaced)) return -1;
    // Hindi ergative "X ने दिए" with nobody marked as receiver ("को").
    final hindiAgent = (tokens.contains('ने') || tokens.contains('ne')) &&
        any(_hindiGive) &&
        !any(_gujaratiGive) &&
        !tokens.contains('को') &&
        !tokens.contains('ko');
    if (hindiAgent) return 1;
    // Gujarati "X ને/ने આપ્યા": given to X.
    if (any(_gujaratiGive)) return -1;
    return 0;
  }

  static bool _detectIsIncome(String lower) {
    final direction = _direction(lower);
    if (direction != 0) return direction > 0;
    final incomeKeywords = [
      'received',
      'receive',
      'got from',
      'mil gaya',
      'mila',
      'credited',
      'credit to me',
      'income',
      'salary',
      'refund',
      'cashback',
      'lent back',
      'repaid me',
      'sent me',
      'gave me',
      'paid me',
      'given by',
    ];

    for (final kw in incomeKeywords) {
      if (lower.contains(kw)) return true;
    }
    return false;
  }

  static String _extractIncomeMerchant(String clause) {
    final lower = clause.toLowerCase();

    // Check for "from <name/source>"
    final fromMatch = RegExp(
      r'\bfrom\s+([a-zA-Z\s]+)',
      caseSensitive: false,
    ).firstMatch(lower);
    if (fromMatch != null) {
      String person = fromMatch.group(1)?.trim() ?? '';
      person = person
          .replaceAll(
            RegExp(r'\b(my|cash|upi|account)\b', caseSensitive: false),
            '',
          )
          .trim();
      if (person.isNotEmpty) {
        return _capitalize(person);
      }
    }

    // "रमेश से", "rahul se", "રમેશ પાસેથી", "રમેશથી"
    final seMatch = RegExp(
      r'(?:^|\s)([\p{L}\p{M}]{2,})\s+(?:से|se|પાસેથી)(?=\s|$)',
      unicode: true,
      caseSensitive: false,
    ).firstMatch(clause);
    if (seMatch != null) return _capitalize(seMatch.group(1)!);
    final thiMatch = RegExp(
      r'(?:^|\s)([\p{L}\p{M}]{2,})થી(?=\s|$)',
      unicode: true,
    ).firstMatch(clause);
    if (thiMatch != null) return thiMatch.group(1)!;

    if (lower.contains('salary') || lower.contains('पगार') || lower.contains('પગાર')) {
      return 'Monthly Salary';
    }

    // "દોસ્તે મને આપ્યા", "मने मारा client आप्या": the giver, in the words
    // that were spoken ("દોસ્તે" is "દોસ્ત" + the agent ending -e).
    if (_indicScript.hasMatch(clause) ||
        _toMe.any(lower.split(_tokenSplit).contains) ||
        _englishToMe.hasMatch(' ${lower.split(_tokenSplit).join(' ')} ')) {
      final name = _cleanName(clause)
          .split(' ')
          .map((w) => w.length > 2 && w.endsWith('ે') && !w.endsWith('ને')
              ? w.substring(0, w.length - 1)
              : w)
          .join(' ');
      if (name.isNotEmpty) return _capitalize(name);
    }
    if (lower.contains('refund')) return 'Refund / Return';
    if (lower.contains('cashback')) return 'Reward Cashback';
    if (lower.contains('friend')) return 'Friend Transfer';
    if (lower.contains('client')) return 'Client Payment';

    return 'Direct Income';
  }

  static ({String category, String merchant})
  _extractExpenseCategoryAndMerchant(String rawClause, String lower) {
    // Category mapping with priority keywords
    if (lower.contains('petrol') ||
        lower.contains('fuel') ||
        lower.contains('diesel') ||
        lower.contains('cng')) {
      return (
        category: 'Fuel',
        merchant: lower.contains('bike')
            ? 'Bike Petrol'
            : (lower.contains('car') ? 'Car Fuel' : 'Petrol Station'),
      );
    }

    if (lower.contains('auto') ||
        lower.contains('rickshaw') ||
        lower.contains('cab') ||
        lower.contains('taxi') ||
        lower.contains('uber') ||
        lower.contains('ola') ||
        lower.contains('rapido') ||
        lower.contains('metro') ||
        lower.contains('bus') ||
        lower.contains('train')) {
      return (
        category: 'Auto / Transport',
        merchant: lower.contains('auto') || lower.contains('rickshaw')
            ? 'Auto / Cab Ride'
            : (lower.contains('uber')
                  ? 'Uber'
                  : (lower.contains('ola') ? 'Ola' : 'City Transit')),
      );
    }

    if (lower.contains('chai') ||
        lower.contains('khana') ||
        RegExp(r'\bfood\b').hasMatch(lower) ||
        lower.contains('tea') ||
        lower.contains('coffee') ||
        lower.contains('samosa') ||
        lower.contains('snack') ||
        lower.contains('nashta') ||
        lower.contains('breakfast') ||
        lower.contains('lunch') ||
        lower.contains('dinner') ||
        lower.contains('restaurant') ||
        lower.contains('cafe') ||
        lower.contains('biryani') ||
        lower.contains('pizza') ||
        lower.contains('burger') ||
        lower.contains('vada pav') ||
        lower.contains('vada paw') ||
        lower.contains('pav bhaji') ||
        lower.contains('dosa') ||
        lower.contains('idli') ||
        lower.contains('mendu vada') ||
        lower.contains('medu vada') ||
        lower.contains('medu vadai') ||
        lower.contains('kachori') ||
        lower.contains('sandwich') ||
        lower.contains('chaat') ||
        lower.contains('panipuri') ||
        lower.contains('pani puri') ||
        lower.contains('bhel') ||
        lower.contains('maggi') ||
        lower.contains('momos')) {
      String merchant = 'Food & Snacks';
      if (lower.contains('chai') || lower.contains('tea')) {
        merchant = (lower.contains('friend') || lower.contains('dost'))
            ? 'Chai with Friend'
            : 'Chai / Tea';
      } else if (lower.contains('vada pav') || lower.contains('vada paw')) {
        merchant = 'Vada Pav';
      } else if (lower.contains('mendu vada') ||
          lower.contains('medu vada') ||
          lower.contains('medu vadai')) {
        merchant = 'Medu Vada';
      } else if (lower.contains('pav bhaji')) {
        merchant = 'Pav Bhaji';
      } else if (lower.contains('dosa')) {
        merchant = 'Dosa';
      } else if (lower.contains('idli')) {
        merchant = 'Idli';
      } else if (lower.contains('coffee')) {
        merchant = 'Coffee';
      } else if (lower.contains('lunch')) {
        merchant = 'Lunch';
      } else if (lower.contains('dinner')) {
        merchant = 'Dinner';
      } else if (lower.contains('samosa')) {
        merchant = 'Tea & Samosa';
      } else if (lower.contains('biryani')) {
        merchant = 'Biryani';
      } else if (lower.contains('pizza')) {
        merchant = 'Pizza';
      } else if (lower.contains('burger')) {
        merchant = 'Burger';
      }
      return (category: 'Food & Dining', merchant: merchant);
    }

    if (lower.contains('cloth') ||
        lower.contains('kapde') ||
        lower.contains('kapda') ||
        lower.contains('shirt') ||
        lower.contains('tshirt') ||
        lower.contains('t-shirt') ||
        lower.contains('jeans') ||
        lower.contains('pant') ||
        lower.contains('trousers') ||
        lower.contains('dress') ||
        lower.contains('kurta') ||
        lower.contains('saree') ||
        lower.contains('shoes') ||
        lower.contains('sneakers') ||
        lower.contains('jacket')) {
      return (category: 'Shopping', merchant: 'Clothes / Apparel');
    }

    if (lower.contains('swiggy') ||
        lower.contains('zomato') ||
        lower.contains('instamart') ||
        lower.contains('blinkit') ||
        lower.contains('zepto') ||
        lower.contains('bigbasket')) {
      return (
        category: 'Food Delivery',
        merchant: lower.contains('swiggy')
            ? 'Swiggy'
            : (lower.contains('zomato')
                  ? 'Zomato'
                  : (lower.contains('blinkit') ? 'Blinkit' : 'Quick Commerce')),
      );
    }

    if (lower.contains('sabzi') ||
        lower.contains('vegetable') ||
        lower.contains('fruit') ||
        lower.contains('milk') ||
        lower.contains('doodh') ||
        lower.contains('egg') ||
        lower.contains('anda') ||
        lower.contains('paneer') ||
        lower.contains('grocer') ||
        lower.contains('kirana') ||
        lower.contains('ration')) {
      return (
        category: 'Groceries',
        merchant: lower.contains('milk') || lower.contains('doodh')
            ? 'Dairy / Milk'
            : (lower.contains('egg') || lower.contains('anda')
                  ? 'Eggs'
                  : (lower.contains('sabzi')
                        ? 'Local Sabzi Mandi'
                        : 'Grocery Store')),
      );
    }

    if (lower.contains('to friend') ||
        lower.contains('to my friend') ||
        lower.contains('dost ko') ||
        lower.contains('given to friend') ||
        lower.contains('lent to friend')) {
      return (category: 'Personal & Family', merchant: 'Paid to Friend');
    }

    if (lower.contains('doctor') ||
        lower.contains('medicine') ||
        lower.contains('medical') ||
        lower.contains('pharmacy') ||
        lower.contains('chemist') ||
        lower.contains('hospital') ||
        lower.contains('clinic') ||
        lower.contains('apollo')) {
      return (
        category: 'Healthcare',
        merchant: lower.contains('doctor')
            ? 'Doctor Consultation'
            : 'Pharmacy / Medicine',
      );
    }

    if (lower.contains('movie') ||
        lower.contains('cinema') ||
        lower.contains('netflix') ||
        lower.contains('hotstar') ||
        lower.contains('pvr') ||
        lower.contains('inox')) {
      return (
        category: 'Entertainment',
        merchant: lower.contains('movie') || lower.contains('cinema')
            ? 'Movie Tickets'
            : 'Streaming Subscription',
      );
    }

    if (RegExp(r'\brent\b').hasMatch(lower)) {
      return (category: 'Rent & Housing', merchant: 'Rent');
    }

    if (RegExp(r'\b(?:electricity|bill|recharge)\b').hasMatch(lower)) {
      return (
        category: 'Bills & Utilities',
        merchant: lower.contains('electricity')
            ? 'Electricity Bill'
            : (lower.contains('recharge') ? 'Mobile Recharge' : 'Bill Payment'),
      );
    }

    return (category: '', merchant: _cleanName(rawClause));
  }

  /// The words that name the payee or item, in whatever script was spoken
  /// ("500 रमेश को दिए" -> "रमेश", "રમેશને ૫૦૦ આપ્યા" -> "રમેશ").
  static String _cleanName(String rawClause) {
    String cleaned = rawClause
        .replaceAll(
          RegExp(
            r'\b(add|paid|spent|gave|diya|rs|rupees|inr|cash|upi|card|gpay|phonepe|\d+(?:\.\d+)?)\b',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll('₹', '');
    cleaned = cleaned
        .split(_tokenSplit)
        .where((t) => t.isNotEmpty && !_fillerWords.contains(t.toLowerCase()))
        .map(_stripCaseSuffix)
        .join(' ')
        .replaceAll(RegExp(r'[^\p{L}\p{M}\s]', unicode: true), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    // Strip leading prepositions like "on", "for", "to", "at", "in"
    cleaned = cleaned
        .replaceFirst(
          RegExp(r'^(?:on|for|to|at|in|ke\s+liye)\s+', caseSensitive: false),
          '',
        )
        .trim();

    final finalMerchant = cleaned.isNotEmpty ? _capitalize(cleaned) : '';
    return finalMerchant;
  }

  static final RegExp _indicScript = RegExp('[\u0900-\u097F\u0A80-\u0AFF]');

  /// Verbs, postpositions and rupee words that are never part of a name.
  static const Set<String> _fillerWords = {
    'ko', 'ne', 'diye', 'diya', 'de', 'do', 'dedo', 'kharch', 'kiye', 'kiya',
    'rupaye', 'rupay', 'rupiya', 'rupee', 'aapya', 'apya', 'aapi', 'pe', 'par',
    'ka', 'ki', 'ke', 'liye', 'mein', 'ma', 'maate', 'mate',
    // pronouns: "maine mere", "मैंने अपने", "મેં મારા" are never the payee
    'maine', 'mene', 'mere', 'mera', 'meri', 'apne', 'apna', 'apni', 'humne',
    'मैंने', 'मैं', 'मेरे', 'मेरा', 'मेरी', 'अपने', 'अपना', 'अपनी', 'हमने', 'हम',
    'મેં', 'મારા', 'મારી', 'મારો', 'મને', 'અમે', 'અમારા', 'પોતાના', 'ને', 'એ',
    'अमने', 'मने', 'मुझे', 'मुझको', 'हमें', 'mane', 'amne', 'mujhe', 'muje', 'me',
    'मारा', 'मारी', 'मारो', 'mara', 'mari', 'maro', 'कोई', 'કોઈ', 'koi', 'e',
    'आप्या', 'आप्यो', 'आपी', 'आप्यां', 'आपया', 'दीधा', 'मोकल्या', 'aapyo', 'didha',
    'mokalya', 'આપ્યાં', 'દીધા', 'દિધા',
    'रूपिया', 'रुपिया', 'रूपिये', 'gave', 'paid', 'sent', 'got', 'give', 'gives',
    'given', 'giving', 'pay', 'pays', 'send', 'sends', 'transfer', 'transferred',
    'return', 'returned', 'back', 'us', 'we', 'i', 'to', 'from', 'have', 'has',
    'lent', 'you', 'tum', 'tumhe', 'aap', 'aapko', 'तुम', 'तुम्हें', 'आप', 'आपको', 'તમે', 'તને', 'તમને',
    'को', 'ने', 'दिए', 'दिये', 'दिया', 'दी', 'दे', 'दो', 'खर्च', 'खर्चे', 'किए',
    'किये', 'किया', 'रुपये', 'रुपए', 'रुपया', 'पर', 'पे', 'के', 'का', 'की',
    'लिए', 'में', 'भेजे', 'भेजा', 'चुकाए',
    'આપ્યા', 'આપ્યું', 'આપી', 'આપ્યો', 'ખર્ચ્યા', 'ખર્ચ', 'રૂપિયા', 'રૂપિયો',
    'માટે', 'માં', 'મોકલ્યા', 'ચૂકવ્યા', 'ના', 'નું', 'ની', 'નો',
  };

  /// Gujarati attaches case endings: "રમેશને" (to Ramesh) -> "રમેશ".
  static String _stripCaseSuffix(String token) {
    for (final suffix in const ['ને', 'નો', 'ની', 'નું']) {
      if (token.length > suffix.length + 1 && token.endsWith(suffix)) {
        return token.substring(0, token.length - suffix.length);
      }
    }
    return token;
  }

  static String _capitalize(String s) {
    if (s.isEmpty) return s;
    return s
        .split(' ')
        .map((word) {
          if (word.isEmpty) return word;
          return word[0].toUpperCase() + word.substring(1).toLowerCase();
        })
        .join(' ');
  }
}
