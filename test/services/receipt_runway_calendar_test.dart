import 'dart:ffi';
import 'dart:io';

import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/screens/spending_calendar_screen.dart';
import 'package:dhanpath/services/amount_privacy_service.dart';
import 'package:dhanpath/services/database_helper.dart';
import 'package:dhanpath/services/receipt_service.dart';
import 'package:flutter_test/flutter_test.dart';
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
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('dhanpath_m4_test_');
    await databaseFactory.setDatabasesPath(tempDir.path);
    await DatabaseHelper.instance.close();
    await DatabaseHelper.instance.database;
  });

  tearDown(() async {
    await DatabaseHelper.instance.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('ReceiptService attaches, replaces old file, and removes receipts', () async {
    final createdId = await DatabaseHelper.instance.create(
      Transaction(
        amount: 420.0,
        merchantName: 'Pharmacy',
        category: 'Health',
        type: TransactionType.expense,
        date: DateTime(2026, 12, 5),
      ),
    );
    final src1 = File('${tempDir.path}/bill1.png');
    await src1.writeAsBytes([1, 2, 3, 4]);
    final src2 = File('${tempDir.path}/bill2.png');
    await src2.writeAsBytes([5, 6, 7, 8]);
    final destDir = '${tempDir.path}/receipts';

    final svc = ReceiptService();
    final stored1 = await svc.attachReceipt(
      transactionId: createdId,
      sourcePath: src1.path,
      customDestinationDir: destDir,
    );
    expect(await File(stored1).exists(), isTrue);

    final stored2 = await svc.attachReceipt(
      transactionId: createdId,
      sourcePath: src2.path,
      customDestinationDir: destDir,
    );
    expect(await File(stored2).exists(), isTrue);
    expect(await File(stored1).exists(), isFalse);

    final allBefore = await DatabaseHelper.instance.readAllTransactions();
    final fetched = allBefore.where((t) => t.id == createdId).firstOrNull;
    expect(fetched?.receiptPath, stored2);

    await svc.removeReceipt(createdId);
    final allAfter = await DatabaseHelper.instance.readAllTransactions();
    final afterRemove = allAfter.where((t) => t.id == createdId).firstOrNull;
    expect(afterRemove?.receiptPath, isNull);
    expect(await File(stored2).exists(), isFalse);
  });

  test('EmergencyRunwaySnapshot computes clean 90-day burn excluding transfers and excluded rows', () {
    final now = DateTime(2026, 12, 10);
    final txns = [
      Transaction(
        amount: 30000.0,
        merchantName: 'Rent',
        category: 'Bills & Utilities',
        type: TransactionType.expense,
        date: DateTime(2026, 11, 5),
      ),
      Transaction(
        amount: 30000.0,
        merchantName: 'Groceries',
        category: 'Food',
        type: TransactionType.expense,
        date: DateTime(2026, 12, 1),
      ),
      // Should be excluded from burn: transfer & excluded_from_analytics
      Transaction(
        amount: 50000.0,
        merchantName: 'Self Transfer',
        category: 'Transfer',
        type: TransactionType.transfer,
        date: DateTime(2026, 12, 2),
      ),
      Transaction(
        amount: 99000.0,
        merchantName: 'Reimbursed Flight',
        category: 'Travel',
        type: TransactionType.expense,
        date: DateTime(2026, 12, 3),
        excludedFromAnalytics: true,
      ),
    ];

    final snapshot = EmergencyRunwaySnapshot.calculate(
      transactions: txns,
      liquidBalance: 120000.0,
      hasBalances: true,
      now: now,
    );
    // 60000 spend over 90 days = 20000/mo -> 120000 / 20000 = 6.0 months
    expect(snapshot.avgMonthlyBurn, closeTo(20000.0, 0.01));
    expect(snapshot.runwayMonths, closeTo(6.0, 0.01));

    final zeroState = EmergencyRunwaySnapshot.calculate(
      transactions: const [],
      liquidBalance: 0.0,
      hasBalances: false,
      now: now,
    );
    expect(zeroState.hasBalances, isFalse);
    expect(zeroState.runwayMonths, 0.0);
  });

  test('SpendingCalendarEngine aggregates expenses per day cleanly', () {
    final txns = [
      Transaction(
        amount: 250.0,
        merchantName: 'Chai',
        category: 'Food',
        type: TransactionType.expense,
        date: DateTime(2026, 12, 8),
      ),
      Transaction(
        amount: 750.0,
        merchantName: 'Metro',
        category: 'Transport',
        type: TransactionType.expense,
        date: DateTime(2026, 12, 8),
      ),
      Transaction(
        amount: 1000.0,
        merchantName: 'Ignored Transfer',
        category: 'Transfer',
        type: TransactionType.transfer,
        date: DateTime(2026, 12, 8),
      ),
    ];
    final map = SpendingCalendarEngine.dailySpendMap(
      transactions: txns,
      year: 2026,
      month: 12,
    );
    expect(map[8], 1000.0);
    expect(map[9], isNull);
  });

  test('AmountPrivacyService persists toggle state and masks formatted figures', () async {
    final privacy = AmountPrivacyService.instance;
    await privacy.setHidden(false);
    expect(privacy.maskText('₹1,250'), '₹1,250');

    await privacy.toggleHidden();
    expect(privacy.hideAmounts, isTrue);
    expect(privacy.maskText('₹1,250'), '₹••••');

    await privacy.setHidden(false);
  });
}
