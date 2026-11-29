import 'dart:ffi';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;
import 'package:dhanpath/core/categories.dart';
import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/services/database_helper.dart';

void main() {
  group('normalize', () {
    test('legacy and parser names map to the canonical vocabulary', () {
      expect(Categories.normalize('Food'), 'Food & Dining');
      expect(Categories.normalize('Fuel'), 'Transportation');
      expect(Categories.normalize('Grocery'), 'Groceries');
      expect(Categories.normalize('Expense'), Categories.uncategorized);
      expect(Categories.normalize('Other'), 'Others');
    });

    test('user-created categories pass through unchanged', () {
      expect(Categories.normalize('Mess & Canteen'), 'Mess & Canteen');
      expect(Categories.normalize('Pet Care'), 'Pet Care');
    });

    test('every picker category is already canonical', () {
      for (final c in Categories.expense) {
        expect(Categories.normalize(c), c);
      }
    });
  });

  group('fromMerchant', () {
    test('known brands', () {
      expect(Categories.fromMerchant('SWIGGY'), 'Food & Dining');
      expect(Categories.fromMerchant('Blinkit Commerce'), 'Groceries');
      expect(Categories.fromMerchant('JIO Postpaid'), 'Bills & Utilities');
      expect(Categories.fromMerchant('GUJARAT STATE ROAD TRANSP'), 'Transportation');
      expect(Categories.fromMerchant('IRCTC'), 'Travel');
    });

    test('people and placeholders are never guessed', () {
      expect(Categories.fromMerchant('MANSUKHBHAI SHIVABHAI MAH'), isNull);
      expect(Categories.fromMerchant('9978879407'), isNull);
      expect(Categories.fromMerchant('Unknown'), isNull);
      expect(Categories.fromMerchant('aryaunjha'), isNull);
    });

    test('regressions found on real data', () {
      expect(Categories.fromMerchant('SWIGGY INSTAMART'), 'Groceries');
      expect(Categories.fromMerchant('Amazon Pay Balance'), 'Transfers');
      expect(Categories.fromMerchant('Khodiya Pan Parlour'), isNull);
      expect(Categories.fromMerchant('NEW A ONE AMUL PARLOUR'), 'Food & Dining');
    });

    test('matches whole words only', () {
      expect(Categories.fromMerchant('Steady Traders'), isNull); // not "tea"
      expect(Categories.fromMerchant('Automobile Works'), isNull); // not "auto"
    });
  });

  test('resolve keeps a real category and never overrides the user', () {
    String r(String cur, String m, [TransactionType t = TransactionType.expense]) =>
        Categories.resolve(current: cur, merchant: m, type: t);
    expect(r('Shopping', 'Swiggy'), 'Shopping');
    expect(r('Expense', 'Swiggy'), 'Food & Dining');
    expect(r('Expense', 'Rahul Sharma'), Categories.uncategorized);
    expect(r('Expense', 'Swiggy', TransactionType.income), Categories.income);
  });

  group('v20 migration', () {
    late Database db;
    setUpAll(() {
      try {
        open.overrideFor(OperatingSystem.linux, () => DynamicLibrary.open('libsqlite3.so.0'));
      } catch (_) {}
      sqfliteFfiInit();
    });
    setUp(() async {
      db = await databaseFactoryFfiNoIsolate.openDatabase(inMemoryDatabasePath);
      await db.execute('CREATE TABLE transactions (id INTEGER PRIMARY KEY, merchant_name TEXT, category TEXT, type TEXT)');
      await db.execute('CREATE TABLE budgets (id INTEGER PRIMARY KEY, category TEXT, amount REAL, month TEXT)');
    });
    tearDown(() => db.close());

    test('renames, categorises known merchants, leaves people uncategorised', () async {
      await db.insert('transactions', {'merchant_name': 'SWIGGY', 'category': 'Expense', 'type': 'expense'});
      await db.insert('transactions', {'merchant_name': 'Rahul', 'category': 'Expense', 'type': 'expense'});
      await db.insert('transactions', {'merchant_name': 'X', 'category': 'Fuel', 'type': 'expense'});
      await db.insert('transactions', {'merchant_name': 'Employer', 'category': 'Income', 'type': 'income'});
      await DatabaseHelper.migrateCategoriesV20(db);
      final cats = (await db.query('transactions', orderBy: 'id')).map((r) => r['category']).toList();
      expect(cats, ['Food & Dining', 'Uncategorized', 'Transportation', 'Income']);
    });

    test('budgets that collapse onto one category are merged, amounts summed', () async {
      await db.insert('budgets', {'category': 'Fuel', 'amount': 1000, 'month': '2026-11'});
      await db.insert('budgets', {'category': 'Transport', 'amount': 500, 'month': '2026-11'});
      await db.insert('budgets', {'category': 'Food', 'amount': 3000, 'month': '2026-11'});
      await DatabaseHelper.migrateCategoriesV20(db);
      final rows = await db.query('budgets', orderBy: 'category');
      expect(rows.map((r) => [r['category'], r['amount']]).toList(), [
        ['Food & Dining', 3000.0],
        ['Transportation', 1500.0],
      ]);
    });
  });
}
