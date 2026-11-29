import 'dart:ffi';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;
import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/services/rule_service.dart';

void main() {
  late Database db;

  setUpAll(() {
    try {
      open.overrideFor(OperatingSystem.linux, () => DynamicLibrary.open('libsqlite3.so.0'));
    } catch (_) {}
    sqfliteFfiInit();
  });

  setUp(() async {
    db = await databaseFactoryFfiNoIsolate.openDatabase(inMemoryDatabasePath);
    await db.execute('''CREATE TABLE rules (
      id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
      priority INTEGER DEFAULT 0, enabled INTEGER DEFAULT 1,
      conditions TEXT NOT NULL, actions TEXT NOT NULL,
      created_at TEXT NOT NULL, updated_at TEXT NOT NULL)''');
    await db.execute('''CREATE TABLE transactions (
      id INTEGER PRIMARY KEY AUTOINCREMENT, merchant_name TEXT NOT NULL,
      category TEXT NOT NULL, is_deleted INTEGER DEFAULT 0)''');
    for (final (m, c, d) in [
      ('SWIGGY', 'Uncategorized', 0),
      ('Swiggy ', 'Shopping', 0),
      ('SWIGGY', 'Food', 0),
      ('SWIGGY', 'Uncategorized', 1),
      ('ZOMATO', 'Uncategorized', 0),
    ]) {
      await db.insert('transactions', {'merchant_name': m, 'category': c, 'is_deleted': d});
    }
  });

  tearDown(() => db.close());

  Future<List<Rule>> rules() async =>
      (await db.query('rules', orderBy: 'priority DESC, id ASC')).map(Rule.fromMap).toList();

  test('recategorises live rows of the merchant only, case/space-insensitive', () async {
    final changed = await RuleService.learnMerchantCategoryIn(db, 'swiggy', 'Food');
    expect(changed, 2);
    final cats = (await db.query('transactions', orderBy: 'id'))
        .map((r) => r['category'])
        .toList();
    expect(cats, ['Food', 'Food', 'Food', 'Uncategorized', 'Uncategorized']);
  });

  test('creates one exact-match rule that categorises future transactions', () async {
    await RuleService.learnMerchantCategoryIn(db, 'SWIGGY', 'Food');
    final r = await rules();
    expect(r, hasLength(1));
    expect(r.single.priority, RuleService.learnedRulePriority);

    final future = Transaction(
      amount: 250,
      merchantName: 'Swiggy',
      category: 'Uncategorized',
      type: TransactionType.expense,
      date: DateTime(2026, 11, 19),
    );
    expect(RuleService.applyRulesTo(r, future).category, 'Food');
  });

  test('learning again updates the rule instead of duplicating it', () async {
    await RuleService.learnMerchantCategoryIn(db, 'SWIGGY', 'Food');
    await RuleService.learnMerchantCategoryIn(db, 'Swiggy', 'Groceries');
    final r = await rules();
    expect(r, hasLength(1));
    expect(r.single.actions.single.value, 'Groceries');
  });

  test('blank merchant is a no-op', () async {
    expect(await RuleService.learnMerchantCategoryIn(db, '  ', 'Food'), 0);
    expect(await rules(), isEmpty);
  });
}

