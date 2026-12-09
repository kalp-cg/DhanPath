import 'dart:ffi';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/open.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;
import 'package:dhanpath/services/database_helper.dart';
import 'package:dhanpath/services/rule_service.dart';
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

  group('UPI Push Notification Rule Application & Dedup', () {
    late Directory tempDir;

    setUpAll(() {
      try {
        open.overrideFor(
          OperatingSystem.linux,
          () => DynamicLibrary.open('libsqlite3.so.0'),
        );
      } catch (_) {}
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfiNoIsolate;
    });

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('dhanpath_push_test_');
      await DatabaseHelper.instance.close();
      await databaseFactory.setDatabasesPath(tempDir.path);
    });

    tearDown(() async {
      await DatabaseHelper.instance.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('applies learned rules before saving and notifying', () async {
      await RuleService().addRule(
        Rule(
          name: 'Sharma Stores rule',
          conditions: [
            RuleCondition(
              field: 'merchant',
              operator: 'contains',
              value: 'sharma stores',
            ),
          ],
          actions: [RuleAction(type: 'set_category', value: 'Groceries')],
        ),
      );

      Transaction? notifiedTxn;
      final saved = await UpiPushNotificationService().processNotification(
        {
          'package': 'com.google.android.apps.nbu.paisa.user',
          'title': 'Paid ₹180.00 to Sharma Stores',
          'text': 'Payment was successful',
          'postTime': 1731430000000,
        },
        reloadProvider: false,
        onTransactionSaved: (txn) async {
          notifiedTxn = txn;
        },
      );

      expect(saved, isTrue);
      expect(notifiedTxn, isNotNull);
      expect(notifiedTxn!.category, 'Groceries');

      // Immediate duplicate push within 60s must be ignored
      final dupe = await UpiPushNotificationService().processNotification(
        {
          'package': 'com.google.android.apps.nbu.paisa.user',
          'title': 'Paid ₹180.00 to Sharma Stores',
          'text': 'Payment was successful',
          'postTime': 1731430010000,
        },
        reloadProvider: false,
        onTransactionSaved: (_) async {},
      );
      expect(dupe, isFalse);
    });

    test('drains queued background notifications and notifies Kotlin finish', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
      final methodCalls = <String>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

      messenger.setMockMethodCallHandler(
        const MethodChannel('com.dhanpath.tracker/push_notifications'),
        (call) async {
          methodCalls.add(call.method);
          switch (call.method) {
            case 'drainPendingNotifications':
              return [
                {
                  'package': 'com.phonepe.app',
                  'title': 'Received ₹100',
                  'text': 'Money received from Rahul in your bank account',
                  'postTime': DateTime.now().millisecondsSinceEpoch,
                },
              ];
            case 'isBatteryOptimizationIgnored':
              return false;
            case 'finishBackgroundPushSync':
              return true;
          }
          return null;
        },
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('dexterous.com/flutter/local_notifications'),
        (call) async {
          methodCalls.add('local_notif:${call.method}');
          return true;
        },
      );

      final added = await UpiPushNotificationService().drainPendingNotifications();
      await UpiPushNotificationService().finishBackgroundSync();
      final batteryOk =
          await UpiPushNotificationService().isBatteryOptimizationIgnored();
      final db = await DatabaseHelper.instance.database;
      final rows = await db.query('transactions', where: 'is_deleted = 0');

      expect(added, 1);
      expect(batteryOk, isFalse);
      expect(rows.any((r) => (r['amount'] as num) == 100.0), isTrue);
      expect(methodCalls, contains('drainPendingNotifications'));
      expect(methodCalls, contains('finishBackgroundPushSync'));
      expect(methodCalls, contains('isBatteryOptimizationIgnored'));
    });

    test('blocks matching push notifications and persists rule tags + history', () async {
      await RuleService().addRule(
        Rule(
          name: 'Block tiny push alerts',
          priority: 20,
          conditions: [
            RuleCondition(
              field: RuleField.amount,
              operator: RuleOperator.lessThan,
              value: '10',
            ),
          ],
          actions: [RuleAction(type: 'block')],
        ),
      );
      await RuleService().addRule(
        Rule(
          name: 'Tag Zomato Work',
          priority: 10,
          conditions: [
            RuleCondition(
              field: RuleField.merchant,
              operator: RuleOperator.contains,
              value: 'zomato',
            ),
          ],
          actions: [
            RuleAction(
              field: RuleField.tags,
              actionType: RuleActionType.addTag,
              value: 'Business',
            ),
          ],
        ),
      );

      var notifiedBlocked = false;
      final blockedSaved = await UpiPushNotificationService().processNotification(
        {
          'package': 'com.google.android.apps.nbu.paisa.user',
          'title': 'Paid ₹5.00 to Chai Point',
          'text': 'Payment was successful',
          'postTime': 1731430500000,
        },
        reloadProvider: false,
        onTransactionSaved: (_) async {
          notifiedBlocked = true;
        },
      );
      expect(blockedSaved, isFalse);
      expect(notifiedBlocked, isFalse);

      final zomatoSaved = await UpiPushNotificationService().processNotification(
        {
          'package': 'com.google.android.apps.nbu.paisa.user',
          'title': 'Paid ₹350.00 to Zomato',
          'text': 'Payment was successful',
          'postTime': 1731430600000,
        },
        reloadProvider: false,
        onTransactionSaved: (_) async {},
      );
      expect(zomatoSaved, isTrue);

      final db = await DatabaseHelper.instance.database;
      final txns = await db.query('transactions', where: "merchant_name = 'Zomato'");
      expect(txns, hasLength(1));
      final txId = (txns.first['id'] as num).toInt();
      final tags = await DatabaseHelper.instance.getTagNamesForTransactions([txId]);
      expect(tags[txId], ['Business']);
      final counts = await DatabaseHelper.instance.getRuleApplicationCounts();
      expect(counts.values.fold<int>(0, (a, b) => a + b), 1);
    });
  });
}
