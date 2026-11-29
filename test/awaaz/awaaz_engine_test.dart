import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/services/awaaz/awaaz_engine.dart';
import 'package:dhanpath/services/awaaz/awaaz_intent.dart';
import 'package:dhanpath/services/awaaz/awaaz_language.dart';
import 'package:dhanpath/services/compound_voice_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 11, 26, 18); // a Thursday
  Transaction t(double amt, String cat, DateTime d, {TransactionType type = TransactionType.expense}) =>
      Transaction(amount: amt, merchantName: 'x', category: cat, type: type, date: d);

  final ledger = AwaazLedger(
    now: now,
    transactions: [
      t(120, 'Food & Dining', DateTime(2026, 11, 26, 9)),
      t(300, 'Food & Dining', DateTime(2026, 11, 24, 13)), // Tuesday, this week
      t(900, 'Food & Dining', DateTime(2026, 11, 20, 13)), // last week
      t(500, 'Fuel', DateTime(2026, 11, 25)), // legacy name, normalises
      t(5000, 'Income', DateTime(2026, 11, 26), type: TransactionType.income),
    ],
    dailyLimit: 400,
    dailyLeft: 280,
    todaySpent: 120,
    monthlyBudget: 10000,
    monthSpent: 1820,
  );
  final noBudget = AwaazLedger(transactions: const [], now: now);

  AwaazTurn say(AwaazLanguage l, String heard, {List<ParsedVoiceItem> pending = const [], AwaazLedger? on}) =>
      AwaazEngine.respond(lang: l, heard: heard, pending: pending, ledger: on ?? ledger);

  group('log, read back, confirm', () {
    test('Hindi: 500 रमेश को दिए -> read back -> हाँ saves', () {
      final first = say(AwaazLanguage.hindi, '500 रमेश को दिए');
      expect(first.say, '500 रुपये, रमेश। सही है?');
      expect(first.awaitsConfirmation, isTrue);
      expect(first.save, isFalse);

      final second = say(AwaazLanguage.hindi, 'हाँ, सही है', pending: first.pending);
      expect(second.save, isTrue);
      expect(second.say, 'ठीक है, सेव कर दिया।');
    });

    test('Gujarati: રમેશને ૫૦૦ આપ્યા -> ના does not save', () {
      final first = say(AwaazLanguage.gujarati, 'રમેશને ૫૦૦ આપ્યા');
      expect(first.say, '500 રૂપિયા, રમેશ. સાચું છે?');
      final second = say(AwaazLanguage.gujarati, 'ના', pending: first.pending);
      expect(second.save, isFalse);
      expect(second.awaitsConfirmation, isFalse);
    });

    test('English: haan na means yes', () {
      final first = say(AwaazLanguage.english, 'chai 20');
      expect(say(AwaazLanguage.english, 'haan na', pending: first.pending).save, isTrue);
    });

    test('a new amount while confirming replaces the pending entry', () {
      final first = say(AwaazLanguage.hindi, 'चाय 20');
      final fix = say(AwaazLanguage.hindi, 'नहीं 30 चाय', pending: first.pending);
      expect(fix.pending.single.amount, 30);
      expect(fix.save, isFalse);
    });

    test('silence while confirming asks for yes or no (seen on a phone)', () {
      final first = say(AwaazLanguage.gujarati, 'ચા 20');
      final turn = say(AwaazLanguage.gujarati, '', pending: first.pending);
      expect(turn.say, 'સેવ કરું? હા કે ના બોલો.');
      expect(turn.pending, first.pending);
    });

    test('mumbling while confirming asks for yes or no and keeps the entry', () {
      final first = say(AwaazLanguage.hindi, 'चाय 20');
      final turn = say(AwaazLanguage.hindi, 'अच्छा वो', pending: first.pending);
      expect(turn.retry, isTrue);
      expect(turn.pending, first.pending);
    });

    test('salary is not read as a person', () {
      expect(say(AwaazLanguage.gujarati, 'પગાર 20000 મળ્યો').say, '20000 રૂપિયા પગાર મળ્યો. સાચું છે?');
    });

    test('several entries are totalled', () {
      final turn = say(AwaazLanguage.english, 'chai 20 aur 100 petrol');
      expect(turn.pending, hasLength(2));
      expect(turn.say, contains('Total 120 rupees'));
    });
  });

  group('questions', () {
    test('aaj kitna bacha uses the daily budget', () {
      expect(say(AwaazLanguage.hindi, 'आज कितना बचा?').say,
          'आज 280 रुपये बचे हैं। आज 120 रुपये खर्च हुए।');
      expect(say(AwaazLanguage.gujarati, 'આજે કેટલા બચ્યા?').say, startsWith('આજે 280 રૂપિયા'));
      expect(say(AwaazLanguage.english, 'how much left today').say, startsWith('You have 280'));
    });

    test('without a budget it says so instead of inventing one', () {
      final turn = say(AwaazLanguage.hindi, 'aaj kitna bacha', on: noBudget);
      expect(turn.say, contains('बजट सेट नहीं है'));
      expect(turn.suggestBudget, isTrue);
    });

    test('over budget', () {
      final over = AwaazLedger(transactions: const [], now: now, dailyLimit: 100, dailyLeft: 0, todaySpent: 150);
      expect(say(AwaazLanguage.english, 'kitna bacha', on: over).say, contains('used up'));
    });

    test('is mahine kitna bacha uses the monthly budget', () {
      expect(say(AwaazLanguage.hindi, 'is mahine kitna bacha').say, 'इस महीने 8180 रुपये बचे हैं।');
    });

    test('is hafte khane pe kitna gaya counts this week only', () {
      expect(say(AwaazLanguage.hindi, 'is hafte khane pe kitna gaya').say,
          'इस हफ्ते खाने पर 420 रुपये खर्च हुए।');
    });

    test('Gujarati category and period, legacy category names count', () {
      expect(say(AwaazLanguage.gujarati, 'આ અઠવાડિયે પેટ્રોલ માં કેટલા ગયા').say,
          'આ અઠવાડિયે આવવા-જવા પાછળ 500 રૂપિયા ખર્ચ થયા.');
    });

    test('zero is reported as zero', () {
      expect(say(AwaazLanguage.english, 'how much spent on medicine this month').say,
          'Nothing spent on Healthcare this month.');
    });
  });

  group('undo and help', () {
    final saved = CompoundVoiceParser.parse('500 रमेश को दिए');

    test('undo by voice in three languages', () {
      for (final (lang, heard) in [
        (AwaazLanguage.hindi, 'पिछला हटाओ'),
        (AwaazLanguage.gujarati, 'છેલ્લું કાઢી નાખો'),
        (AwaazLanguage.english, 'undo'),
      ]) {
        final turn = AwaazEngine.respond(
            lang: lang, heard: heard, pending: const [], ledger: ledger, lastSaved: saved);
        expect(turn.undo, isTrue, reason: heard);
      }
      expect(
        AwaazEngine.respond(
                lang: AwaazLanguage.hindi, heard: 'pichla hatao', pending: const [], ledger: ledger, lastSaved: saved)
            .say,
        'ठीक है, हटा दिया: 500 रमेश।',
      );
    });

    test('nothing to undo', () {
      final turn = say(AwaazLanguage.english, 'undo');
      expect(turn.undo, isFalse);
      expect(turn.say, 'There is nothing to undo.');
    });

    test('help lists what to say', () {
      expect(AwaazIntentParser.classify('madad').kind, AwaazIntentKind.help);
      expect(say(AwaazLanguage.gujarati, 'મદદ').say, contains('છેલ્લું કાઢી નાખો'));
    });
  });

  group('hisaab', () {
    final day = DateTime(2026, 11, 29, 20);
    Transaction e(double amt, String who, int h, {TransactionType type = TransactionType.expense, int d = 29}) =>
        Transaction(amount: amt, merchantName: who, category: '', type: type, date: DateTime(2026, 11, d, h));
    final book = AwaazLedger(now: day, transactions: [
      e(20, 'ચા', 9),
      e(500, 'રમેશ', 11),
      e(200, 'રમેશ', 15, type: TransactionType.income),
      e(100, 'Ramesh Kumar', 10, d: 20),
    ]);
    AwaazTurn ask(AwaazLanguage l, String heard) =>
        AwaazEngine.respond(lang: l, heard: heard, pending: const [], ledger: book);

    test('today is read out with money out and in', () {
      expect(ask(AwaazLanguage.gujarati, 'આજનો હિસાબ').say,
          'આજે 3 એન્ટ્રી: 20 ચા, 500 રમેશ, 200 મળ્યા રમેશ પાસેથી. કુલ ખર્ચ 520 રૂપિયા, મળ્યા 200 રૂપિયા.');
      expect(AwaazIntentParser.classify('is hafte ka hisaab').period, AwaazPeriod.week);
    });

    test('per person, facts only', () {
      expect(ask(AwaazLanguage.gujarati, 'રમેશનો હિસાબ').say, 'રમેશ: તમે 500 રૂપિયા આપ્યા અને 200 રૂપિયા મળ્યા.');
      expect(ask(AwaazLanguage.hindi, 'ramesh ka hisaab').say, 'ramesh को आपने कुल 100 रुपये दिए।');
      expect(ask(AwaazLanguage.hindi, 'सुरेश का हिसाब').say, 'सुरेश के नाम से कोई एंट्री नहीं मिली।');
    });

    test('empty day', () {
      final empty = AwaazLedger(now: day, transactions: const []);
      expect(AwaazEngine.respond(lang: AwaazLanguage.english, heard: "today's hisaab", pending: const [], ledger: empty).say,
          'No entries today.');
    });
  });

  group('failures and warnings', () {
    test('empty or unclear speech asks again', () {
      expect(say(AwaazLanguage.hindi, '').say, 'माफ़ कीजिए, फिर से बोलिए।');
      expect(say(AwaazLanguage.gujarati, 'કંઈક').retry, isTrue);
    });

    test('scam phrases get a spoken warning, never a saved entry', () {
      final cases = {
        'usne bola pin daalo 5000 milenge': ScamKind.pinToReceive,
        'enter PIN to receive money': ScamKind.pinToReceive,
        'बैंक वाले ने ओटीपी माँगा': ScamKind.otp,
        'KYC update link aaya': ScamKind.kyc,
        'मेरी लॉटरी लगी है 10000 की': ScamKind.prize,
        'collect request aaya 2000 ka': ScamKind.collectRequest,
      };
      cases.forEach((heard, kind) {
        expect(AwaazIntentParser.classify(heard).scam, kind, reason: heard);
        final turn = say(AwaazLanguage.hindi, heard);
        expect(turn.warning, isTrue, reason: heard);
        expect(turn.awaitsConfirmation, isFalse, reason: heard);
        expect(turn.say, contains('1930'));
      });
    });
  });
}

