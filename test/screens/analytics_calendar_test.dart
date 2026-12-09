import 'dart:ffi' hide Size;
import 'dart:io';

import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/providers/transaction_provider.dart';
import 'package:dhanpath/screens/home_screen.dart';
import 'package:dhanpath/screens/pdf_upload_screen.dart';
import 'package:dhanpath/screens/reports_screen.dart';
import 'package:dhanpath/screens/share_summary_screen.dart';
import 'package:dhanpath/screens/spending_calendar_screen.dart';
import 'package:dhanpath/screens/transactions_screen.dart';
import 'package:dhanpath/services/amount_privacy_service.dart';
import 'package:dhanpath/services/database_helper.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;
import 'package:sqlite3/open.dart';

void main() {
  late Directory tempDir;

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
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
    await AmountPrivacyService.instance.setHidden(false);
    tempDir = await Directory.systemTemp.createTemp('dhanpath_m4_ui_test_');
    await databaseFactory.setDatabasesPath(tempDir.path);
    await DatabaseHelper.instance.close();
    final db = await DatabaseHelper.instance.database;

    final now = DateTime.now();
    await DatabaseHelper.instance.create(
      Transaction(
        amount: 349.0,
        merchantName: 'Swiggy',
        category: 'Food',
        type: TransactionType.expense,
        date: now,
        bankName: 'HDFC Bank',
      ),
    );
    await db.insert('accounts', {
      'bank_name': 'HDFC Bank',
      'account_number': '1234',
      'account_type': 'Savings',
      'current_balance': 50000.0,
      'is_active': 1,
    });
  });

  tearDown(() async {
    await DatabaseHelper.instance.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Widget wrapCompact(Widget child, {TransactionProvider? provider}) {
    final txnProvider = provider ?? TransactionProvider();
    return ChangeNotifierProvider<TransactionProvider>.value(
      value: txnProvider,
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
  }

  testWidgets('SpendingCalendarScreen and ReportsScreen render cleanly at 320dp 1.3x', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final txnProvider = TransactionProvider();
    await txnProvider.loadTransactions();

    await tester.pumpWidget(
      wrapCompact(const SpendingCalendarScreen(), provider: txnProvider),
    );
    await tester.pumpAndSettle();
    expect(find.text('Spending Calendar'), findsOneWidget);

    await tester.pumpWidget(
      wrapCompact(const ReportsScreen(), provider: txnProvider),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('EMERGENCY RUNWAY'), findsOneWidget);
  });

  testWidgets('Reports period picker switches to last month at 320dp 1.3x', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final txnProvider = TransactionProvider();
    await txnProvider.loadTransactions();
    await tester.pumpWidget(
      wrapCompact(const ReportsScreen(), provider: txnProvider),
    );
    await tester.pumpAndSettle();
    expect(find.text('SPENT · THIS MONTH'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel(RegExp('Report period')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Last month'));
    await tester.pumpAndSettle();
    expect(find.textContaining('SPENT · '), findsOneWidget);
    expect(find.text('SPENT · THIS MONTH'), findsNothing);
    // Today's ₹349 is outside last month.
    expect(find.text('NO SPEND'), findsOneWidget);
  });

  testWidgets('ShareSummaryScreen hides amounts until asked at 320dp 1.3x', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      wrapCompact(
        const ShareSummaryScreen(
          periodLabel: 'THIS MONTH',
          prevLabel: 'NOV',
          totalSpent: 12400,
          prevSpent: 15500,
          expenseCount: 42,
          topCategories: [
            MapEntry('Food & Dining', 6200),
            MapEntry('Transportation', 3100),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('42 expenses'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('20% LESS THAN NOV'), findsOneWidget);
    expect(find.textContaining('12,400'), findsNothing);

    await tester.ensureVisible(find.byType(Switch).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(find.text('₹12,400'), findsOneWidget);
    // Let the logo's font load finish its relayout before teardown.
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    await tester.pumpAndSettle();
  });

  testWidgets('PdfUploadScreen renders Khadi statement importer at 320dp 1.3x', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrapCompact(const PdfUploadScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Import Statement'), findsOneWidget);
  });

  testWidgets('TransactionsScreen bulk selection toolbar toggles on long-press without overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final txnProvider = TransactionProvider();
    await txnProvider.loadTransactions();

    await tester.pumpWidget(
      wrapCompact(const TransactionsScreen(), provider: txnProvider),
    );
    await tester.pumpAndSettle();

    expect(find.text('Swiggy'), findsOneWidget);
    await tester.longPress(find.text('Swiggy'));
    await tester.pumpAndSettle();

    expect(find.text('1 SELECTED'), findsOneWidget);
    expect(find.text('EXCLUDE'), findsOneWidget);
  });

  testWidgets('HomeScreen toggles privacy masking and opens Customize Home sheet at 320dp 1.3x', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final txnProvider = TransactionProvider();
    await txnProvider.loadTransactions();

    await tester.pumpWidget(
      wrapCompact(const HomeScreen(), provider: txnProvider),
    );
    await tester.pump(const Duration(milliseconds: 250));
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.visibility_outlined));
    await tester.pumpAndSettle();
    expect(find.textContaining('₹••••'), findsWidgets);

    await tester.tap(find.byIcon(Icons.tune_outlined));
    await tester.pumpAndSettle();
    expect(find.text('CUSTOMIZE HOME'), findsOneWidget);

    Navigator.of(tester.element(find.text('CUSTOMIZE HOME'))).pop();
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    await tester.pumpAndSettle();
  });
}
