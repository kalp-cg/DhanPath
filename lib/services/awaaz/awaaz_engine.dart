import '../../core/categories.dart';
import '../../models/transaction_model.dart';
import '../compound_voice_parser.dart';
import '../smart_ledger_service.dart';
import 'awaaz_intent.dart';
import 'awaaz_language.dart';

/// Facts Awaaz answers from. Every number spoken comes from here; nothing is
/// estimated.
class AwaazLedger {
  const AwaazLedger({
    required this.transactions,
    required this.now,
    this.dailyLimit,
    this.dailyLeft,
    this.todaySpent = 0,
    this.monthlyBudget,
    this.monthSpent = 0,
    this.safeToSpend,
    this.safeAccountsConfigured = false,
    this.receivableLoans = 0,
    this.payableLoans = 0,
    this.activeLoanCount = 0,
    this.cardDuesTotal = 0,
    this.activeCardCount = 0,
  });

  final List<Transaction> transactions;
  final DateTime now;
  final double? dailyLimit;
  final double? dailyLeft;
  final double todaySpent;
  final double? monthlyBudget;
  final double monthSpent;
  final double? safeToSpend;
  final bool safeAccountsConfigured;
  final double receivableLoans;
  final double payableLoans;
  final int activeLoanCount;
  final double cardDuesTotal;
  final int activeCardCount;

  static DateTime periodStart(AwaazPeriod period, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    switch (period) {
      case AwaazPeriod.today:
        return today;
      case AwaazPeriod.week: // Monday-start week
        return today.subtract(Duration(days: today.weekday - DateTime.monday));
      case AwaazPeriod.month:
        return DateTime(now.year, now.month, 1);
    }
  }

  double spentIn(AwaazPeriod period, String? category) {
    final start = periodStart(period, now);
    final end = DateTime(now.year, now.month, now.day + 1);
    return transactions
        .where((t) =>
            SmartLedgerService.countsInAnalytics(t) &&
            t.type == TransactionType.expense &&
            !t.date.isBefore(start) &&
            t.date.isBefore(end) &&
            (category == null || Categories.normalize(t.category) == category))
        .fold(0.0, (sum, t) => sum + t.amount);
  }
}

/// One reply from Awaaz.
class AwaazTurn {
  const AwaazTurn(
    this.say, {
    this.pending = const [],
    this.save = false,
    this.retry = false,
    this.warning = false,
    this.suggestBudget = false,
    this.undo = false,
  });

  /// Spoken and shown on screen.
  final String say;

  /// Entries read back and waiting for yes/no. Non-empty means listen for
  /// the answer next.
  final List<ParsedVoiceItem> pending;

  /// Save the previous pending entries now.
  final bool save;

  /// Awaaz did not understand; counts towards showing examples.
  final bool retry;
  final bool warning;
  final bool suggestBudget;

  /// Remove the entries saved by the most recent yes.
  final bool undo;

  bool get awaitsConfirmation => pending.isNotEmpty;
}

/// The conversation logic, free of UI and platform code.
class AwaazEngine {
  static AwaazTurn respond({
    required AwaazLanguage lang,
    required String heard,
    required List<ParsedVoiceItem> pending,
    required AwaazLedger ledger,
    List<ParsedVoiceItem> lastSaved = const [],
  }) {
    final p = AwaazPhrases(lang);
    if (heard.trim().isEmpty) {
      // Silence while a yes/no is pending: ask for the answer, not a repeat.
      return AwaazTurn(pending.isEmpty ? p.retry : p.needYesNo, pending: pending, retry: true);
    }
    final intent = AwaazIntentParser.classify(heard);

    switch (intent.kind) {
      case AwaazIntentKind.help:
        return AwaazTurn(p.help, pending: pending);
      case AwaazIntentKind.summary:
        final start = AwaazLedger.periodStart(intent.period, ledger.now);
        final end = DateTime(ledger.now.year, ledger.now.month, ledger.now.day + 1);
        final inPeriod = ledger.transactions
            .where((t) =>
                SmartLedgerService.countsInAnalytics(t) &&
                !t.date.isBefore(start) &&
                t.date.isBefore(end))
            .toList()
          ..sort((a, b) => a.date.compareTo(b.date));
        final answer = p.summary(intent.period, inPeriod);
        return AwaazTurn(pending.isEmpty ? answer : '${p.droppedPending} $answer');
      case AwaazIntentKind.person:
        final key = intent.name!.toLowerCase();
        final mine = ledger.transactions.where((t) {
          if (!SmartLedgerService.countsInAnalytics(t)) return false;
          final who = t.merchantName.toLowerCase();
          return who == key || who.split(RegExp(r'\s+')).contains(key);
        });
        double sum(bool income) => mine
            .where((t) => income
                ? t.type == TransactionType.income
                : t.type == TransactionType.expense)
            .fold(0.0, (s, t) => s + t.amount);
        final answer = p.person(intent.name!, sum(false), sum(true));
        return AwaazTurn(pending.isEmpty ? answer : '${p.droppedPending} $answer');
      case AwaazIntentKind.undo:
        if (lastSaved.isEmpty) return AwaazTurn(p.nothingToUndo, pending: pending);
        return AwaazTurn(p.undone(lastSaved), undo: true);
      case AwaazIntentKind.scam:
        return AwaazTurn(p.scam(intent.scam!), warning: true);
      case AwaazIntentKind.yes:
        if (pending.isEmpty) return AwaazTurn(p.whatDidYouSpend);
        return AwaazTurn(p.saved, save: true);
      case AwaazIntentKind.no:
        if (pending.isEmpty) return AwaazTurn(p.whatDidYouSpend);
        return AwaazTurn(p.notSaved);
      case AwaazIntentKind.logEntry:
        return AwaazTurn(p.confirm(intent.items), pending: intent.items);
      case AwaazIntentKind.askLeft:
        return _left(p, intent.period, ledger, dropped: pending.isNotEmpty);
      case AwaazIntentKind.askSpent:
        final amount = ledger.spentIn(intent.period, intent.category);
        final answer = p.spent(intent.period, intent.category, amount);
        return AwaazTurn(pending.isEmpty ? answer : '${p.droppedPending} $answer');
      case AwaazIntentKind.askSafeToSpend:
        final answer = p.safeToSpendReply(
          configured: ledger.safeAccountsConfigured,
          safe: ledger.safeToSpend ?? 0,
        );
        return AwaazTurn(pending.isEmpty ? answer : '${p.droppedPending} $answer');
      case AwaazIntentKind.askLoans:
        final answer = p.loansReply(
          activeCount: ledger.activeLoanCount,
          receivable: ledger.receivableLoans,
          payable: ledger.payableLoans,
        );
        return AwaazTurn(pending.isEmpty ? answer : '${p.droppedPending} $answer');
      case AwaazIntentKind.askCardBills:
        final answer = p.cardBillsReply(
          cardCount: ledger.activeCardCount,
          dues: ledger.cardDuesTotal,
        );
        return AwaazTurn(pending.isEmpty ? answer : '${p.droppedPending} $answer');
      case AwaazIntentKind.unknown:
        if (pending.isNotEmpty) {
          return AwaazTurn(p.needYesNo, pending: pending, retry: true);
        }
        return AwaazTurn(p.retry, retry: true);
    }
  }

  static AwaazTurn _left(
    AwaazPhrases p,
    AwaazPeriod period,
    AwaazLedger l, {
    required bool dropped,
  }) {
    String say;
    var suggestBudget = false;
    if (period == AwaazPeriod.month && l.monthlyBudget != null) {
      final left = (l.monthlyBudget! - l.monthSpent).clamp(0.0, double.infinity);
      say = p.monthLeft(left.toDouble());
    } else if (l.dailyLeft == null || l.dailyLimit == null) {
      say = p.noBudget(l.todaySpent);
      suggestBudget = true;
    } else if (l.dailyLeft! <= 0) {
      say = p.overBudget(l.todaySpent, l.dailyLimit!);
    } else {
      say = p.todayLeft(l.dailyLeft!, l.todaySpent);
    }
    return AwaazTurn(dropped ? '${p.droppedPending} $say' : say,
        suggestBudget: suggestBudget);
  }
}

/// Everything Awaaz says, in the user's language.
class AwaazPhrases {
  const AwaazPhrases(this.lang);
  final AwaazLanguage lang;

  String _t(String hi, String gu, String en) => switch (lang) {
        AwaazLanguage.hindi => hi,
        AwaazLanguage.gujarati => gu,
        AwaazLanguage.english => en,
      };

  static String amount(double v) =>
      v == v.truncateToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  String get _rs => _t('रुपये', 'રૂપિયા', 'rupees');

  String get greeting => _t(
        'बोलिए, क्या खर्च किया? या पूछिए, आज कितना बचा?',
        'બોલો, શું ખર્ચ કર્યો? અથવા પૂછો, આજે કેટલા બચ્યા?',
        'Tell me what you spent, or ask how much is left today.',
      );

  String get help => _t(
        'ऐसे बोलिए: "500 रमेश को दिए", "चाय 20", या पूछिए "आज कितना बचा?", "आज का हिसाब", "रमेश का हिसाब"। गलती हो तो बोलिए "पिछला हटाओ"।',
        'આ રીતે બોલો: "રમેશને 500 આપ્યા", "ચા 20", અથવા પૂછો "આજે કેટલા બચ્યા?", "આજનો હિસાબ", "રમેશનો હિસાબ". ભૂલ થાય તો બોલો "છેલ્લું કાઢી નાખો".',
        'Say "gave 500 to Ramesh" or "chai 20", or ask "how much is left today?", "today\'s hisaab", "Ramesh hisaab". To fix a mistake, say "undo".',
      );

  String undone(List<ParsedVoiceItem> items) {
    final list = items.map((i) => '${amount(i.amount)} ${_who(i)}'.trim()).join(', ');
    return _t('ठीक है, हटा दिया: $list।', 'બરાબર, કાઢી નાખ્યું: $list.', 'Okay, removed: $list.');
  }

  String get nothingToUndo => _t(
        'हटाने के लिए कोई एंट्री नहीं है।',
        'કાઢવા માટે કોઈ એન્ટ્રી નથી.',
        'There is nothing to undo.',
      );

  String get whatDidYouSpend =>
      _t('बोलिए, क्या खर्च किया?', 'બોલો, શું ખર્ચ કર્યો?', 'Tell me what you spent.');

  String get retry => _t(
        'माफ़ कीजिए, फिर से बोलिए।',
        'માફ કરજો, ફરીથી બોલો.',
        'Sorry, please say it again.',
      );

  String get needYesNo => _t(
        'सेव करना है? हाँ या नहीं बोलिए।',
        'સેવ કરું? હા કે ના બોલો.',
        'Should I save it? Please say yes or no.',
      );

  String get saved =>
      _t('ठीक है, सेव कर दिया।', 'બરાબર, સેવ કરી દીધું.', 'Done, saved.');

  String get notSaved => _t(
        'ठीक है, सेव नहीं किया। फिर से बोलिए।',
        'ઠીક છે, સેવ નથી કર્યું. ફરીથી બોલો.',
        'Okay, not saved. Please say it again.',
      );

  String get droppedPending => _t(
        'पिछली एंट्री सेव नहीं की।',
        'પાછલી એન્ટ્રી સેવ નથી કરી.',
        'I did not save the last entry.',
      );

  String get saveFailed => _t(
        'सेव नहीं हो पाया। फिर से कोशिश कीजिए।',
        'સેવ ન થયું. ફરી પ્રયત્ન કરો.',
        'Could not save. Please try again.',
      );

  String get listening => _t(
        'सुन रहे हैं… बोलना पूरा हो तो दबाइए',
        'સાંભળીએ છીએ… બોલવાનું પૂરું થાય ત્યારે દબાવો',
        'Listening… tap when you are done',
      );

  String get tapToSpeak => _t('बोलने के लिए दबाइए', 'બોલવા માટે દબાવો', 'Tap to speak');

  String get yesLabel => _t('हाँ, सेव करो', 'હા, સેવ કરો', 'Yes, save');

  String get noLabel => _t('नहीं', 'ના', 'No');

  String get trySaying => _t('ऐसे बोलकर देखिए:', 'આ રીતે બોલી જુઓ:', 'Try saying:');

  List<String> get examples => switch (lang) {
        AwaazLanguage.hindi => ['500 रमेश को दिए', 'चाय 20', 'आज कितना बचा?', 'आज का हिसाब'],
        AwaazLanguage.gujarati => ['રમેશને 500 આપ્યા', 'ચા 20', 'આજે કેટલા બચ્યા?', 'આજનો હિસાબ'],
        AwaazLanguage.english => ['Gave 500 to Ramesh', 'Chai 20', 'How much is left today?', "Today's hisaab"],
      };

  String _who(ParsedVoiceItem i) => i.merchant.replaceAll(' / ', ' ').trim();

  String confirm(List<ParsedVoiceItem> items) {
    final q = _t('सही है?', 'સાચું છે?', 'Is that right?');
    if (items.length == 1) {
      final i = items.single;
      final amt = amount(i.amount);
      final who = _who(i);
      if (i.type == TransactionType.income) {
        if (who == 'Monthly Salary') {
          return _t('$amt रुपये पगार मिली। $q', '$amt રૂપિયા પગાર મળ્યો. $q', 'Salary of $amt rupees received. $q');
        }
        if (who.isEmpty) return _t('$amt रुपये मिले। $q', '$amt રૂપિયા મળ્યા. $q', 'Received $amt rupees. $q');
        return _t('$amt रुपये मिले, $who से। $q', '$amt રૂપિયા મળ્યા, $who પાસેથી. $q',
            'Received $amt rupees from $who. $q');
      }
      if (who.isEmpty) return _t('$amt रुपये खर्च। $q', '$amt રૂપિયા ખર્ચ. $q', 'Spent $amt rupees. $q');
      return _t('$amt रुपये, $who। $q', '$amt રૂપિયા, $who. $q', '$amt rupees, $who. $q');
    }
    String part(ParsedVoiceItem i) {
      final amt = amount(i.amount);
      final who = _who(i);
      if (i.type != TransactionType.income) return '$amt $who'.trim();
      return _t(who.isEmpty ? '$amt मिले' : '$amt मिले $who से',
          who.isEmpty ? '$amt મળ્યા' : '$amt મળ્યા $who પાસેથી',
          who.isEmpty ? 'received $amt' : 'received $amt from $who');
    }

    final list = items.map(part).join(', ');
    // A total only makes sense when all money went the same way.
    final sameWay = items.every((i) => i.type == items.first.type);
    if (!sameWay) {
      return _t('${items.length} एंट्री: $list। $q', '${items.length} એન્ટ્રી: $list. $q',
          '${items.length} entries: $list. $q');
    }
    final total = amount(items.fold(0.0, (s, i) => s + i.amount));
    return _t('${items.length} एंट्री: $list। कुल $total रुपये। $q',
        '${items.length} એન્ટ્રી: $list. કુલ $total રૂપિયા. $q',
        '${items.length} entries: $list. Total $total rupees. $q');
  }

  String todayLeft(double left, double spent) => _t(
        'आज ${amount(left)} रुपये बचे हैं। आज ${amount(spent)} रुपये खर्च हुए।',
        'આજે ${amount(left)} રૂપિયા બચ્યા છે. આજે ${amount(spent)} રૂપિયા ખર્ચ થયા.',
        'You have ${amount(left)} rupees left today. You spent ${amount(spent)} rupees today.',
      );

  String overBudget(double spent, double limit) => _t(
        'आज का बजट पूरा हो गया। आज ${amount(spent)} रुपये खर्च हुए, आज की सीमा ${amount(limit)} रुपये थी।',
        'આજનું બજેટ પૂરું થઈ ગયું. આજે ${amount(spent)} રૂપિયા ખર્ચ થયા, આજની મર્યાદા ${amount(limit)} રૂપિયા હતી.',
        "Today's budget is used up. You spent ${amount(spent)} rupees; today's limit was ${amount(limit)}.",
      );

  String noBudget(double spent) => _t(
        'बजट सेट नहीं है, इसलिए बचत नहीं बता सकते। आज ${amount(spent)} रुपये खर्च हुए।',
        'બજેટ સેટ નથી, એટલે બચત કહી શકતા નથી. આજે ${amount(spent)} રૂપિયા ખર્ચ થયા.',
        'No budget is set, so I cannot tell what is left. You spent ${amount(spent)} rupees today.',
      );

  String monthLeft(double left) => _t(
        'इस महीने ${amount(left)} रुपये बचे हैं।',
        'આ મહિને ${amount(left)} રૂપિયા બચ્યા છે.',
        'You have ${amount(left)} rupees left this month.',
      );

  String _period(AwaazPeriod period) => switch (period) {
        AwaazPeriod.today => _t('आज', 'આજે', 'today'),
        AwaazPeriod.week => _t('इस हफ्ते', 'આ અઠવાડિયે', 'this week'),
        AwaazPeriod.month => _t('इस महीने', 'આ મહિને', 'this month'),
      };

  static const _hiCategory = {
    'Food & Dining': 'खाने', 'Groceries': 'राशन', 'Transportation': 'आने-जाने',
    'Shopping': 'खरीदारी', 'Bills & Utilities': 'बिलों', 'Healthcare': 'दवा',
    'Rent & Housing': 'किराये', 'Entertainment': 'मनोरंजन', 'Education': 'पढ़ाई',
    'Travel': 'यात्रा',
  };
  static const _guCategory = {
    'Food & Dining': 'જમવા', 'Groceries': 'કરિયાણા', 'Transportation': 'આવવા-જવા',
    'Shopping': 'ખરીદી', 'Bills & Utilities': 'બિલ', 'Healthcare': 'દવા',
    'Rent & Housing': 'ભાડા', 'Entertainment': 'મનોરંજન', 'Education': 'ભણતર',
    'Travel': 'પ્રવાસ',
  };

  /// Today's (or this week's / month's) entries read out, last five shown.
  String summary(AwaazPeriod period, List<Transaction> entries) {
    final when = _period(period);
    if (entries.isEmpty) {
      return _t('$when कोई एंट्री नहीं है।', '$when કોઈ એન્ટ્રી નથી.', 'No entries $when.');
    }
    double total(bool income) => entries
        .where((t) => income
            ? t.type == TransactionType.income
            : (t.type == TransactionType.expense ||
                t.type == TransactionType.credit))
        .fold(0.0, (s, t) => s + t.amount);
    final out = total(false);
    final got = total(true);
    final shown = entries
        .skip(entries.length > 5 ? entries.length - 5 : 0)
        .map((t) {
          final who = t.merchantName.replaceAll(' / ', ' ').trim();
          final amt = amount(t.amount);
          if (t.type != TransactionType.income) return '$amt $who'.trim();
          return _t(who.isEmpty ? '$amt मिले' : '$amt मिले $who से',
              who.isEmpty ? '$amt મળ્યા' : '$amt મળ્યા $who પાસેથી',
              who.isEmpty ? 'received $amt' : 'received $amt from $who');
        })
        .join(', ');
    final more = entries.length > 5 ? _t(' (आखिरी 5)', ' (છેલ્લી 5)', ' (last 5)') : '';
    final gotText = got > 0
        ? _t(', मिले ${amount(got)} रुपये', ', મળ્યા ${amount(got)} રૂપિયા', ', received ${amount(got)} rupees')
        : '';
    final n = entries.length;
    return _t('$when $n एंट्री$more: $shown। कुल खर्च ${amount(out)} रुपये$gotText।',
        '$when $n એન્ટ્રી$more: $shown. કુલ ખર્ચ ${amount(out)} રૂપિયા$gotText.',
        '$n entries $when$more: $shown. Spent ${amount(out)} rupees$gotText.');
  }

  /// Money given to and received from one person. Facts only: it does not
  /// guess who owes whom.
  String person(String name, double gave, double got) {
    final g = amount(gave);
    final r = amount(got);
    if (gave <= 0 && got <= 0) {
      return _t('$name के नाम से कोई एंट्री नहीं मिली।', '$name ના નામે કોઈ એન્ટ્રી નથી.', 'No entries with $name.');
    }
    if (got <= 0) {
      return _t('$name को आपने कुल $g रुपये दिए।', '$name ને તમે કુલ $g રૂપિયા આપ્યા.', 'You gave $name $g rupees in all.');
    }
    if (gave <= 0) {
      return _t('$name से कुल $r रुपये मिले।', '$name પાસેથી કુલ $r રૂપિયા મળ્યા.', 'You received $r rupees from $name in all.');
    }
    return _t('$name: आपने $g रुपये दिए और $r रुपये मिले।', '$name: તમે $g રૂપિયા આપ્યા અને $r રૂપિયા મળ્યા.',
        '$name: you gave $g rupees and received $r rupees.');
  }

  String spent(AwaazPeriod period, String? category, double amt) {
    final when = _period(period);
    if (lang == AwaazLanguage.english) {
      final on = category == null ? '' : ' on $category';
      if (amt <= 0) return 'Nothing spent$on $when.';
      return 'You spent ${amount(amt)} rupees$on $when.';
    }
    final label = category == null
        ? ''
        : (lang == AwaazLanguage.hindi ? _hiCategory : _guCategory)[category] ?? category;
    final on = label.isEmpty ? '' : _t(' $label पर', ' $label પાછળ', '');
    if (amt <= 0) return _t('$when$on कोई खर्च नहीं हुआ।', '$when$on કોઈ ખર્ચ નથી થયો.', '');
    return _t('$when$on ${amount(amt)} $_rs खर्च हुए।', '$when$on ${amount(amt)} $_rs ખર્ચ થયા.', '');
  }

  String scam(ScamKind kind) {
    final specific = switch (kind) {
      ScamKind.pinToReceive => _t(
          'पैसे लेने के लिए कभी UPI पिन नहीं डालना पड़ता। पिन सिर्फ पैसे भेजने के लिए होता है।',
          'પૈસા મેળવવા માટે ક્યારેય UPI પિન નાખવો પડતો નથી. પિન ફક્ત પૈસા મોકલવા માટે છે.',
          'You never need your UPI PIN to receive money. The PIN is only for sending.'),
      ScamKind.otp => _t(
          'बैंक कभी ओटीपी नहीं माँगता। किसी को ओटीपी मत बताइए।',
          'બેંક ક્યારેય ઓટીપી માંગતી નથી. કોઈને ઓટીપી ન કહો.',
          'Banks never ask for your OTP. Do not share it with anyone.'),
      ScamKind.kyc => _t(
          'केवाईसी के नाम पर आए लिंक पर क्लिक मत कीजिए। सीधे अपने बैंक से पूछिए।',
          'કેવાયસીના નામે આવેલી લિંક પર ક્લિક ન કરો. સીધા તમારી બેંકમાં પૂછો.',
          'Do not open KYC links sent to you. Check with your bank directly.'),
      ScamKind.prize => _t(
          'इनाम या लॉटरी के लिए पैसे या पिन माँगना धोखा होता है।',
          'ઇનામ કે લોટરી માટે પૈસા કે પિન માંગે તો તે છેતરપિંડી છે.',
          'A prize or lottery that asks for money or your PIN is a fraud.'),
      ScamKind.remoteApp => _t(
          'किसी के कहने पर स्क्रीन शेयर वाला ऐप मत डालिए।',
          'કોઈના કહેવાથી સ્ક્રીન શેર કરતી એપ ન નાખો.',
          'Do not install a screen-sharing app because someone asked you to.'),
      ScamKind.collectRequest => _t(
          'कलेक्ट रिक्वेस्ट मंज़ूर करने से पैसे आपके खाते से जाते हैं, आते नहीं।',
          'કલેક્ટ રિક્વેસ્ટ સ્વીકારવાથી પૈસા તમારા ખાતામાંથી જાય છે, આવતા નથી.',
          'Approving a collect request sends money out of your account, it does not bring money in.'),
    };
    return _t(
      'सावधान। $specific यह धोखा हो सकता है। शक हो तो 1930 पर कॉल कीजिए।',
      'સાવધાન. $specific આ છેતરપિંડી હોઈ શકે. શંકા હોય તો 1930 પર ફોન કરો.',
      'Careful. $specific This may be a fraud. If in doubt, call 1930.',
    );
  }

  String safeToSpendReply({
    required bool configured,
    required double safe,
  }) {
    if (!configured) {
      return _t(
        'पहले खातों का बैलेंस डालें, तब सुरक्षित खर्च बता सकूँगा।',
        'પહેલા ખાતાઓનું બેલેન્સ નાખો, પછી સેફ ટુ સ્પેન્ડ જણાવી શકાશે.',
        'Add account balances first so I can calculate Safe-to-Spend.',
      );
    }
    final amt = amount(safe.abs());
    if (safe <= 0) {
      return _t(
        'कार्ड और बिल काटकर अभी सुरक्षित खर्च शून्य है ($amt रुपये कम)।',
        'કાર્ડ અને બિલ કાપીને હાલ સુરક્ષિત ખર્ચ શૂન્ય છે ($amt રૂપિયા ઓછા).',
        'After card dues and bills, Safe-to-Spend is short by $amt rupees.',
      );
    }
    return _t(
      'कार्ड और आने वाले बिल काटकर अभी $amt रुपये सुरक्षित खर्च के लिए हैं।',
      'કાર્ડ અને આવનાર બિલ કાપીને હાલ $amt રૂપિયા સુરક્ષિત રીતે ખર્ચી શકાય.',
      'After unpaid card dues and bills, $amt rupees are safe to spend.',
    );
  }

  String loansReply({
    required int activeCount,
    required double receivable,
    required double payable,
  }) {
    if (activeCount == 0) {
      return _t(
        'अभी कोई बकाया लोन या उधार नहीं है।',
        'હાલ કોઈ બાકી લોન કે ઉધાર નથી.',
        'No active loans or udhaar entries pending.',
      );
    }
    return _t(
      '$activeCount सक्रिय उधार में ${amount(receivable)} रुपये लेने हैं और ${amount(payable)} रुपये देने हैं।',
      '$activeCount ચાલુ ઉધારમાં ${amount(receivable)} રૂપિયા લેવાના છે અને ${amount(payable)} રૂપિયા આપવાના છે.',
      'Across $activeCount active loans, ${amount(receivable)} rupees receivable and ${amount(payable)} rupees payable.',
    );
  }

  String cardBillsReply({
    required int cardCount,
    required double dues,
  }) {
    if (cardCount == 0) {
      return _t(
        'कोई सक्रिय क्रेडिट कार्ड दर्ज नहीं है।',
        'કોઈ સક્રિય ક્રેડિટ કાર્ડ નોંધાયેલ નથી.',
        'No active credit cards configured.',
      );
    }
    if (dues <= 0) {
      return _t(
        'आपके सभी $cardCount क्रेडिट कार्ड का बकाया शून्य है।',
        'તમારા બધા $cardCount ક્રેડિટ કાર્ડનું બાકી બિલ શૂન્ય છે.',
        'All $cardCount tracked credit cards have zero unpaid dues.',
      );
    }
    return _t(
      '$cardCount कार्ड पर कुल ${amount(dues)} रुपये बकाया बिल हैं।',
      '$cardCount કાર્ડ પર કુલ ${amount(dues)} રૂપિયા બિલ બાકી છે.',
      'Total unpaid dues across $cardCount cards: ${amount(dues)} rupees.',
    );
  }
}
