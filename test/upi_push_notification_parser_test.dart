import 'package:flutter_test/flutter_test.dart';
import 'package:dhanpath/services/upi_push_notification_service.dart';
import 'package:dhanpath/models/transaction_model.dart';

void main() {
  group('UPI Push Notification Parser Tests', () {
    test('Parses Navi payment of Rs 100 to FamPay', () {
      final txn = UpiPushNotificationService.parseNotification(
        pkg: 'com.navi.navi_upi',
        title: 'Payment Successful',
        text: 'Paid ₹100 using SBI A/c XX1234 to FamPay',
        timestamp: 1731430000000,
      );

      expect(txn, isNotNull);
      expect(txn!.amount, 100.0);
      expect(txn.type, TransactionType.expense);
      expect(txn.merchantName, 'FamPay');
      expect(txn.bankName, 'Navi UPI');
    });

    test('Parses FamPay received Rs 100 notification', () {
      final txn = UpiPushNotificationService.parseNotification(
        pkg: 'com.fampay.in',
        title: 'Money Received! 🎉',
        text: 'You received ₹100 from SBI UPI',
        timestamp: 1731430000000,
      );

      expect(txn, isNotNull);
      expect(txn!.amount, 100.0);
      expect(txn.type, TransactionType.income);
      expect(txn.merchantName, 'SBI UPI');
      expect(txn.bankName, 'FamPay');
    });

    test('Parses FamPay money added to account', () {
      final txn = UpiPushNotificationService.parseNotification(
        pkg: 'com.fampay.in',
        title: 'Balance Updated',
        text: '₹100 added to your FamPay account',
        timestamp: 1731430000000,
      );

      expect(txn, isNotNull);
      expect(txn!.amount, 100.0);
      expect(txn.type, TransactionType.income);
      expect(txn.bankName, 'FamPay');
    });

    test('Parses Google Pay chai payment', () {
      final txn = UpiPushNotificationService.parseNotification(
        pkg: 'com.google.android.apps.nbu.paisa.user',
        title: 'Paid ₹20.00 to Sharma Tea Stall',
        text: 'Payment was successful using State Bank of India **1234',
        timestamp: 1731430000000,
      );

      expect(txn, isNotNull);
      expect(txn!.amount, 20.0);
      expect(txn.type, TransactionType.expense);
      expect(txn.merchantName, 'Sharma Tea Stall');
      expect(txn.category, 'Food & Dining');
      expect(txn.bankName, 'SBI UPI');
    });

    test('Parses PhonePe auto ride', () {
      final txn = UpiPushNotificationService.parseNotification(
        pkg: 'com.phonepe.app',
        title: 'Paid ₹80.00',
        text: 'Paid ₹80 successfully to Ramesh Auto using PhonePe UPI',
        timestamp: 1731430000000,
      );

      expect(txn, isNotNull);
      expect(txn!.amount, 80.0);
      expect(txn.type, TransactionType.expense);
      expect(txn.merchantName, 'Ramesh Auto');
      expect(txn.category, 'Transportation');
    });

    test('Parses SBI YONO micro-debit without cellular SMS', () {
      final txn = UpiPushNotificationService.parseNotification(
        pkg: 'com.sbi.lotusintouch',
        title: 'State Bank of India',
        text: 'Dear SBI User, your A/c ending 1234 debited by Rs.50.00 on 12-Nov-26 transfer to Suresh Kirana.',
        timestamp: 1731430000000,
      );

      expect(txn, isNotNull);
      expect(txn!.amount, 50.0);
      expect(txn.type, TransactionType.expense);
      expect(txn.merchantName, 'Suresh Kirana');
      expect(txn.category, 'Groceries');
      expect(txn.bankName, 'SBI UPI');
    });

    test('Parses Google Pay received money (Income)', () {
      final txn = UpiPushNotificationService.parseNotification(
        pkg: 'com.google.android.apps.nbu.paisa.user',
        title: 'Payment Received',
        text: 'Received ₹2,000 from Kalp Patel on Google Pay',
        timestamp: 1731430000000,
      );

      expect(txn, isNotNull);
      expect(txn!.amount, 2000.0);
      expect(txn.type, TransactionType.income);
      expect(txn.merchantName, 'Kalp Patel');
    });

    test('Ignores spam / cashback promotional push', () {
      final txn = UpiPushNotificationService.parseNotification(
        pkg: 'com.phonepe.app',
        title: 'Cashback won! 🎉',
        text: 'You won ₹10 cashback on your last recharge. Claim now.',
        timestamp: 1731430000000,
      );

      expect(txn, isNull);
    });
  });
}
