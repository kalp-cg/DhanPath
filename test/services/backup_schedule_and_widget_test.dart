import 'dart:convert';
import 'dart:ffi' hide Size;
import 'dart:io';

import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/providers/transaction_provider.dart';
import 'package:dhanpath/screens/backup_settings_screen.dart';
import 'package:dhanpath/services/backup_service.dart';
import 'package:dhanpath/services/database_helper.dart';
import 'package:dhanpath/services/user_preferences_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;
import 'package:sqlite3/open.dart';

void main() {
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
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('dhanpath_m5_backup_wgt_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => tempDir.path,
        );
    await databaseFactory.setDatabasesPath(tempDir.path);
    await DatabaseHelper.instance.close();
    await DatabaseHelper.instance.database;
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
    await DatabaseHelper.instance.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('BackupService schedules due checks and retains max 5 encrypted snapshots', () async {
    final baseNow = DateTime(2026, 12, 1, 9, 0);
    expect(
      BackupService.isBackupDue(AutoBackupSchedule.off, null, baseNow),
      isFalse,
    );
    expect(
      BackupService.isBackupDue(AutoBackupSchedule.daily, null, baseNow),
      isTrue,
    );
    expect(
      BackupService.isBackupDue(
        AutoBackupSchedule.daily,
        baseNow.subtract(const Duration(hours: 23)),
        baseNow,
      ),
      isFalse,
    );
    expect(
      BackupService.isBackupDue(
        AutoBackupSchedule.weekly,
        baseNow.subtract(const Duration(days: 7)),
        baseNow,
      ),
      isTrue,
    );

    final svc = BackupService();
    await svc.setAutoBackupSchedule(AutoBackupSchedule.daily);
    final snapDir = Directory('${tempDir.path}/snaps');
    const pass = 'StrongKhadiPass#2026';

    for (var i = 0; i < 7; i++) {
      await svc.createLocalAutoBackupSnapshot(
        passphraseOverride: pass,
        directoryOverride: snapDir,
        now: baseNow.add(Duration(days: i)),
        retainCount: 5,
      );
    }

    final remaining = await svc.listLocalAutoBackups(directoryOverride: snapDir);
    expect(remaining.length, 5);
    expect(await svc.isPasswordProtectedBackup(remaining.first), isTrue);

    final restoredOk = await svc.restoreDatabaseBackup(
      remaining.first,
      passphrase: pass,
    );
    expect(restoredOk, isTrue);
  });

  test('BackupService bundles local receipts into encrypted snapshots and restores paths', () async {
    final svc = BackupService();
    const pass = 'StrongKhadiPass#2026';

    final origDir = Directory('${tempDir.path}/receipts');
    await origDir.create(recursive: true);
    final origFile = File('${origDir.path}/rcpt_chai.jpg');
    final imageBytes = [0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4, 5, 6];
    await origFile.writeAsBytes(imageBytes, flush: true);

    final txnId = await DatabaseHelper.instance.create(
      Transaction(
        amount: 85,
        merchantName: 'Udupi Cafe',
        category: 'Food & Dining',
        type: TransactionType.expense,
        date: DateTime(2026, 12, 9),
        receiptPath: origFile.path,
      ),
    );

    final snapDir = Directory('${tempDir.path}/snaps_with_rcpt');
    final backupFile = await svc.createLocalAutoBackupSnapshot(
      passphraseOverride: pass,
      directoryOverride: snapDir,
      now: DateTime(2026, 12, 9, 10),
    );

    // Wipe original receipt file & database record to simulate clean device restore
    await origFile.delete();
    await DatabaseHelper.instance.delete(txnId);

    final restoredReceiptsDir = Directory('${tempDir.path}/restored_receipts');
    final ok = await svc.restoreDatabaseBackup(
      backupFile,
      passphrase: pass,
      receiptsDirOverride: restoredReceiptsDir,
    );
    expect(ok, isTrue);

    final restoredTxns = await DatabaseHelper.instance.readAllTransactions();
    final match = restoredTxns.firstWhere((t) => t.merchantName == 'Udupi Cafe');
    expect(match.receiptPath, isNotNull);
    expect(match.receiptPath!.startsWith(restoredReceiptsDir.path), isTrue);
    expect(await File(match.receiptPath!).readAsBytes(), imageBytes);
  });

  test('WidgetBridge syncs budget, unpaid bills, and analytics-clean recent items to SharedPreferences', () async {
    final now = DateTime.now();
    await DatabaseHelper.instance.create(
      Transaction(
        amount: 249,
        merchantName: 'Filter Coffee',
        category: 'Food & Dining',
        type: TransactionType.expense,
        date: now,
      ),
    );
    await DatabaseHelper.instance.create(
      Transaction(
        amount: 50000,
        merchantName: 'Internal Move',
        category: 'Transfer',
        type: TransactionType.transfer,
        date: now,
        excludedFromAnalytics: true,
      ),
    );
    final db = await DatabaseHelper.instance.database;
    await db.insert('recurring_bills', {
      'name': 'Fibernet WiFi',
      'amount': 999.0,
      'category': 'Bills & Utilities',
      'day_of_month': 15,
      'is_active': 1,
      'created_at': now.toIso8601String(),
    });

    await WidgetBridge.syncFromDatabase(now: now);

    final prefs = await SharedPreferences.getInstance();
    final billsJson = jsonDecode(prefs.getString('widget_bills_payload')!)
        as Map<String, dynamic>;
    expect(billsJson['count'], 1);
    expect((billsJson['lines'] as List).first.toString(), contains('Fibernet'));

    final recentList =
        jsonDecode(prefs.getString('widget_recent_payload')!) as List<dynamic>;
    expect(recentList.length, 1);
    expect(recentList.first.toString(), contains('Filter Coffee'));
  });

  testWidgets('BackupSettingsScreen renders Scheduled Local Snapshots cleanly at 320dp 1.3x', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final provider = TransactionProvider();
    await tester.pumpWidget(
      ChangeNotifierProvider<TransactionProvider>.value(
        value: provider,
        child: MaterialApp(
          builder: (context, inner) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.3),
            ),
            child: inner!,
          ),
          home: const BackupSettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('RUN LOCAL SNAPSHOT NOW'),
      200,
      scrollable: find.byType(Scrollable),
    );
    await tester.pumpAndSettle();

    expect(find.text('SCHEDULED LOCAL SNAPSHOTS'), findsOneWidget);
    expect(find.text('DAILY'), findsOneWidget);
    expect(find.text('RUN LOCAL SNAPSHOT NOW'), findsOneWidget);
  });
}
