import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/services/compound_voice_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Hindi', () {
    test('500 रमेश को दिए', () {
      final items = CompoundVoiceParser.parse('500 रमेश को दिए');
      expect(items, hasLength(1));
      expect(items.single.amount, 500);
      expect(items.single.merchant, 'रमेश');
      expect(items.single.type, TransactionType.expense);
      expect(items.single.category, ''); // a person: never guessed
    });

    test('number words and two items joined by और', () {
      final items = CompoundVoiceParser.parse('पाँच सौ का पेट्रोल और बीस की चाय');
      expect(items.map((i) => i.amount), [500, 20]);
      expect(items[0].category, 'Fuel');
      expect(items[1].category, 'Food & Dining');
    });

    test('Devanagari digits and दवा', () {
      final items = CompoundVoiceParser.parse('दवा ३५०');
      expect(items.single.amount, 350);
      expect(items.single.category, 'Healthcare');
    });

    test('income: रमेश से 2000 मिले', () {
      final items = CompoundVoiceParser.parse('रमेश से 2000 मिले');
      expect(items.single.type, TransactionType.income);
      expect(items.single.merchant, 'रमेश');
    });

    test('"दे दो" does not create a second amount', () {
      final items = CompoundVoiceParser.parse('रमेश को 500 दे दो');
      expect(items, hasLength(1));
      expect(items.single.amount, 500);
    });
  });

  group('Gujarati', () {
    test('રમેશને ૫૦૦ આપ્યા', () {
      final items = CompoundVoiceParser.parse('રમેશને ૫૦૦ આપ્યા');
      expect(items.single.amount, 500);
      expect(items.single.merchant, 'રમેશ');
      expect(items.single.type, TransactionType.expense);
    });

    test('fused hundreds and અને', () {
      final items = CompoundVoiceParser.parse('પાંચસો નું શાક અને પચાસ ની ચા');
      expect(items.map((i) => i.amount), [500, 50]);
      expect(items[0].category, 'Groceries');
      expect(items[1].category, 'Food & Dining');
    });

    test('income: પગાર', () {
      final items = CompoundVoiceParser.parse('પગાર 20000 મળ્યો');
      expect(items.single.type, TransactionType.income);
      expect(items.single.amount, 20000);
    });

    test('ભાડું is rent', () {
      expect(CompoundVoiceParser.parse('ભાડું 5000').single.category, 'Rent & Housing');
    });
  });

  group('Hinglish', () {
    test('500 Ramesh ko diye', () {
      final items = CompoundVoiceParser.parse('500 Ramesh ko diye');
      expect(items.single.merchant, 'Ramesh');
    });

    test('paanch sau petrol aur das rupaye chai', () {
      final items = CompoundVoiceParser.parse('paanch sau petrol aur das rupaye chai');
      expect(items.map((i) => i.amount), [500, 10]);
    });

    test('rahul se 2000 mile', () {
      final item = CompoundVoiceParser.parse('rahul se 2000 mile').single;
      expect(item.type, TransactionType.income);
      expect(item.merchant, 'Rahul');
    });
  });

  test('Hindi and Gujarati keep the speaker\'s own word as the payee', () {
    final chai = CompoundVoiceParser.parse('ચા 20').single;
    expect(chai.merchant, 'ચા');
    expect(chai.category, 'Food & Dining');
    final petrol = CompoundVoiceParser.parse('पाँच सौ का पेट्रोल').single;
    expect(petrol.merchant, 'पेट्रोल');
    expect(petrol.category, 'Fuel');
    // English and Hinglish keep the readable labels.
    expect(CompoundVoiceParser.parse('chai 20').single.merchant, 'Chai / Tea');
  });

  test('pronouns are never the payee (real phrases from a phone test)', () {
    expect(CompoundVoiceParser.parse('મેં મારા દોસ્ત ને 50 આપ્યા').single.merchant, 'દોસ્ત');
    expect(CompoundVoiceParser.parse('મેં મારા દોસ્તને 50 રૂપિયા આપ્યા').single.merchant, 'દોસ્ત');
    expect(CompoundVoiceParser.parse('मैंने अपने दोस्त को 50 रुपये दिए').single.merchant, 'दोस्त');
  });

  test('detectCategory for questions', () {
    expect(CompoundVoiceParser.detectCategory('is hafte khane pe kitna gaya'), 'Food & Dining');
    expect(CompoundVoiceParser.detectCategory('આ અઠવાડિયે પેટ્રોલ માં કેટલા ગયા'), 'Transportation');
    expect(CompoundVoiceParser.detectCategory('aaj kitna bacha'), isNull);
  });
}
