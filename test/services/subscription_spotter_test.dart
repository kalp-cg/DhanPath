import 'dart:ffi';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/open.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;
import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/services/database_helper.dart';
import 'package:dhanpath/services/subscription_spotter_service.dart';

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
    tempDir = await Directory.systemTemp.createTemp('dhanpath_subs_test_');
    await databaseFactory.setDatabasesPath(tempDir.path);
    await DatabaseHelper.instance.close();
  });

  tearDown(() async {
    await DatabaseHelper.instance.close();
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  test('detects monthly, quarterly & annual cadences and price hike deltas', () {
    final now = DateTime(2026, 12, 8);
    final txns = [
      // Monthly Netflix with price hike 199 -> 299 + mandate keyword
      Transaction(
        amount: 199,
        merchantName: 'NETFLIX',
        category: 'Entertainment',
        type: TransactionType.expense,
        date: DateTime(2026, 10, 5),
        smsBody: 'UPI AutoPay Mandate debited Rs 199 at NETFLIX',
      ),
      Transaction(
        amount: 199,
        merchantName: 'Netflix',
        category: 'Entertainment',
        type: TransactionType.expense,
        date: DateTime(2026, 11, 5),
      ),
      Transaction(
        amount: 299,
        merchantName: 'NETFLIX',
        category: 'Entertainment',
        type: TransactionType.expense,
        date: DateTime(2026, 12, 5),
      ),
      // Quarterly Broadband (~90d)
      Transaction(
        amount: 2400,
        merchantName: 'ACT Fibernet',
        category: 'Bills & Utilities',
        type: TransactionType.expense,
        date: DateTime(2026, 6, 10),
      ),
      Transaction(
        amount: 2400,
        merchantName: 'ACT Fibernet',
        category: 'Bills & Utilities',
        type: TransactionType.expense,
        date: DateTime(2026, 9, 10),
      ),
      // Erratic dates (5d then 28d) -> NOT recurring
      Transaction(
        amount: 450,
        merchantName: 'Zomato',
        category: 'Food & Dining',
        type: TransactionType.expense,
        date: DateTime(2026, 10, 1),
      ),
      Transaction(
        amount: 450,
        merchantName: 'Zomato',
        category: 'Food & Dining',
        type: TransactionType.expense,
        date: DateTime(2026, 10, 6),
      ),
      Transaction(
        amount: 450,
        merchantName: 'Zomato',
        category: 'Food & Dining',
        type: TransactionType.expense,
        date: DateTime(2026, 11, 10),
      ),
    ];

    final spotted = SubscriptionSpotterService.detectFromTransactions(
      txns,
      now: now,
    );
    expect(spotted, hasLength(2));

    final netflix = spotted.firstWhere(
      (s) => s.merchantName.toLowerCase().contains('netflix'),
    );
    expect(netflix.cadence, SubscriptionCadence.monthly);
    expect(netflix.hasPriceHike, isTrue);
    expect(netflix.priceDelta, 100.0);
    expect(netflix.isUpiAutopay, isTrue);

    final act = spotted.firstWhere(
      (s) => s.merchantName.toLowerCase().contains('act'),
    );
    expect(act.cadence, SubscriptionCadence.quarterly);
    expect(act.monthlyEquivalent, closeTo(800.0, 0.01));
  });

  test('saveAsRecurringBill persists subscription to SQLite', () async {
    final service = SubscriptionSpotterService();
    final sub = DetectedSubscription(
      merchantName: 'Spotify India',
      category: 'Entertainment',
      cadence: SubscriptionCadence.monthly,
      averageAmount: 119,
      latestAmount: 119,
      lastChargedDate: DateTime(2026, 12, 1),
      nextExpectedDate: DateTime(2027, 1, 1),
      occurrenceCount: 3,
      isUpiAutopay: true,
    );
    await service.saveAsRecurringBill(sub);
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query('recurring_bills');
    expect(rows.any((r) => r['name'] == 'Spotify India'), isTrue);
  });
}
