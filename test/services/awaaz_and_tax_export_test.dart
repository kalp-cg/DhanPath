import 'dart:ffi' hide Size;
import 'dart:io';

import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/providers/transaction_provider.dart';
import 'package:dhanpath/screens/add_transaction_screen.dart';
import 'package:dhanpath/screens/tax_export_screen.dart';
import 'package:dhanpath/services/awaaz/awaaz_engine.dart';
import 'package:dhanpath/services/awaaz/awaaz_intent.dart';
import 'package:dhanpath/services/awaaz/awaaz_language.dart';
import 'package:dhanpath/services/budget_service.dart';
import 'package:dhanpath/services/daily_audit_engine.dart';
import 'package:dhanpath/services/database_helper.dart';
import 'package:dhanpath/services/export_service.dart';
import 'package:dhanpath/services/smart_ledger_service.dart';
import 'package:dhanpath/services/user_preferences_service.dart';
import 'package:dhanpath/utils/financial_year.dart';
import 'package:flutter/material.dart';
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
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('dhanpath_m5_awaaz_tax_');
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

  test('DeepLinkAddData parses dhanpath://add URLs and rejects unrelated URLs', () {
    final parsed = DeepLinkAddData.tryParse(
      'dhanpath://add?amount=150.50&merchant=Chai%20Tapri&category=Food&type=expense&bank=Cash&note=Quick',
    );
    expect(parsed, isNotNull);
    expect(parsed!.amount, 150.5);
    expect(parsed.merchant, 'Chai Tapri');
    expect(parsed.category, 'Food');
    expect(parsed.type, TransactionType.expense);
    expect(parsed.bank, 'Cash');
    expect(parsed.description, 'Quick');

    expect(DeepLinkAddData.tryParse('https://example.com/add'), isNull);
    expect(DeepLinkAddData.tryParse(''), isNull);
  });

  test('AwaazEngine & DailyAuditEngine answer Safe-to-Spend, Loans/Udhaar, and Card Bills accurately', () {
    final now = DateTime(2026, 12, 10);
    final ledger = AwaazLedger(
      transactions: const [],
      now: now,
      safeToSpend: 14500,
      safeAccountsConfigured: true,
      receivableLoans: 2500,
      payableLoans: 1000,
      activeLoanCount: 2,
      cardDuesTotal: 3800,
      activeCardCount: 1,
    );

    final enSafe = AwaazEngine.respond(
      lang: AwaazLanguage.english,
      heard: 'How much is safe to spend',
      pending: const [],
      ledger: ledger,
    );
    expect(enSafe.say, contains('14500'));

    final hiLoan = AwaazEngine.respond(
      lang: AwaazLanguage.hindi,
      heard: 'मेरा उधार बताओ',
      pending: const [],
      ledger: ledger,
    );
    expect(hiLoan.say, contains('2500'));
    expect(hiLoan.say, contains('1000'));

    final enCard = AwaazEngine.respond(
      lang: AwaazLanguage.english,
      heard: 'credit card bill due',
      pending: const [],
      ledger: ledger,
    );
    expect(enCard.say, contains('3800'));

    final auditReply = DailyAuditEngine.answerAdvisorQuery(
      'safe to spend',
      transactions: const [],
      currentMonthExpenses: 0,
      lastMonthExpenses: 0,
      dailyBudgetLeft: null,
      symbol: '₹',
      safeToSpend: const SafeToSpendSnapshot(
        liquidTotal: 20000,
        unpaidCardDues: 3500,
        upcomingBills: 2000,
        safeToSpend: 14500,
        hasConfiguredAccounts: true,
      ),
      loans: const [
        LoanRecord(
          personName: 'Ramesh',
          direction: 'LENT',
          principalAmount: 2500,
        ),
      ],
      creditCards: const [
        CreditCardSummary(
          cardName: 'HDFC Millennia',
          bankName: 'HDFC',
          last4: '1122',
          creditLimit: 100000,
          availableCredit: 96200,
          cycleSpend: 3800,
          statementAmount: 3800,
          paidAmount: 0,
          outstandingDue: 3800,
        ),
      ],
    );
    expect(auditReply, contains('14500'));
  });

  test('AwaazEngine & DailyAuditEngine exclude transfers and excludedFromAnalytics entries', () {
    final now = DateTime(2026, 12, 10, 21, 0);
    final txns = [
      Transaction(
        amount: 250,
        merchantName: 'Ramesh',
        category: 'Food & Dining',
        type: TransactionType.expense,
        date: DateTime(2026, 12, 10, 12),
      ),
      Transaction(
        amount: 50000,
        merchantName: 'Ramesh',
        category: 'Transfer',
        type: TransactionType.transfer,
        transferPairId: 77,
        date: DateTime(2026, 12, 10, 13),
      ),
      Transaction(
        amount: 25000,
        merchantName: 'Ramesh',
        category: 'Transfer',
        type: TransactionType.expense,
        transferPairId: 78,
        date: DateTime(2026, 12, 10, 13, 30),
      ),
      Transaction(
        amount: 9999,
        merchantName: 'Swiggy',
        category: 'Food & Dining',
        type: TransactionType.expense,
        excludedFromAnalytics: true,
        date: DateTime(2026, 12, 10, 14),
      ),
    ];

    final ledger = AwaazLedger(transactions: txns, now: now);
    expect(ledger.spentIn(AwaazPeriod.today, null), 250.0);

    final summaryTurn = AwaazEngine.respond(
      lang: AwaazLanguage.english,
      heard: 'today summary',
      pending: const [],
      ledger: ledger,
    );
    expect(summaryTurn.say, contains('250'));
    expect(summaryTurn.say, isNot(contains('50000')));
    expect(summaryTurn.say, isNot(contains('25000')));

    final spentTurn = AwaazEngine.respond(
      lang: AwaazLanguage.english,
      heard: 'how much spent today',
      pending: const [],
      ledger: ledger,
    );
    expect(spentTurn.say, contains('250'));
    expect(spentTurn.say, isNot(contains('50000')));

    final personTurn = AwaazEngine.respond(
      lang: AwaazLanguage.english,
      heard: 'Ramesh ka hisaab',
      pending: const [],
      ledger: ledger,
    );
    expect(personTurn.say, contains('250'));
    expect(personTurn.say, isNot(contains('50000')));
    expect(personTurn.say, isNot(contains('25000')));

    final auditGreeting = DailyAuditEngine.buildGreeting(
      transactions: txns,
      dailyBudgetLeft: null,
      symbol: '₹',
      now: now,
    );
    expect(auditGreeting, contains('1 expense today totaling ₹250'));
    final foodAudit = DailyAuditEngine.answerQuery(
      'food this month',
      transactions: txns,
      currentMonthExpenses: 250,
      lastMonthExpenses: 0,
      dailyBudgetLeft: null,
      symbol: '₹',
      now: now,
    );
    expect(foodAudit, contains('₹250'));
    expect(foodAudit, isNot(contains('9999')));
  });

  test('ExportService taxDeductibleOnly filters strictly by Tax/GST tags & excludes analytics exclusions', () async {
    final now = DateTime.now();
    final fy = financialYearFor(now);

    final id1 = await DatabaseHelper.instance.create(
      Transaction(
        amount: 1800,
        merchantName: 'Cloud Server GST',
        category: 'Bills & Utilities',
        type: TransactionType.expense,
        date: now,
      ),
    );
    await DatabaseHelper.instance.create(
      Transaction(
        amount: 350,
        merchantName: 'Movies',
        category: 'Entertainment',
        type: TransactionType.expense,
        date: now,
      ),
    );
    final excludedId = await DatabaseHelper.instance.create(
      Transaction(
        amount: 9999,
        merchantName: 'Excluded Transfer',
        category: 'Transfer',
        type: TransactionType.expense,
        date: now,
        excludedFromAnalytics: true,
      ),
    );

    final db = await DatabaseHelper.instance.database;
    final seeded = await db.query(
      'expense_tags',
      where: 'name = ?',
      whereArgs: ['Tax Deductible'],
      limit: 1,
    );
    final tagId = seeded.isNotEmpty
        ? (seeded.first['id'] as int)
        : await db.insert('expense_tags', {
            'name': 'Tax Deductible',
            'color': '#14532D',
            'is_tax_deductible': 1,
            'is_business_expense': 1,
            'created_at': now.toIso8601String(),
          });
    await DatabaseHelper.instance.addTagToTransaction(id1, tagId);
    await DatabaseHelper.instance.addTagToTransaction(excludedId, tagId);

    final exporter = ExportService();
    final allRes = await exporter.getFilteredTransactions(
      startDate: fy.startDate,
      endDate: fy.endDate,
      taxDeductibleOnly: false,
    );
    expect(allRes.transactions.length, 2);

    final taxRes = await exporter.getFilteredTransactions(
      startDate: fy.startDate,
      endDate: fy.endDate,
      taxDeductibleOnly: true,
    );
    expect(taxRes.transactions.length, 1);
    expect(taxRes.transactions.first.id, id1);
  });

  testWidgets('TaxExportScreen and prefilled AddTransactionScreen render cleanly at 320dp 1.3x', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final provider = TransactionProvider();
    await provider.loadTransactions();

    Widget wrap(Widget child) => ChangeNotifierProvider<TransactionProvider>.value(
      value: provider,
      child: MaterialApp(
        builder: (context, inner) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.3),
          ),
          child: inner!,
        ),
        home: child,
      ),
    );

    await tester.pumpWidget(wrap(const TaxExportScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Tax / GST Tagged Only'), findsOneWidget);
    await tester.tap(find.text('Tax / GST Tagged Only'));
    await tester.pumpAndSettle();

    await tester.pumpWidget(
      wrap(
        const AddTransactionScreen(
          initialAmount: 150,
          initialMerchant: 'Chai Tapri',
          initialCategory: 'Food & Dining',
          initialType: TransactionType.expense,
          initialBank: 'Cash',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('150'), findsOneWidget);
    expect(find.text('Chai Tapri'), findsOneWidget);
  });
}
