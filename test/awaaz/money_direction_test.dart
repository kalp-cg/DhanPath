// Who gave money to whom. Real sentences from a phone test: "દોસ્તે મને
// આપ્યા" (the friend gave me) was saved as an expense.
import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/services/awaaz/awaaz_engine.dart';
import 'package:dhanpath/services/awaaz/awaaz_language.dart';
import 'package:dhanpath/services/compound_voice_parser.dart';
import 'package:flutter_test/flutter_test.dart';

const _in = TransactionType.income;
const _out = TransactionType.expense;

List<(double, TransactionType, String)> p(String s) =>
    CompoundVoiceParser.parse(s).map((i) => (i.amount, i.type, i.merchant)).toList();

void main() {
  test('Gujarati: I gave the friend 100, the friend gave me 200', () {
    expect(p('સો રૂપિયા મેં દોસ્તને આપ્યા અને બસ્સો રૂપિયા દોસ્તે મને આપ્યા'), [
      (100.0, _out, 'દોસ્ત'),
      (200.0, _in, 'દોસ્ત'),
    ]);
  });

  test('Gujarati in Devanagari: "X ने आप्या" is money given TO X', () {
    expect(p('₹50 समोसा वाला ने आप्या').single.$2, _out);
    expect(p('₹100 दोस्त ने आप्या').single, (100.0, _out, 'दोस्त'));
    expect(p('₹500 कोई relative ने आप्या').single.$2, _out);
    expect(p('₹1,000 मने मारा client आप्या').single, (1000.0, _in, 'Client'));
  });

  test('all four said in one go: three out, one in', () {
    final items = p('₹50 समोसा वाला ने आप्या, ₹100 दोस्त ने आप्या, '
        '₹500 कोई relative ने आप्या, ₹1,000 मने मारा client आप्या');
    expect(items.map((i) => (i.$1, i.$2)).toList(), [
      (50.0, _out), (100.0, _out), (500.0, _out), (1000.0, _in),
    ]);
  });

  test('Hindi: "X ने दिए" means X gave (to me); "मैंने X को दिए" means I gave', () {
    expect(p('दोस्त ने 200 दिए').single.$2, _in);
    expect(p('मुझे राहुल ने 500 दिए').single.$2, _in);
    expect(p('मैंने दोस्त को 200 दिए').single.$2, _out);
    expect(p('500 रमेश को दिए').single.$2, _out);
  });

  test('romanised: the verb decides the language', () {
    expect(p('dost ne 200 diye').single.$2, _in);
    expect(p('dost ne 200 aapya').single.$2, _out);
    expect(p('mane client e 1000 aapya').single.$2, _in);
    expect(p('maine dost ko 50 diye').single.$2, _out);
  });

  test('English', () {
    expect(p('client gave me 1000').single.$2, _in);
    expect(p('gave 500 to Ramesh').single.$2, _out);
  });

  test('mixed in and out is read back per line, without a misleading total', () {
    final turn = AwaazEngine.respond(
      lang: AwaazLanguage.gujarati,
      heard: 'સો રૂપિયા મેં દોસ્તને આપ્યા અને બસ્સો રૂપિયા દોસ્તે મને આપ્યા',
      pending: const [],
      ledger: AwaazLedger(transactions: const [], now: DateTime(2026, 11, 29)),
    );
    expect(turn.say, '2 એન્ટ્રી: 100 દોસ્ત, 200 મળ્યા દોસ્ત પાસેથી. સાચું છે?');
  });

  test('Indian English as a phone heard it (real transcripts)', () {
    expect(p('Sujal give me Rs 20').single, (20.0, _in, 'Sujal'));
    expect(p('are you give me Rs 100').single.$2, _in); // "Arya" misheard
    expect(p('Jatin gave me 100').single, (100.0, _in, 'Jatin'));
    expect(p('Sujal paid me 500').single.$2, _in);
    expect(p('Jatin sent 100 to me').single.$2, _in);
    expect(p('I gave Sujal 500').single, (500.0, _out, 'Sujal'));
    expect(p('I paid 20 for chai').single.$2, _out);
    expect(p('give 20 to Sujal').single.$2, _out);
  });

  test('any language, mixed in one breath', () {
    final items = p('I gave Sujal 500, Jatin gave me 100, chai 20');
    expect(items.map((i) => (i.$1, i.$2)).toList(), [(500.0, _out), (100.0, _in), (20.0, _out)]);
    expect(p('Sujal ne mujhe 500 diye').single.$2, _in);
    expect(p('maine Jatin ko 100 diye').single.$2, _out);
    expect(p('Jatin e mane 100 aapya').single.$2, _in);
    expect(p('Sujal ne 500 aapya').single.$2, _out);
  });

  test('punctuation from the speech engine keeps the name (real phone output)', () {
    expect(p('Sujal, give me ₹500.').single, (500.0, _in, 'Sujal'));
    expect(p('Jatin, I gave you 200.').single, (200.0, _out, 'Jatin'));
    expect(p('રમેશ, મને 500 આપ્યા.').single, (500.0, _in, 'રમેશ'));
    final chai = CompoundVoiceParser.parse('चाय, 20 रुपये।').single;
    expect(chai.merchant, 'चाय');
    expect(chai.category, 'Food & Dining');
    // Separate amounts are still separate entries.
    expect(p('Sujal gave me 500, chai 20').length, 2);
  });
}
