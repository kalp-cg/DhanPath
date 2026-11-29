import '../compound_voice_parser.dart';
import 'indic_text.dart';

enum AwaazIntentKind { logEntry, askLeft, askSpent, yes, no, scam, undo, help, unknown }

enum AwaazPeriod { today, week, month }

enum ScamKind { pinToReceive, otp, kyc, prize, remoteApp, collectRequest }

class AwaazIntent {
  const AwaazIntent(
    this.kind, {
    this.items = const [],
    this.period = AwaazPeriod.today,
    this.category,
    this.scam,
    this.amountFromWords = false,
  });

  final AwaazIntentKind kind;
  final List<ParsedVoiceItem> items;
  final AwaazPeriod period;

  /// Canonical category for [AwaazIntentKind.askSpent], or null for all.
  final String? category;
  final ScamKind? scam;

  /// The amount was heard as words ("पाँच सौ"), not digits.
  final bool amountFromWords;
}

/// Routes one utterance to an intent using keywords in Hindi, Gujarati,
/// English and romanised Hinglish. Deterministic: same words, same answer.
class AwaazIntentParser {
  static final RegExp _split = RegExp(r'[\s,.;!?।"“”]+');

  static const _no = {
    'nahi', 'nahin', 'nai', 'na', 'no', 'nope', 'galat', 'mat', 'cancel',
    'wrong', 'khotu', 'nathi',
    'नहीं', 'नही', 'ना', 'गलत', 'मत', 'ના', 'નહીં', 'નહિ', 'ખોટું', 'નથી',
  };

  static const _yes = {
    'haan', 'han', 'haa', 'ha', 'haanji', 'hanji', 'ji', 'yes', 'yeah', 'yep',
    'ok', 'okay', 'sahi', 'theek', 'thik', 'correct', 'right', 'barabar',
    'saachu', 'sachu', 'save',
    'हाँ', 'हां', 'हा', 'जी', 'सही', 'ठीक', 'હા', 'હાં', 'સાચું', 'સાચુ', 'બરાબર',
  };

  static const _left = {
    'bacha', 'bache', 'bachi', 'baki', 'baaki', 'left', 'remaining', 'bachya',
    'bachyu', 'bachyo', 'budget',
    'बचा', 'बचे', 'बची', 'बाकी', 'बजट', 'બચ્યા', 'બચ્યું', 'બચ્યો', 'બાકી', 'બજેટ',
  };

  static const _question = {
    'kitna', 'kitne', 'kitni', 'how', 'ketla', 'ketlu', 'ketlo', 'total',
    'कितना', 'कितने', 'कितनी', 'કેટલા', 'કેટલું', 'કેટલો',
  };

  /// "pichla hatao", "undo", "છેલ્લું કાઢી નાખો": remove the last saved entry.
  static const _undo = {
    'undo', 'hatao', 'hata', 'hatado', 'mitao', 'delete', 'remove', 'kadhi', 'kadho',
    'हटाओ', 'हटा', 'हटादो', 'मिटाओ', 'मिटा', 'डिलीट', 'કાઢી', 'કાઢો', 'હટાવો', 'ભૂંસી', 'ડિલીટ',
  };

  static const _help = {'help', 'madad', 'sahay', 'मदद', 'सहायता', 'મદદ', 'સહાય'};

  static const _week = {
    'hafte', 'hafta', 'week', 'athvadiye', 'athvadiya',
    'हफ्ते', 'हफ़्ते', 'हफ्ता', 'सप्ताह', 'અઠવાડિયે', 'અઠવાડિયા', 'અઠવાડિયું',
  };

  static const _month = {
    'mahine', 'mahina', 'month', 'mahino',
    'महीने', 'महीना', 'મહિને', 'મહિના', 'મહિનો',
  };

  static AwaazIntent classify(String heard) {
    final normalized = IndicText.normalize(heard);
    final text = normalized.text.toLowerCase().trim();
    if (text.isEmpty) return const AwaazIntent(AwaazIntentKind.unknown);
    final tokens = text.split(_split).where((t) => t.isNotEmpty).toList();
    final hasDigits = RegExp(r'\d').hasMatch(text);
    bool any(Set<String> words) => tokens.any(words.contains);

    final scam = _scam(text, tokens);
    if (scam != null) return AwaazIntent(AwaazIntentKind.scam, scam: scam);

    if (!hasDigits && any(_undo)) return const AwaazIntent(AwaazIntentKind.undo);
    if (!hasDigits && any(_help)) return const AwaazIntent(AwaazIntentKind.help);

    if (!hasDigits && tokens.length <= 5) {
      // "haan na" / "हाँ ना" is a tag question meaning yes.
      final strongNo = tokens.any((t) => _no.contains(t) && t != 'na' && t != 'ना');
      if (strongNo) return const AwaazIntent(AwaazIntentKind.no);
      if (any(_yes)) return const AwaazIntent(AwaazIntentKind.yes);
      if (any(_no)) return const AwaazIntent(AwaazIntentKind.no);
    }

    final period = any(_week)
        ? AwaazPeriod.week
        : (any(_month) ? AwaazPeriod.month : AwaazPeriod.today);

    if (!hasDigits && any(_left)) {
      return AwaazIntent(AwaazIntentKind.askLeft, period: period);
    }
    if (!hasDigits && any(_question)) {
      return AwaazIntent(
        AwaazIntentKind.askSpent,
        period: period,
        category: CompoundVoiceParser.detectCategory(heard),
      );
    }

    if (hasDigits) {
      final items = CompoundVoiceParser.parse(heard);
      if (items.isNotEmpty) {
        return AwaazIntent(
          AwaazIntentKind.logEntry,
          items: items,
          amountFromWords: normalized.usedWords,
        );
      }
    }
    return const AwaazIntent(AwaazIntentKind.unknown);
  }

  /// Common UPI fraud scripts. A helper, not a guarantee: it reacts to what
  /// the user says, it does not inspect any call or message.
  static ScamKind? _scam(String text, List<String> tokens) {
    bool has(Iterable<String> words) =>
        words.any((w) => w.contains(' ') ? text.contains(w) : tokens.contains(w));

    const pin = ['pin', 'पिन', 'પિન', 'upi pin'];
    const receive = [
      'receive', 'receiving', 'milenge', 'milega', 'lene', 'paane', 'aayenge',
      'get money', 'मिलेंगे', 'मिलेगा', 'लेने', 'पाने', 'आएंगे', 'લેવા', 'મળશે',
      'મેળવવા', 'આવશે', 'malse', 'levaa', 'leva',
    ];
    if (has(pin) && has(receive)) return ScamKind.pinToReceive;

    const otp = ['otp', 'ओटीपी', 'ઓટીપી'];
    const share = [
      'share', 'bata', 'batao', 'bhej', 'bhejo', 'maang', 'maanga', 'manga',
      'asked', 'ask', 'tell', 'kaho', 'mangyo', 'बताओ', 'बताया', 'भेजो', 'भेजा',
      'माँगा', 'मांगा', 'मांग', 'बताना', 'પૂછ્યો', 'માંગ્યો', 'કહો', 'મોકલો', 'આપો',
    ];
    if (has(otp) && has(share)) return ScamKind.otp;

    if (has(['kyc', 'केवाईसी', 'કેવાયસી'])) return ScamKind.kyc;
    if (has([
      'lottery', 'lucky draw', 'prize', 'inaam', 'inam', 'jackpot',
      'लॉटरी', 'इनाम', 'ईनाम', 'लकी ड्रा', 'લોટરી', 'ઇનામ', 'ઈનામ',
    ])) {
      return ScamKind.prize;
    }
    if (has(['anydesk', 'teamviewer', 'quicksupport', 'screen share'])) {
      return ScamKind.remoteApp;
    }
    if (has(['collect request', 'कलेक्ट रिक्वेस्ट'])) {
      return ScamKind.collectRequest;
    }
    return null;
  }
}
