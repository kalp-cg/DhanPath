import 'dart:ffi' hide Size;
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/open.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;
import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/providers/transaction_provider.dart';
import 'package:dhanpath/screens/add_rule_screen.dart';
import 'package:dhanpath/screens/rules_screen.dart';
import 'package:dhanpath/screens/transaction_detail_screen.dart';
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
    tempDir = await Directory.systemTemp.createTemp('dhanpath_rules_ui_test_');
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

  Future<void> flushAsync(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
  }

  Widget wrapScreen(
    Widget child, {
    Size size = const Size(412, 915),
    double scale = 1.0,
  }) {
    return MediaQuery(
      data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
      child: MaterialApp(home: child),
    );
  }

  testWidgets('RulesScreen seeds starter templates, previews dry-run, and applies to past', (tester) async {
    final dbHelper = DatabaseHelper.instance;
    final ruleService = RuleService(dbContext: dbHelper);
    final batchService = RuleBatchService(dbHelper: dbHelper, ruleService: ruleService);

    await tester.runAsync(() async {
      await dbHelper.create(
        Transaction(
          amount: 140,
          merchantName: 'CHAI POINT',
          category: 'Uncategorized',
          type: TransactionType.expense,
          date: DateTime(2026, 11, 22, 17, 30),
        ),
      );
      await ruleService.addRule(
        Rule(
          name: 'Chai Rule',
          priority: 30,
          conditions: [
            RuleCondition(
              field: RuleField.merchant,
              operator: RuleOperator.contains,
              value: 'CHAI',
            ),
          ],
          actions: [
            RuleAction(
              field: RuleField.category,
              actionType: RuleActionType.set,
              value: 'Food & Dining',
            ),
          ],
        ),
      );
    });

    await tester.pumpWidget(
      wrapScreen(
        RulesScreen(
          ruleService: ruleService,
          batchService: batchService,
          dbHelper: dbHelper,
        ),
      ),
    );
    await flushAsync(tester);

    expect(find.text('Chai Rule'), findsOneWidget);
    expect(find.text('Block OTP Alerts'), findsOneWidget);

    await tester.tap(find.text('PREVIEW & APPLY').first);
    await flushAsync(tester);

    expect(find.textContaining('CHAI POINT'), findsOneWidget);
    expect(find.textContaining('Uncategorized -> Food & Dining'), findsOneWidget);

    await tester.tap(find.text('APPLY TO ALL MATCHING'));
    await flushAsync(tester);

    expect(find.text('BATCH COMPLETE'), findsOneWidget);
    // Dismissing the barrier without tapping DONE must still refresh rules & counts
    await tester.tapAt(const Offset(10, 10));
    await flushAsync(tester);

    late List<Transaction> updated;
    await tester.runAsync(() async {
      updated = await dbHelper.readAllTransactions();
    });
    expect(updated.single.category, 'Food & Dining');
    expect(find.textContaining('Used 1 time'), findsOneWidget);
  });

  testWidgets('AddRuleScreen supports presets, AND/OR conditions, and saving', (tester) async {
    final dbHelper = DatabaseHelper.instance;
    final ruleService = RuleService(dbContext: dbHelper);

    await tester.pumpWidget(
      wrapScreen(AddRuleScreen(ruleService: ruleService, dbHelper: dbHelper)),
    );
    await flushAsync(tester);

    await tester.ensureVisible(find.text('Small Food Spends (< ₹200)'));
    await tester.tap(find.text('Small Food Spends (< ₹200)'));
    await tester.pump();

    expect(
      find.textContaining('WHEN: Amount < "200" AND Type is "Expense"'),
      findsOneWidget,
    );

    await tester.ensureVisible(find.text('OR').first);
    await tester.tap(find.text('OR').first);
    await tester.pump();
    expect(
      find.textContaining('WHEN: Amount < "200" OR Type is "Expense"'),
      findsOneWidget,
    );

    await tester.tap(find.text('SAVE RULE'));
    await flushAsync(tester);

    late List<Rule> savedRules;
    await tester.runAsync(() async {
      savedRules = await ruleService.getRules();
    });
    expect(
      savedRules.any((r) => r.name == 'Small Food Spends (< ₹200)'),
      isTrue,
    );
  });

  testWidgets('TransactionDetailScreen displays and manages transaction tags', (tester) async {
    final dbHelper = DatabaseHelper.instance;
    final txn = Transaction(
      amount: 750,
      merchantName: 'Cloud Infra',
      category: 'Business',
      type: TransactionType.expense,
      date: DateTime(2026, 12, 8, 15, 0),
    );
    late int id;
    await tester.runAsync(() async {
      id = await dbHelper.create(txn);
      await dbHelper.ensureAndApplyTagChanges(id, add: ['Tax Deductible']);
    });

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => TransactionProvider(),
        child: wrapScreen(
          TransactionDetailScreen(transaction: txn.copyWith(id: id)),
        ),
      ),
    );
    await flushAsync(tester);

    expect(find.text('TAGS'), findsOneWidget);
    expect(find.text('Tax Deductible'), findsOneWidget);

    await tester.ensureVisible(find.text('+ MANAGE'));
    await tester.tap(find.text('+ MANAGE'));
    await flushAsync(tester);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('MANAGE TAGS'), findsOneWidget);

    // Regression: adding a custom tag & dismissing bottom sheet must not dispose controller prematurely
    await tester.enterText(find.byType(TextField).last, 'OfficeTravel');
    await tester.tap(find.text('ADD'));
    await flushAsync(tester);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    expect(find.text('OfficeTravel'), findsOneWidget);
  });

  testWidgets('AddRuleScreen switching Action Type to Append switches field cleanly & removes safely', (tester) async {
    final dbHelper = DatabaseHelper.instance;
    final ruleService = RuleService(dbContext: dbHelper);

    await tester.pumpWidget(
      wrapScreen(AddRuleScreen(ruleService: ruleService, dbHelper: dbHelper)),
    );
    await flushAsync(tester);

    // Switch default Set Action Type to Append -> field switches from Category to Merchant
    await tester.ensureVisible(find.text('Set'));
    await tester.tap(find.text('Set'));
    await flushAsync(tester);
    await tester.tap(find.text('Append').last);
    await flushAsync(tester);

    expect(find.textContaining('Append "" to Merchant'), findsOneWidget);

    // Apply a preset (disposes old controllers safely post-frame) and submit
    await tester.ensureVisible(find.text('Block OTP Messages'));
    await tester.tap(find.text('Block OTP Messages'));
    await flushAsync(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AddRuleScreen renders cleanly at 320dp with 1.3x text scaling', (tester) async {
    final dbHelper = DatabaseHelper.instance;
    final ruleService = RuleService(dbContext: dbHelper);

    await tester.pumpWidget(
      wrapScreen(
        AddRuleScreen(ruleService: ruleService, dbHelper: dbHelper),
        size: const Size(320, 720),
        scale: 1.3,
      ),
    );
    await flushAsync(tester);
    expect(tester.takeException(), isNull);
  });
}
