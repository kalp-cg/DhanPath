import 'package:flutter_test/flutter_test.dart';
import 'package:dhanpath/services/compound_voice_parser.dart';
import 'package:dhanpath/models/transaction_model.dart';

void main() {
  group('CompoundVoiceParser Comprehensive Unit Tests', () {
    test('Parses single expense accurately', () {
      final items = CompoundVoiceParser.parse('Add 20 chai');
      expect(items.length, 1);
      expect(items[0].amount, 20.0);
      expect(items[0].category, 'Food & Dining');
      expect(items[0].merchant, 'Chai / Tea');
      expect(items[0].type, TransactionType.expense);
      expect(items[0].paymentMode, 'CASH');
    });

    test(
      'Parses user specific compound multi-transaction: Add 20 chai, add 100 bike petrol, I received 2000 from my friend',
      () {
        final input =
            'Add ₹20 chai, add ₹100 bike petrol, I received ₹2,000 from my friend';
        final items = CompoundVoiceParser.parse(input);

        expect(items.length, 3);

        // Item 1: Chai 20
        expect(items[0].amount, 20.0);
        expect(items[0].category, 'Food & Dining');
        expect(items[0].type, TransactionType.expense);

        // Item 2: Bike Petrol 100
        expect(items[1].amount, 100.0);
        expect(items[1].category, 'Fuel');
        expect(items[1].merchant, 'Bike Petrol');
        expect(items[1].type, TransactionType.expense);

        // Item 3: Friend 2000 (Income)
        expect(items[2].amount, 2000.0);
        expect(items[2].type, TransactionType.income);
        expect(items[2].category, '');
        expect(items[2].merchant.toLowerCase(), contains('friend'));
      },
    );

    test(
      'Parses exact user multi-expense input: ₹20 chai to friend, ₹100 on vada paw, ₹1,000 on clothes, I received ₹33,000',
      () {
        final input =
            '₹20 chai to friend, ₹100 on vada paw, ₹1,000 on clothes, I received ₹33,000';
        final items = CompoundVoiceParser.parse(input);

        expect(items.length, 4);

        // Item 1: ₹20 chai to friend
        expect(items[0].amount, 20.0);
        expect(items[0].category, 'Food & Dining');
        expect(items[0].type, TransactionType.expense);
        expect(items[0].merchant.toLowerCase(), contains('chai'));

        // Item 2: ₹100 on vada paw
        expect(items[1].amount, 100.0);
        expect(items[1].category, 'Food & Dining');
        expect(items[1].type, TransactionType.expense);
        expect(items[1].merchant.toLowerCase(), contains('vada'));

        // Item 3: ₹1,000 on clothes
        expect(items[2].amount, 1000.0);
        expect(items[2].category, 'Shopping');
        expect(items[2].type, TransactionType.expense);
        expect(items[2].merchant.toLowerCase(), contains('cloth'));

        // Item 4: I received ₹33,000
        expect(items[3].amount, 33000.0);
        expect(items[3].type, TransactionType.income);
        expect(items[3].category, '');
      },
    );

    test(
      'Parses daily 5-expense compound voice list: ₹100 to my friend, ₹20 chai, ₹20 idli, ₹50 mendu vada, ₹100 eggs',
      () {
        final input =
            '₹100 to my friend, ₹20 chai, ₹20 idli, ₹50 mendu vada, ₹100 eggs';
        final items = CompoundVoiceParser.parse(input);

        expect(items.length, 5);

        // 1. ₹100 to my friend
        expect(items[0].amount, 100.0);
        expect(items[0].merchant, 'Paid to Friend');
        expect(items[0].category, 'Personal & Family');

        // 2. ₹20 chai
        expect(items[1].amount, 20.0);
        expect(items[1].category, 'Food & Dining');

        // 3. ₹20 idli
        expect(items[2].amount, 20.0);
        expect(items[2].merchant, 'Idli');
        expect(items[2].category, 'Food & Dining');

        // 4. ₹50 mendu vada
        expect(items[3].amount, 50.0);
        expect(items[3].merchant, 'Medu Vada');
        expect(items[3].category, 'Food & Dining');

        // 5. ₹100 eggs
        expect(items[4].amount, 100.0);
        expect(items[4].merchant, 'Eggs');
        expect(items[4].category, 'Groceries');
      },
    );

    test(
      'Parses custom wake words like Jinder or Gentle smoothly without commas',
      () {
        final input =
            'Hey Jinder 100 to my friend 20 chai 20 idli 50 mendu vada 100 eggs';
        final items = CompoundVoiceParser.parse(
          input,
          customWakeWord: 'Jinder',
        );

        expect(items.length, 5);
        expect(items[0].amount, 100.0);
        expect(items[1].amount, 20.0);
        expect(items[2].amount, 20.0);
        expect(items[3].amount, 50.0);
        expect(items[4].amount, 100.0);
      },
    );

    test('Parses Hinglish chained clauses with "aur" and "and"', () {
      final input = 'Chai 30 cash aur 120 auto and swiggy 450 card';
      final items = CompoundVoiceParser.parse(input);

      expect(items.length, 3);
      expect(items[0].amount, 30.0);
      expect(items[0].category, 'Food & Dining');
      expect(items[0].paymentMode, 'CASH');

      expect(items[1].amount, 120.0);
      expect(items[1].category, 'Auto / Transport');

      expect(items[2].amount, 450.0);
      expect(items[2].category, 'Food Delivery');
      expect(items[2].paymentMode, 'CARD');
    });

    test('Handles salary and refund income detection', () {
      final items = CompoundVoiceParser.parse(
        'Salary credited 55000 upi, refund 350',
      );
      expect(items.length, 2);
      expect(items[0].amount, 55000.0);
      expect(items[0].type, TransactionType.income);
      expect(items[0].paymentMode, 'UPI');
      expect(items[0].category, '');

      expect(items[1].amount, 350.0);
      expect(items[1].type, TransactionType.income);
      expect(items[1].merchant, 'Refund / Return');
      expect(items[1].category, '');
    });

    test('leaves unknown categories blank instead of assigning Shopping', () {
      final items = CompoundVoiceParser.parse('₹550 mystery purchase');

      expect(items, hasLength(1));
      expect(items.single.category, isEmpty);
      expect(items.single.merchant, 'Mystery Purchase');
    });

    test(
      'does not invent a merchant or category for an amount-only phrase',
      () {
        final items = CompoundVoiceParser.parse('₹250');

        expect(items, hasLength(1));
        expect(items.single.category, isEmpty);
        expect(items.single.merchant, isEmpty);
      },
    );

    test(
      'Handles grocery, healthcare and entertainment with mixed currencies',
      () {
        final items = CompoundVoiceParser.parse(
          'Sabzi ₹250 cash and doctor 800 upi and movie 400 card',
        );
        expect(items.length, 3);
        expect(items[0].amount, 250.0);
        expect(items[0].category, 'Groceries');
        expect(items[0].paymentMode, 'CASH');

        expect(items[1].amount, 800.0);
        expect(items[1].category, 'Healthcare');
        expect(items[1].paymentMode, 'UPI');

        expect(items[2].amount, 400.0);
        expect(items[2].category, 'Entertainment');
        expect(items[2].paymentMode, 'CARD');
      },
    );

    test(
      'Parses user specific phrase: Hey General 20 rupee chai and 20 rupee chai',
      () {
        final items1 = CompoundVoiceParser.parse('Hey General 20 rupee chai');
        expect(items1.length, 1);
        expect(items1[0].amount, 20.0);
        expect(items1[0].merchant, 'Chai / Tea');
        expect(items1[0].category, 'Food & Dining');

        final items2 = CompoundVoiceParser.parse('20 rupee chai');
        expect(items2.length, 1);
        expect(items2[0].amount, 20.0);
        expect(items2[0].merchant, 'Chai / Tea');
        expect(items2[0].category, 'Food & Dining');
      },
    );

    test('Gracefully returns empty list on blank input', () {
      expect(CompoundVoiceParser.parse(''), isEmpty);
      expect(CompoundVoiceParser.parse('   '), isEmpty);
      expect(CompoundVoiceParser.parse('hello there no numbers'), isEmpty);
    });
  });
}
