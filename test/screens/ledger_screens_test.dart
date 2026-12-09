import 'dart:ffi' hide Size;
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/open.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;
import 'package:dhanpath/models/account_model.dart';
import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/screens/account_detail_screen.dart';
import 'package:dhanpath/screens/credit_cards_screen.dart';
import 'package:dhanpath/screens/emi_tracker_screen.dart';
import 'package:dhanpath/screens/loans_screen.dart';
import 'package:dhanpath/screens/manage_accounts_screen.dart';
import 'package:dhanpath/screens/trips_screen.dart';
import 'package:dhanpath/services/database_helper.dart';
import 'package:dhanpath/services/smart_ledger_service.dart';

Future<void> flushAsync(WidgetTester tester) async {
  await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 120)));
  await tester.pump();
}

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
    tempDir = await Directory.systemTemp.createTemp('dhanpath_ledger_ui_test_');
    await databaseFactory.setDatabasesPath(tempDir.path);
    await DatabaseHelper.instance.close();
  });

  tearDown(() async {
    await DatabaseHelper.instance.close();
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  Widget wrapCompact(Widget child) {
    return MaterialApp(
      builder: (context, inner) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: const TextScaler.linear(1.3)),
        child: inner!,
      ),
      home: child,
    );
  }

  testWidgets('ManageAccounts & AccountDetail render cleanly at 320dp 1.3x', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late Account acc;
    await tester.runAsync(() async {
      final id = await DatabaseHelper.instance.createAccount({
        'bank_name': 'HDFC Bank',
        'account_number': '1234',
        'account_type': 'Savings',
        'current_balance': 24000.0,
        'is_active': 1,
      });
      acc = Account(
        id: id,
        bankName: 'HDFC Bank',
        accountNumber: '1234',
        accountType: 'Savings',
        currentBalance: 24000.0,
      );
      await DatabaseHelper.instance.create(
        Transaction(
          amount: 500,
          merchantName: 'Swiggy',
          category: 'Food & Dining',
          type: TransactionType.expense,
          date: DateTime(2026, 12, 8),
          bankName: 'HDFC Bank',
          accountNumber: '1234',
          balance: 24000.0,
        ),
      );
    });

    await tester.pumpWidget(wrapCompact(const ManageAccountsScreen()));
    await flushAsync(tester);
    expect(find.text('Manage Accounts'), findsOneWidget);
    expect(find.text('HDFC Bank'), findsOneWidget);

    await tester.pumpWidget(wrapCompact(AccountDetailScreen(account: acc)));
    await flushAsync(tester);
    expect(find.text('BALANCE RECONCILIATION · IN SYNC'), findsOneWidget);
  });

  testWidgets('CreditCards, EMI, Loans & Trips render cleanly at 320dp 1.3x', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.runAsync(() async {
      final ledger = SmartLedgerService();
      await ledger.saveCreditCard(
        cardName: 'OneCard Metal',
        bankName: 'OneCard',
        last4: '9081',
        creditLimit: 100000,
        dueDate: '5th',
      );
      await ledger.saveLoan(
        personName: 'Amit',
        direction: 'LENT',
        principalAmount: 1500,
      );
      await ledger.saveTransactionGroup(
        TransactionGroup(
          name: 'Mumbai Trip',
          startDate: DateTime(2026, 12, 1),
          endDate: DateTime(2026, 12, 3),
        ),
      );
    });

    await tester.pumpWidget(wrapCompact(const CreditCardsScreen()));
    await flushAsync(tester);
    expect(find.text('OneCard Metal (XX9081)'), findsOneWidget);

    await tester.pumpWidget(wrapCompact(const EmiTrackerScreen()));
    await flushAsync(tester);
    expect(find.text('No active EMIs tracked'), findsOneWidget);

    await tester.pumpWidget(wrapCompact(const LoansScreen()));
    await flushAsync(tester);
    expect(find.text('Amit'), findsOneWidget);

    await tester.pumpWidget(wrapCompact(const TripsScreen()));
    await flushAsync(tester);
    expect(find.text('Mumbai Trip'), findsOneWidget);
  });
}
