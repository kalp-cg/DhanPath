/// Turns spoken amounts into digits for Hindi, Gujarati and English speech.
///
/// Speech engines return "500", "५००", "૫૦૦", "पाँच सौ", "પાંચસો" or
/// "paanch sau" for the same amount. Everything downstream parses ASCII digits,
/// so this runs first.
class IndicText {
  static const _devanagariZero = 0x0966;
  static const _gujaratiZero = 0x0AE6;

  /// "५००" / "૫૦૦" -> "500".
  static String asciiDigits(String text) {
    final out = StringBuffer();
    for (final rune in text.runes) {
      if (rune >= _devanagariZero && rune <= _devanagariZero + 9) {
        out.writeCharCode(0x30 + rune - _devanagariZero);
      } else if (rune >= _gujaratiZero && rune <= _gujaratiZero + 9) {
        out.writeCharCode(0x30 + rune - _gujaratiZero);
      } else {
        out.writeCharCode(rune);
      }
    }
    return out.toString();
  }

  /// Number words in native script. Unambiguous, so they count on their own.
  static const Map<String, double> _scriptUnits = {
    // Hindi
    'एक': 1, 'दो': 2, 'तीन': 3, 'चार': 4, 'पाँच': 5, 'पांच': 5, 'छह': 6,
    'छः': 6, 'छे': 6, 'सात': 7, 'आठ': 8, 'नौ': 9, 'दस': 10, 'ग्यारह': 11,
    'बारह': 12, 'तेरह': 13, 'चौदह': 14, 'पंद्रह': 15, 'पन्द्रह': 15,
    'सोलह': 16, 'सत्रह': 17, 'अठारह': 18, 'उन्नीस': 19, 'बीस': 20,
    'पच्चीस': 25, 'तीस': 30, 'चालीस': 40, 'पचास': 50, 'साठ': 60,
    'सत्तर': 70, 'अस्सी': 80, 'नब्बे': 90, 'डेढ़': 1.5, 'डेढ': 1.5,
    'ढाई': 2.5,
    // Gujarati
    'એક': 1, 'બે': 2, 'ત્રણ': 3, 'ચાર': 4, 'પાંચ': 5, 'છ': 6, 'સાત': 7,
    'આઠ': 8, 'નવ': 9, 'દસ': 10, 'અગિયાર': 11, 'બાર': 12, 'પંદર': 15,
    'વીસ': 20, 'પચ્ચીસ': 25, 'ત્રીસ': 30, 'ચાલીસ': 40, 'પચાસ': 50,
    'સાઠ': 60, 'સિત્તેર': 70, 'એંસી': 80, 'નેવું': 90, 'દોઢ': 1.5,
    'અઢી': 2.5,
  };

  /// Romanised words that are also ordinary words ("do", "one", "char").
  /// They count only when a multiplier or a rupee word follows.
  static const Map<String, double> _latinUnits = {
    'ek': 1, 'do': 2, 'teen': 3, 'tin': 3, 'char': 4, 'chaar': 4,
    'paanch': 5, 'panch': 5, 'pach': 5, 'chhe': 6, 'chhah': 6, 'saat': 7,
    'aath': 8, 'nau': 9, 'nav': 9, 'das': 10, 'bees': 20, 'vees': 20,
    'pachees': 25, 'pachchis': 25, 'tees': 30, 'trees': 30, 'chalis': 40,
    'chaalis': 40, 'pachas': 50, 'pachaas': 50, 'sattar': 70, 'assi': 80,
    'nabbe': 90, 'dedh': 1.5, 'dhai': 2.5, 'adhi': 2.5,
    'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6,
    'seven': 7, 'eight': 8, 'nine': 9, 'ten': 10, 'twenty': 20,
    'thirty': 30, 'forty': 40, 'fifty': 50, 'sixty': 60, 'seventy': 70,
    'eighty': 80, 'ninety': 90,
  };

  static const Map<String, double> _multipliers = {
    'सौ': 100, 'सो': 100, 'हज़ार': 1000, 'हजार': 1000, 'लाख': 100000,
    'સો': 100, 'હજાર': 1000, 'લાખ': 100000,
    'sau': 100, 'so': 100, 'hundred': 100, 'hazaar': 1000, 'hazar': 1000,
    'hajar': 1000, 'hajaar': 1000, 'thousand': 1000, 'lakh': 100000,
  };

  /// Gujarati writes hundreds as one word: "પાંચસો", "બસો".
  static const Map<String, double> _fusedHundreds = {
    'બસો': 200, 'બસ્સો': 200, 'बसो': 200, 'बस्सो': 200, 'દોઢસો': 150,
    'અઢીસો': 250, 'पांचसौ': 500, 'पाँचसौ': 500,
  };

  /// "साढ़े तीन सौ" = 350: adds a half to the next number.
  static const Set<String> _half = {'साढ़े', 'साढे', 'સાડા', 'sadhe', 'saade', 'sade'};

  static const Set<String> _rupeeWords = {
    'रुपये', 'रुपए', 'रुपया', 'रूपये', 'રૂપિયા', 'રૂપિયો', 'rupees', 'rupee',
    'rupaye', 'rupay', 'rupiya', 'rupiye', 'rs', 'rs.', '₹', 'रूपिया', 'रुपिया',
  };

  /// Script words that are also common verbs or words ("दो" = give,
  /// "બાર" = bar, "છ" vs "છે"): numbers only before a multiplier or rupee word.
  static const Set<String> _ambiguousScript = {'दो', 'नौ', 'બાર', 'નવ', 'છ', 'ચાર'};

  static final RegExp _edgePunct = RegExp(r'^[,.!?।;:"“”]+|[,.!?।;:"“”]+$');

  static bool _isDigits(String t) => RegExp(r'^\d+(?:\.\d+)?$').hasMatch(t);

  /// Result of [normalize]: the text with digits, and whether any amount
  /// was built from words (callers must read such amounts back to the user).
  static ({String text, bool usedWords}) normalize(String input) {
    final text = asciiDigits(input)
        .replaceAll('₹', ' ₹ ')
        .replaceAll(RegExp(r'(?<=\d),(?=\d{2,3}(?!\d))'), '');
    final tokens = text.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    final out = <String>[];
    var usedWords = false;

    var i = 0;
    while (i < tokens.length) {
      final parsed = _readNumber(tokens, i);
      if (parsed == null) {
        out.add(tokens[i]);
        i++;
        continue;
      }
      out.add('${_format(parsed.value)}${parsed.trailing}');
      if (parsed.fromWords) usedWords = true;
      i = parsed.next;
    }
    return (text: out.join(' '), usedWords: usedWords);
  }

  /// Splits a fused Gujarati/Hindi hundred ("પાંચસો") into its value.
  static double? _fused(String token) {
    if (_fusedHundreds.containsKey(token)) return _fusedHundreds[token];
    for (final suffix in const ['સો', 'सौ']) {
      if (token.length > suffix.length && token.endsWith(suffix)) {
        final unit = _scriptUnits[token.substring(0, token.length - suffix.length)];
        if (unit != null) return unit * 100;
      }
    }
    return null;
  }

  static String _core(String token) => token.replaceAll(_edgePunct, '');

  static ({double value, int next, bool fromWords, String trailing})? _readNumber(
    List<String> tokens,
    int start,
  ) {
    double total = 0;
    double chunk = 0;
    var half = false;
    var fromWords = false;
    var consumed = false;
    var trailing = '';
    var i = start;

    while (i < tokens.length) {
      final raw = _core(tokens[i]);
      final t = raw.toLowerCase();
      final nextRaw = i + 1 < tokens.length ? _core(tokens[i + 1]) : '';
      final next = nextRaw.toLowerCase();
      final beforeMultiplierOrRupee = _multipliers.containsKey(nextRaw) ||
          _multipliers.containsKey(next) ||
          _rupeeWords.contains(next) ||
          _rupeeWords.contains(nextRaw);
      var matched = false;

      if (raw.isEmpty) break;
      if (_half.contains(t) && chunk == 0) {
        half = true;
        matched = true;
      } else if (chunk == 0 &&
          (_isDigits(t) ||
              (_scriptUnits.containsKey(raw) &&
                  (!_ambiguousScript.contains(raw) || beforeMultiplierOrRupee)) ||
              (_latinUnits.containsKey(t) && beforeMultiplierOrRupee))) {
        final isDigit = _isDigits(t);
        final unit = isDigit ? double.parse(t) : (_scriptUnits[raw] ?? _latinUnits[t]!);
        if (!isDigit) fromWords = true;
        chunk = unit + (half ? 0.5 : 0);
        half = false;
        matched = true;
      } else if (_fused(raw) != null) {
        total += _fused(raw)! + chunk;
        chunk = 0;
        fromWords = true;
        matched = true;
      } else {
        final mult = _multipliers[raw] ?? _multipliers[t];
        if (mult != null && (chunk > 0 || _scriptStandalone(raw))) {
          total += (chunk > 0 ? chunk : 1) * mult;
          chunk = 0;
          fromWords = true;
          matched = true;
        }
      }

      if (!matched) break;
      consumed = true;
      final suffix = tokens[i].substring(tokens[i].indexOf(raw) + raw.length);
      i++;
      // Punctuation ends the number: "500, 20 chai" is two amounts.
      if (suffix.isNotEmpty) {
        trailing = suffix;
        break;
      }
    }

    if (!consumed || half && total + chunk == 0) return null;
    final value = total + chunk;
    if (value <= 0) return null;
    return (value: value, next: i, fromWords: fromWords, trailing: trailing);
  }

  /// "सौ रुपये" / "હજાર" alone mean one hundred / one thousand.
  static bool _scriptStandalone(String raw) =>
      const {'सौ', 'हज़ार', 'हजार', 'સો', 'હજાર'}.contains(raw);

  static String _format(double v) =>
      v == v.truncateToDouble() ? v.toInt().toString() : v.toString();
}
