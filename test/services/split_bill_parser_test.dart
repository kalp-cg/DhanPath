import 'package:flutter_test/flutter_test.dart';
import 'package:dhanpath/services/split_bill_parser.dart';

void main() {
  group('SplitBillParser', () {
    test('detects when someone owes me', () {
      final detected = SplitBillParser.detectSplitBill(
        'Rahul owes me Rs.250 for dinner',
        'ALERT',
      );
      expect(detected, isNotNull);
      expect(detected!.amount, 250);
      expect(detected.personName, 'Rahul');
      expect(detected.billName, 'Food/Dinner');
      expect(detected.isPaidByMe, isTrue);
    });

    test('detects when you owe someone else (isPaidByMe is false)', () {
      final detected = SplitBillParser.detectSplitBill(
        'You owe ₹400 to Priya for movie tickets',
        'ALERT',
      );
      expect(detected, isNotNull);
      expect(detected!.amount, 400);
      expect(detected.personName, 'Priya');
      expect(detected.billName, 'Movie');
      expect(detected.isPaidByMe, isFalse);
    });

    test('detects split with friend', () {
      final detected = SplitBillParser.detectSplitBill(
        'Split Rs.600 with Amit for Uber ride',
        'ALERT',
      );
      expect(detected, isNotNull);
      expect(detected!.amount, 600);
      expect(detected.personName, 'Amit');
      expect(detected.billName, 'Ride');
      expect(detected.isPaidByMe, isTrue);
    });

    test('ignores non-split SMS', () {
      expect(
        SplitBillParser.detectSplitBill(
          'Rs.500 debited from A/c XX1234 at Swiggy',
          'HDFCBK',
        ),
        isNull,
      );
    });
  });
}
