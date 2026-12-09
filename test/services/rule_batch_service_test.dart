import 'dart:ffi';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/open.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;
import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/services/database_helper.dart';
import 'package:dhanpath/services/rule_batch_service.dart';
import 'package:dhanpath/services/rule_service.dart';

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
    tempDir = await Directory.systemTemp.createTemp('dhanpath_rule_batch_test_');
    await databaseFactory.setDatabasesPath(tempDir.path);
    await DatabaseHelper.instance.close();
    RuleService().invalidateCache();
  });

  tearDown(() async {
    await DatabaseHelper.instance.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('Schema v23 migration', () {
    test('upgrades legacy v22 rules table idempotently', () async {
      final db = await databaseFactoryFfiNoIsolate.openDatabase(
        inMemoryDatabasePath,
      );
      await db.execute('''
        CREATE TABLE rules (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          priority INTEGER DEFAULT 0,
          enabled INTEGER DEFAULT 1,
          conditions TEXT NOT NULL,
          actions TEXT NOT NULL,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL
        )
      ''');
      await db.execute('''
        CREATE TABLE expense_tags (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL UNIQUE,
          color TEXT NOT NULL,
          icon TEXT,
          is_tax_deductible INTEGER DEFAULT 0,
          is_business_expense INTEGER DEFAULT 0,
          created_at TEXT NOT NULL
        )
      ''');

      await DatabaseHelper.migrateRulesV23(db);
      await DatabaseHelper.migrateRulesV23(db); // idempotent second pass

      final cols = (await db.rawQuery('PRAGMA table_info(rules)'))
          .map((c) => c['name'])
          .toSet();
      expect(cols.contains('description'), isTrue);
      expect(cols.contains('is_system_template'), isTrue);

      final appTable = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='rule_applications'",
      );
      expect(appTable, isNotEmpty);

      final tags = await db.query('expense_tags');
      expect(tags.length, greaterThanOrEqualTo(3));
      await db.close();
    });
  });

  group('RuleBatchService dry-run, apply & audit history', () {
    test('previewRule returns accurate dry-run counts without mutating DB', () async {
      final dbHelper = DatabaseHelper.instance;
      final ruleService = RuleService(dbContext: dbHelper);
      final batchService = RuleBatchService(
        dbHelper: dbHelper,
        ruleService: ruleService,
      );

      final t1 = await dbHelper.create(
        Transaction(
          amount: 120,
          merchantName: 'SWIGGY INSTAMART',
          category: 'Uncategorized',
          type: TransactionType.expense,
          date: DateTime(2026, 11, 20, 12, 0),
        ),
      );
      await dbHelper.create(
        Transaction(
          amount: 250,
          merchantName: 'SWIGGY',
          category: 'Food & Dining',
          type: TransactionType.expense,
          date: DateTime(2026, 11, 20, 20, 0),
        ),
      );
      await dbHelper.create(
        Transaction(
          amount: 99,
          merchantName: 'OTHER SHOP',
          category: 'Shopping',
          type: TransactionType.expense,
          date: DateTime(2026, 11, 20, 16, 0),
        ),
      );

      // Attach 'Weekend' already on t1 so preview reports only the new '+Quick' tag
      await dbHelper.ensureAndApplyTagChanges(t1, add: ['Weekend']);

      final ruleId = await ruleService.addRule(
        Rule(
          name: 'Swiggy Groceries & Tag',
          priority: 10,
          conditions: [
            RuleCondition(
              field: RuleField.merchant,
              operator: RuleOperator.contains,
              value: 'SWIGGY',
            ),
          ],
          actions: [
            RuleAction(
              field: RuleField.category,
              actionType: RuleActionType.set,
              value: 'Groceries',
            ),
            RuleAction(
              field: RuleField.tags,
              actionType: RuleActionType.addTag,
              value: 'Weekend',
            ),
            RuleAction(
              field: RuleField.tags,
              actionType: RuleActionType.addTag,
              value: 'Quick',
            ),
          ],
        ),
      );
      final rule = (await ruleService.getRuleById(ruleId))!;

      final dry = await batchService.previewRule(rule);
      expect(dry.totalScanned, 3);
      expect(dry.totalMatched, 2);
      expect(dry.totalWouldUpdate, 2);
      expect(dry.totalWouldBlock, 0);
      expect(dry.samples.first.tagChanges, ['+Quick']);

      // Confirm DB remained completely unmutated
      final txnsBeforeApply = await dbHelper.readAllTransactions();
      expect(
        txnsBeforeApply.firstWhere((t) => t.id == t1).category,
        'Uncategorized',
      );
    });

    test('applyToPast handles onlyUncategorized, tags, BLOCK, split guard & rule_applications', () async {
      final dbHelper = DatabaseHelper.instance;
      final ruleService = RuleService(dbContext: dbHelper);
      final batchService = RuleBatchService(
        dbHelper: dbHelper,
        ruleService: ruleService,
      );

      final tUncat = await dbHelper.create(
        Transaction(
          amount: 150,
          merchantName: 'BLINKIT',
          category: 'Uncategorized',
          type: TransactionType.expense,
          date: DateTime(2026, 11, 21, 10, 0),
        ),
      );
      final tAlready = await dbHelper.create(
        Transaction(
          amount: 220,
          merchantName: 'BLINKIT',
          category: 'Food & Dining',
          type: TransactionType.expense,
          date: DateTime(2026, 11, 21, 11, 0),
        ),
      );
      final tSplit = await dbHelper.create(
        Transaction(
          amount: 600,
          merchantName: 'SELF TRANSFER',
          category: 'Uncategorized',
          type: TransactionType.expense,
          date: DateTime(2026, 11, 21, 13, 0),
        ),
      );
      // Link a split bill to tSplit -> its type must NOT flip away from expense
      await dbHelper.insertSplitBill({
        'bill_name': 'Dinner',
        'total_amount': 600.0,
        'transaction_id': tSplit,
        'bill_date': DateTime(2026, 11, 21).toIso8601String(),
        'is_paid_by_me': 1,
        'status': 'pending',
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      });
      final tOtp = await dbHelper.create(
        Transaction(
          amount: 5000,
          merchantName: 'HDFC OTP ALERT',
          category: 'Uncategorized',
          type: TransactionType.expense,
          date: DateTime(2026, 11, 21, 14, 0),
          smsBody: 'Your OTP is 884411 to transfer Rs 5000',
        ),
      );

      final groceryRuleId = await ruleService.addRule(
        Rule(
          name: 'Blinkit to Groceries',
          priority: 10,
          conditions: [
            RuleCondition(
              field: RuleField.merchant,
              operator: RuleOperator.contains,
              value: 'BLINKIT',
            ),
          ],
          actions: [
            RuleAction(
              field: RuleField.category,
              actionType: RuleActionType.set,
              value: 'Groceries',
            ),
            RuleAction(
              field: RuleField.tags,
              actionType: RuleActionType.addTag,
              value: 'Essentials',
            ),
          ],
        ),
      );
      final groceryRule = (await ruleService.getRuleById(groceryRuleId))!;

      // Uncategorized-only apply leaves tAlready untouched
      final resUncat = await batchService.applyToPast(
        rule: groceryRule,
        onlyUncategorized: true,
      );
      expect(resUncat.totalUpdated, 1);

      var all = await dbHelper.readAllTransactions();
      expect(all.firstWhere((t) => t.id == tUncat).category, 'Groceries');
      expect(all.firstWhere((t) => t.id == tAlready).category, 'Food & Dining');

      final tagsOnUncat = await dbHelper.getTagNamesForTransactions([tUncat]);
      expect(tagsOnUncat[tUncat], ['Essentials']);

      final counts = await dbHelper.getRuleApplicationCounts();
      expect(counts[groceryRuleId], 1);

      // Split-protected transfer rule cannot change split expense's type
      final transferRuleId = await ruleService.addRule(
        Rule(
          name: 'Self as Transfer',
          priority: 10,
          conditions: [
            RuleCondition(
              field: RuleField.merchant,
              operator: RuleOperator.contains,
              value: 'SELF TRANSFER',
            ),
          ],
          actions: [RuleAction(type: 'mark_as_transfer')],
        ),
      );
      await batchService.applyToPast(
        rule: (await ruleService.getRuleById(transferRuleId))!,
      );
      all = await dbHelper.readAllTransactions();
      expect(all.firstWhere((t) => t.id == tSplit).type, TransactionType.expense);

      // Block rule soft-deletes OTP row
      final blockRuleId = await ruleService.addRule(
        Rule(
          name: 'Block OTP',
          priority: 20,
          conditions: [
            RuleCondition(
              field: RuleField.smsText,
              operator: RuleOperator.contains,
              value: 'OTP',
            ),
          ],
          actions: [RuleAction(type: 'block')],
        ),
      );
      final blockRes = await batchService.applyToPast(
        rule: (await ruleService.getRuleById(blockRuleId))!,
      );
      expect(blockRes.totalDeleted, 1);
      all = await dbHelper.readAllTransactions();
      expect(all.firstWhere((t) => t.id == tOtp).isDeleted, isTrue);

      // Deleting a rule clears its audit history
      await ruleService.deleteRule(groceryRuleId);
      final countsAfterDelete = await dbHelper.getRuleApplicationCounts();
      expect(countsAfterDelete.containsKey(groceryRuleId), isFalse);
    });

    test('seeds starter templates once, resets safely, and imports/exports JSON', () async {
      final dbHelper = DatabaseHelper.instance;
      final ruleService = RuleService(dbContext: dbHelper);

      await ruleService.addRule(
        Rule(
          name: 'My Custom Rule',
          priority: 12,
          conditions: [
            RuleCondition(field: RuleField.merchant, operator: RuleOperator.contains, value: 'Uber'),
          ],
          actions: [
            RuleAction(field: RuleField.category, actionType: RuleActionType.set, value: 'Transportation'),
          ],
        ),
      );

      await ruleService.ensureStarterTemplatesSeeded();
      await ruleService.ensureStarterTemplatesSeeded(); // no-op second call
      final rulesAfterSeed = await ruleService.getRules();
      expect(rulesAfterSeed.any((r) => r.isSystemTemplate), isTrue);
      expect(rulesAfterSeed.any((r) => r.name == 'My Custom Rule'), isTrue);

      final exported = await ruleService.exportRulesJson();
      expect(exported.contains('My Custom Rule'), isTrue);

      // Re-importing same file skips existing rule by name cleanly
      final dupImport = await ruleService.importRulesJson(exported);
      expect(dupImport.importedCount, 0);
      expect(dupImport.skippedExistingCount, 1);

      await ruleService.resetStarterTemplates();
      final afterReset = await ruleService.getRules();
      expect(afterReset.any((r) => r.name == 'My Custom Rule'), isTrue);

      // Verify resetStarterTemplates also cleans rule_applications referencing old templates
      final tpl = afterReset.firstWhere((r) => r.isSystemTemplate);
      final txId = await dbHelper.create(
        Transaction(
          amount: 100,
          merchantName: 'OTP Msg',
          category: 'Uncategorized',
          type: TransactionType.expense,
          date: DateTime(2026, 11, 22),
        ),
      );
      await dbHelper.insertRuleApplications([
        RuleApplicationRecord(
          ruleId: tpl.id!,
          ruleName: tpl.name,
          transactionId: txId,
          fieldsModified: const [],
        ).toMap(),
      ]);
      expect(await dbHelper.getRuleApplications(ruleId: tpl.id), hasLength(1));
      await ruleService.resetStarterTemplates();
      final orphanedCount = await dbHelper.getRuleApplicationCounts();
      expect(orphanedCount.containsKey(tpl.id), isFalse);
    });
  });
}
