import 'dart:ffi';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/open.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;
import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/services/actionable_notification_handler.dart';
import 'package:dhanpath/services/database_helper.dart';
import 'package:dhanpath/services/taught_sms_service.dart';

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
    tempDir = await Directory.systemTemp.createTemp('dhanpath_taught_test_');
    await databaseFactory.setDatabasesPath(tempDir.path);
    await DatabaseHelper.instance.close();
  });

  tearDown(() async {
    await DatabaseHelper.instance.close();
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  group('Schema v24 Migration & Parity Tables', () {
    test('upgrades existing v23 tables idempotently to v24', () async {
      final db = await openDatabase(
        inMemoryDatabasePath,
        version: 23,
        onCreate: (db, _) async {
          await db.execute('''
            CREATE TABLE transactions (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              amount REAL NOT NULL,
              merchant_name TEXT NOT NULL,
              category TEXT NOT NULL,
              type TEXT NOT NULL,
              date TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE budgets (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              category TEXT NOT NULL,
              amount REAL NOT NULL,
              month TEXT NOT NULL,
              spent REAL DEFAULT 0,
              created_at TEXT NOT NULL,
              updated_at TEXT NOT NULL
            )
          ''');
        },
      );

      await DatabaseHelper.migrateParityV24(db);
      // Re-running migration must remain idempotent
      await DatabaseHelper.migrateParityV24(db);

      final txCols = (await db.rawQuery('PRAGMA table_info(transactions)'))
          .map((r) => r['name'])
          .toSet();
      expect(
        txCols,
        containsAll([
          'receipt_path',
          'transfer_pair_id',
          'transfer_from_bank',
          'transfer_to_bank',
          'reimbursement_status',
          'group_id',
          'excluded_from_analytics',
        ]),
      );

      final budgetCols = (await db.rawQuery('PRAGMA table_info(budgets)'))
          .map((r) => r['name'])
          .toSet();
      expect(
        budgetCols,
        containsAll([
          'cycle_type',
          'repeat_anchor',
          'rollover_enabled',
          'rollover_since',
        ]),
      );

      final tables = (await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      )).map((r) => r['name']).toSet();
      expect(
        tables,
        containsAll([
          'sms_templates',
          'loans',
          'loan_payments',
          'transaction_groups',
          'challenges',
          'card_statement_payments',
        ]),
      );
      await db.close();
    });
  });

  group('TaughtSmsService (Teach DhanPath)', () {
    test('builds generalized pattern matching future SMS variations', () async {
      const sender = 'AD-METROBK-S';
      const body =
          'Alert: Rs 499.00 debited from card **1234 at BLUE_TOKAI on 08-12-26 Avl 9500';
      final tokens = TaughtSmsService.tokenize(body);
      final amtIdx = tokens.indexWhere((t) => t.text == '499.00');
      final accIdx = tokens.indexWhere((t) => t.text == '**1234');
      final merchIdx = tokens.indexWhere((t) => t.text == 'BLUE_TOKAI');

      final generated = TaughtSmsService.buildTemplateFromTokens(
        body: body,
        sender: sender,
        templateName: 'Metro Bank',
        amountTokenIndex: amtIdx,
        merchantStartIndex: merchIdx,
        merchantEndIndex: merchIdx,
        accountTokenIndex: accIdx,
        transactionType: TransactionType.expense,
        category: 'Food & Dining',
      );

      expect(generated.previewMatch, isNotNull);
      expect(generated.previewMatch!.amount, 499.0);
      expect(generated.previewMatch!.merchant, 'BLUE_TOKAI');
      expect(generated.previewMatch!.accountLast4, '1234');

      // Tomorrow's SMS with different amount, merchant, date, and balance still parses
      const tomorrowSms =
          'Alert: Rs 1,250.50 debited from card **1234 at THIRD_WAVE on 09-12-26 Avl 8249.50';
      final futureMatch = generated.template.tryParse(
        tomorrowSms,
        sender,
        DateTime(2026, 12, 9).millisecondsSinceEpoch,
      );
      expect(futureMatch, isNotNull);
      expect(futureMatch!.amount, 1250.50);
      expect(futureMatch.merchant, 'THIRD_WAVE');
      expect(futureMatch.accountLast4, '1234');

      // OTPs remain blocked even if sender matches
      final otpMatch = generated.template.tryParse(
        'OTP 445566 for Rs 499.00 at BLUE_TOKAI',
        sender,
        DateTime(2026, 12, 9).millisecondsSinceEpoch,
      );
      expect(otpMatch, isNull);
    });

    test('saves template and imports matching pending unrecognized_sms', () async {
      final db = await DatabaseHelper.instance.database;
      await db.insert('unrecognized_sms', {
        'sender': 'VM-COOPBK-S',
        'body': 'Coop Alert Rs. 625.00 deducted a/c xx9012 for KISAN STORE',
        'reason': 'Unknown sender',
        'received_at': DateTime(2026, 12, 7, 10, 0).toIso8601String(),
        'is_processed': 0,
        'created_at': DateTime.now().toIso8601String(),
      });
      await db.insert('unrecognized_sms', {
        'sender': 'VM-COOPBK-S',
        'body': 'Coop Alert Rs. 310.00 deducted a/c xx9012 for MILK BOOTH',
        'reason': 'Unknown sender',
        'received_at': DateTime(2026, 12, 8, 10, 0).toIso8601String(),
        'is_processed': 0,
        'created_at': DateTime.now().toIso8601String(),
      });

      const sample = 'Coop Alert Rs. 625.00 deducted a/c xx9012 for KISAN STORE';
      final tokens = TaughtSmsService.tokenize(sample);
      final gen = TaughtSmsService.buildTemplateFromTokens(
        body: sample,
        sender: 'VM-COOPBK-S',
        templateName: 'Coop Bank',
        amountTokenIndex: tokens.indexWhere((t) => t.text == '625.00'),
        merchantStartIndex: tokens.indexWhere((t) => t.text == 'KISAN'),
        merchantEndIndex: tokens.indexWhere((t) => t.text == 'STORE'),
        accountTokenIndex: tokens.indexWhere((t) => t.text == 'xx9012'),
        category: 'Groceries',
      );

      final service = TaughtSmsService();
      final id = await service.saveTemplate(gen.template);
      final saved = gen.template.copyWith(id: id);
      final importedCount = await service.applyTemplateToPendingUnrecognizedSms(
        saved,
      );

      expect(importedCount, 2);
      final txns = await DatabaseHelper.instance.readAllTransactions();
      expect(txns, hasLength(2));
      expect(txns.every((t) => t.category == 'Groceries'), isTrue);

      final remainingUnrec = await db.query(
        'unrecognized_sms',
        where: 'is_processed = 0',
      );
      expect(remainingUnrec, isEmpty);
    });
  });

  group('Notification Quick Actions', () {
    test('Exclude marks excluded_from_analytics without deleting', () async {
      final db = await DatabaseHelper.instance.database;
      final id = await DatabaseHelper.instance.create(
        Transaction(
          amount: 500,
          merchantName: 'Internal Sweep',
          category: 'Transfers',
          type: TransactionType.expense,
          date: DateTime(2026, 12, 8),
        ),
      );

      final handled = await handleNotificationActionResponse(
        actionId: NotificationActionIds.excludeTxn,
        payload: 'txn:$id',
      );
      expect(handled, isTrue);

      final row = (await db.query(
        'transactions',
        where: 'id = ?',
        whereArgs: [id],
      )).first;
      expect(row['excluded_from_analytics'], 1);
      expect(row['is_deleted'], 0);
    });

    test('Not an Expense soft-deletes transaction', () async {
      final db = await DatabaseHelper.instance.database;
      final id = await DatabaseHelper.instance.create(
        Transaction(
          amount: 199,
          merchantName: 'Promo Banner',
          category: 'Uncategorized',
          type: TransactionType.expense,
          date: DateTime(2026, 12, 8),
        ),
      );

      final handled = await handleNotificationActionResponse(
        actionId: NotificationActionIds.notExpense,
        payload: 'txn:$id',
      );
      expect(handled, isTrue);

      final row = (await db.query(
        'transactions',
        where: 'id = ?',
        whereArgs: [id],
      )).first;
      expect(row['is_deleted'], 1);
      expect(row['excluded_from_analytics'], 1);
    });
  });
}
