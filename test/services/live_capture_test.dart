import 'dart:ffi';
import 'dart:io';

import 'package:dhanpath/models/recurring_bill.dart';
import 'package:dhanpath/services/actionable_notification_handler.dart';
import 'package:dhanpath/services/budget_service.dart';
import 'package:dhanpath/services/database_helper.dart';
import 'package:dhanpath/services/smart_notification_engine.dart';
import 'package:dhanpath/services/sms_service.dart';
import 'package:dhanpath/services/upi_push_notification_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqlite3/open.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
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
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('dhanpath_live_test_');
    await databaseFactory.setDatabasesPath(tempDir.path);
    await DatabaseHelper.instance.close();
  });

  tearDown(() async {
    await DatabaseHelper.instance.close();
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  Future<List<Map<String, Object?>>> ledger() async =>
      (await DatabaseHelper.instance.database).query(
        'transactions',
        where: 'is_deleted = 0',
        orderBy: 'date',
      );

  Map<String, dynamic> tea(DateTime at) => {
    'package': 'com.google.android.apps.nbu.paisa.user',
    'title': 'Paid ₹20.00 to Sharma Tea Stall',
    'text': 'Payment was successful',
    'postTime': at.millisecondsSinceEpoch,
  };

  Future<bool> ingest(Map<String, dynamic> data) =>
      UpiPushNotificationService().processNotification(
        data,
        reloadProvider: false,
        onTransactionSaved: (_) async {},
      );

  test('the same payment on two days is two transactions', () async {
    expect(await ingest(tea(DateTime(2026, 12, 12, 9))), isTrue);
    expect(await ingest(tea(DateTime(2026, 12, 13, 9))), isTrue);
    expect(await ledger(), hasLength(2));
  });

  test('a payment delivered again is not recorded twice', () async {
    final at = DateTime(2026, 12, 13, 9);
    await ingest(tea(DateTime(2026, 12, 12, 9)));
    expect(await ingest(tea(at)), isTrue);
    expect(await ingest(tea(at)), isFalse);
    expect(await ledger(), hasLength(2));
  });

  test('a payment the user deleted does not come back', () async {
    final at = DateTime(2026, 12, 13, 9);
    await ingest(tea(at));
    final db = await DatabaseHelper.instance.database;
    await db.update('transactions', {'is_deleted': 1});
    expect(await ingest(tea(at)), isFalse);
    expect(await ledger(), isEmpty);
  });

  group('native queue', () {
    const queue = MethodChannel('com.dhanpath.tracker/push_notifications');
    const alerts = MethodChannel('dexterous.com/flutter/local_notifications');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late List<Map<String, Object?>> queued;
    late List<Object?> acked;
    var inbox = <Map<String, Object?>>[];
    late List<String> shown;
    final scheduled = <int>{};

    setUp(() {
      acked = [];
      shown = [];
      scheduled.clear();
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      messenger.setMockMethodCallHandler(queue, (call) async {
        if (call.method == 'drainPendingNotifications') return queued;
        if (call.method == 'readSmsInbox') return inbox;
        if (call.method == 'ackPendingNotifications') {
          acked.addAll(call.arguments as List);
        }
        return null;
      });
      messenger.setMockMethodCallHandler(alerts, (call) async {
        if (call.method == 'show') {
          shown.add((call.arguments as Map)['title'] as String);
        }
        if (call.method == 'zonedSchedule') {
          scheduled.add((call.arguments as Map)['id'] as int);
        }
        if (call.method == 'cancel') {
          final args = call.arguments;
          scheduled.remove(args is Map ? args['id'] : args);
        }
        return call.method == 'initialize' ? true : null;
      });
    });

    tearDown(() {
      messenger.setMockMethodCallHandler(queue, null);
      messenger.setMockMethodCallHandler(alerts, null);
    });

    test('a bank SMS is saved, acknowledged and not kept as OTP text', () async {
      queued = [
        {
          'id': 'a',
          'kind': 'sms',
          'sender': 'VM-HDFCBK-S',
          'body':
              'Rs.5000.00 debited from A/c XX1234 on 18-11-26 to VPA rahul@okhdfc. Ref 123456789012',
          'postTime': DateTime(2026, 11, 18, 13).millisecondsSinceEpoch,
        },
        {
          'id': 'b',
          'kind': 'sms',
          'sender': 'VM-HDFCBK-S',
          'body':
              '482913 is the OTP for your payment of Rs 900. Do not share it.',
          'postTime': DateTime(2026, 11, 18, 14).millisecondsSinceEpoch,
        },
      ];
      expect(await UpiPushNotificationService().drainPendingNotifications(), 1);
      expect(acked, ['a', 'b']);
      expect(shown, contains('Spent ₹5000'));
      final db = await DatabaseHelper.instance.database;
      expect(await ledger(), hasLength(1));
      expect(await db.query('unrecognized_sms'), isEmpty);
    });

    test('a budget warns at 80% and again at the limit, once each', () async {
      final db = await DatabaseHelper.instance.database;
      final now = DateTime.now();
      final month = DateFormat('yyyy-MM').format(now);
      await db.insert('budgets', {
        'category': 'Groceries',
        'amount': 1000.0,
        'month': month,
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      });
      Future<void> spend(double amount) async {
        await db.insert('transactions', {
          'amount': amount,
          'merchant_name': 'Kirana',
          'category': 'Groceries',
          'type': 'expense',
          'date': now.toIso8601String(),
        });
        await BudgetService().checkBudgetAlerts(month);
      }

      await spend(500);
      expect(shown, isEmpty);
      await spend(350);
      expect(shown, ['Groceries budget 85% used']);
      await spend(10);
      expect(shown, hasLength(1));
      await spend(200);
      expect(shown.last, 'Groceries budget exceeded');
      await spend(50);
      expect(shown, hasLength(2));
    });

    test('a bill reminder is scheduled, and cancelled with the bill', () async {
      SharedPreferences.setMockInitialValues({
        'notify_daily_reminder': false,
        'notify_weekly_summary': false,
      });
      final now = DateTime.now();
      final id = await DatabaseHelper.instance.insertRecurringBill(
        RecurringBill(
          name: 'Rent',
          amount: 12000,
          category: 'Rent',
          dayOfMonth: 15,
        ).toMap(),
      );
      final engine = SmartNotificationEngine();
      await engine.syncScheduledReminders();
      expect(scheduled, hasLength(2));

      await DatabaseHelper.instance.updateRecurringBill(id, {'is_active': 0});
      await engine.syncScheduledReminders();
      expect(scheduled, isEmpty);

      // "Mark as paid" from the reminder itself.
      await handleNotificationActionResponse(
        actionId: NotificationActionIds.markPaid,
        payload: 'recurring_$id',
        now: now,
      );
      final row = (await DatabaseHelper.instance.getAllRecurringBills()).single;
      expect(row['last_paid'], now.toIso8601String());
    });

    test('a sync reads the inbox once and keeps OTPs out', () async {
      const permissions = MethodChannel(
        'flutter.baseflow.com/permissions/methods',
      );
      messenger.setMockMethodCallHandler(permissions, (_) async => 1);
      addTearDown(() => messenger.setMockMethodCallHandler(permissions, null));
      final at = DateTime(2026, 12, 13, 9).millisecondsSinceEpoch;
      inbox = [
        {
          'sender': 'AD-SBIUPI-S',
          'body':
              'Dear UPI user A/C X4321 debited by 60.0 on date 13Dec26 trf to ASHA TEA STALL Refno 634900000001 -SBI',
          'date': at,
        },
        {
          'sender': 'VM-HDFCBK-S',
          'body': '482913 is your OTP for txn of Rs.999. Do not share OTP.',
          'date': at + 1000,
        },
      ];
      expect((await SmsService().scanInbox()).transactionsFound, 1);
      expect(
        (await SmsService().scanInbox(resetScan: true)).transactionsFound,
        0,
      );
      expect((await ledger()).single['amount'], 60);
      final db = await DatabaseHelper.instance.database;
      expect(await db.query('unrecognized_sms'), isEmpty);
    });

    test(
      'an item that fails stays queued and does not block the next',
      () async {
        queued = [
          {'id': 'bad', 'kind': 'sms', 'sender': 42},
          {'id': 'good', ...tea(DateTime(2026, 12, 13, 9))},
        ];
        expect(
          await UpiPushNotificationService().drainPendingNotifications(),
          1,
        );
        expect(acked, ['good']);
      },
    );
  });

  test('Android is told about everything that receives an event', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    for (final name in const [
      // Without this one every scheduled reminder is dropped silently.
      'com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver',
      'com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver',
      'com.dexterous.flutterlocalnotifications.ActionBroadcastReceiver',
      '.BankSmsReceiver',
      '.PushNotificationInterceptorService',
    ]) {
      expect(manifest, contains('android:name="$name"'), reason: name);
    }
    // Scheduling throws in release builds if R8 strips Gson's type tokens.
    final rules = File('android/app/proguard-rules.pro').readAsStringSync();
    expect(rules, contains('* extends com.google.gson.reflect.TypeToken'));
  });
}
