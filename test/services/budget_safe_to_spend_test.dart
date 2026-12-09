import 'dart:ffi';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/open.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;
import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/services/budget_service.dart';
import 'package:dhanpath/services/database_helper.dart';
import 'package:dhanpath/services/smart_ledger_service.dart';

void main() {
  late Directory tempDir;
  late BudgetService budgetService;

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
    tempDir = await Directory.systemTemp.createTemp('dhanpath_budget_m3_');
    await databaseFactory.setDatabasesPath(tempDir.path);
    await DatabaseHelper.instance.close();
    budgetService = BudgetService();
  });

  tearDown(() async {
    await DatabaseHelper.instance.close();
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  group('Custom Budget Cycles & Bounded Rollover', () {
    test('last_working_day skips weekends cleanly', () {
      // Oct 31, 2026 is Saturday -> last working day is Oct 30 (Friday)
      final octLwd = BudgetService.lastWorkingDayOfMonth(2026, 10);
      expect(octLwd, DateTime(2026, 10, 30));

      final range = BudgetService.resolveCycleRange(
        referenceDate: DateTime(2026, 11, 5),
        cycleType: 'last_working_day',
        repeatAnchor: -1,
      );
      expect(range.start, DateTime(2026, 10, 30));
    });

    test('clamps monthly anchor 31 safely to short February', () {
      final range = BudgetService.resolveCycleRange(
        referenceDate: DateTime(2026, 3, 2),
        cycleType: 'monthly',
        repeatAnchor: 31,
      );
      expect(range.start, DateTime(2026, 2, 28));
    });

    test('bounds rollover carry within [-base, +base]', () {
      expect(
        BudgetService.computeBoundedRollover(prevBudget: 5000, prevSpent: 3200),
        1800,
      );
      expect(
        BudgetService.computeBoundedRollover(
          prevBudget: 5000,
          prevSpent: 19000,
        ),
        -5000,
      );
      expect(
        BudgetService.computeBoundedRollover(prevBudget: 0, prevSpent: 100),
        0,
      );
    });
  });

  group('Safe-to-Spend & Challenges', () {
    test('calculates Safe-to-Spend by deducting unpaid card dues and due bills', () async {
      var snap = await budgetService.calculateSafeToSpend(
        now: DateTime(2026, 12, 8),
      );
      expect(snap.hasConfiguredAccounts, isFalse);
      expect(snap.safeToSpend, 0.0);

      await DatabaseHelper.instance.createAccount({
        'bank_name': 'HDFC Bank',
        'account_number': '1234',
        'account_type': 'Savings',
        'current_balance': 50000.0,
        'is_active': 1,
      });
      await SmartLedgerService().saveCreditCard(
        cardName: 'OneCard',
        bankName: 'OneCard',
        last4: '9081',
        creditLimit: 100000,
        currentBalance: 8000.0,
      );
      final db = await DatabaseHelper.instance.database;
      await db.insert('recurring_bills', {
        'name': 'Rent',
        'amount': 12000.0,
        'category': 'Rent & Housing',
        'day_of_month': 10,
        'is_active': 1,
        'created_at': DateTime.now().toIso8601String(),
      });

      snap = await budgetService.calculateSafeToSpend(
        now: DateTime(2026, 12, 8),
      );
      expect(snap.hasConfiguredAccounts, isTrue);
      expect(snap.liquidTotal, 50000.0);
      expect(snap.unpaidCardDues, 8000.0);
      expect(snap.upcomingBills, 12000.0);
      expect(snap.safeToSpend, 30000.0);
    });

    test('evaluates No-Spend Days challenge excluding excluded/transfer txns', () async {
      await budgetService.createChallenge(
        kind: 'category_week',
        categoryName: 'Food & Dining',
        startDate: DateTime(2026, 12, 1),
        lengthDays: 5,
        targetDays: 5,
      );
      await DatabaseHelper.instance.create(
        Transaction(
          amount: 250,
          merchantName: 'Swiggy',
          category: 'Food & Dining',
          type: TransactionType.expense,
          date: DateTime(2026, 12, 3, 13, 0),
        ),
      );
      await DatabaseHelper.instance.create(
        Transaction(
          amount: 1000,
          merchantName: 'Rent',
          category: 'Rent & Housing',
          type: TransactionType.expense,
          date: DateTime(2026, 12, 2),
        ),
      );

      final progress = await budgetService.getChallengesWithProgress(
        now: DateTime(2026, 12, 5),
      );
      expect(progress, hasLength(1));
      // 5 days evaluated: Day 3 spent Food -> 4 clean days passed
      expect(progress.first.passedDays, 4);
      expect(progress.first.currentStreak, 2);
    });
  });
}
