import 'dart:ffi' show DynamicLibrary;
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqlite3/open.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;
import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/providers/transaction_provider.dart';
import 'package:dhanpath/screens/split_bills_screen.dart';
import 'package:dhanpath/screens/transaction_detail_screen.dart';
import 'package:dhanpath/services/database_helper.dart';
import 'package:dhanpath/services/split_bill_service.dart';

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
    tempDir = await Directory.systemTemp.createTemp('dhanpath_split_ui_test_');
    await DatabaseHelper.instance.close();
    await databaseFactory.setDatabasesPath(tempDir.path);
  });

  tearDown(() async {
    await DatabaseHelper.instance.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<void> flushAsync(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
  }

  testWidgets('TransactionDetail -> SplitExpenseSheet -> SplitBillsScreen E2E flow', (
    tester,
  ) async {
    final txn = Transaction(
      amount: 400,
      merchantName: 'Chai & Snacks',
      category: 'Food & Dining',
      type: TransactionType.expense,
      date: DateTime(2026, 12, 8, 17),
    );
    late final int id;
    await tester.runAsync(() async {
      id = await DatabaseHelper.instance.create(txn);
    });
    final savedTxn = txn.copyWith(id: id);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => TransactionProvider(),
        child: MaterialApp(home: TransactionDetailScreen(transaction: savedTxn)),
      ),
    );
    await flushAsync(tester);

    expect(find.text('SPLIT'), findsOneWidget);
    await tester.tap(find.text('SPLIT'));
    await tester.pumpAndSettle();

    expect(find.text('SPLIT EXPENSE'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Rahul');
    await tester.pump();
    expect(find.text('Your share: ₹200'), findsOneWidget);
    expect(find.text('Owed to you: ₹200'), findsOneWidget);

    await tester.tap(find.text('SAVE SPLIT'));
    await flushAsync(tester);
    await tester.pumpAndSettle();

    expect(find.text('SPLIT SUMMARY'), findsOneWidget);
    expect(
      find.text('Your share: ₹200 · Unpaid owed: ₹200'),
      findsOneWidget,
    );

    String? sharedMessage;
    await tester.pumpWidget(
      MaterialApp(
        home: SplitBillsScreen(
          onShareReminder: (msg) async {
            sharedMessage = msg;
          },
        ),
      ),
    );
    await flushAsync(tester);

    expect(find.text('Rahul'), findsOneWidget);
    expect(find.text('Owes ₹200'), findsOneWidget);

    await tester.tap(find.text('REMIND'));
    await flushAsync(tester);
    expect(sharedMessage, contains('Rahul'));
    expect(sharedMessage, contains('₹200'));

    await tester.tap(find.text('MARK SETTLED'));
    await flushAsync(tester);
    expect(find.text('All settled up'), findsOneWidget);
    expect(find.text('No unsettled balances'), findsOneWidget);
  });

  testWidgets('SplitBillsScreen fits 320dp at 1.3x font scale without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.runAsync(() => DatabaseHelper.instance.database);
    await tester.pumpWidget(
      MaterialApp(
        home: const SplitBillsScreen(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
      ),
    );
    await flushAsync(tester);

    expect(find.text('No unsettled balances'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('SplitBillsScreen ADD UDHAAR dialog and Bills tab work end-to-end', (
    tester,
  ) async {
    await tester.runAsync(() => DatabaseHelper.instance.database);
    await tester.pumpWidget(const MaterialApp(home: SplitBillsScreen()));
    await flushAsync(tester);

    expect(find.text('ADD UDHAAR'), findsOneWidget);
    await tester.tap(find.text('ADD UDHAAR'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('I owe'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).at(0), 'Neha');
    await tester.enterText(find.byType(TextField).at(1), 'Auto fare');
    await tester.enterText(find.byType(TextField).at(2), '150');
    await tester.tap(find.text('SAVE'));
    await flushAsync(tester);
    await tester.pumpAndSettle();

    expect(find.text('Neha'), findsOneWidget);
    expect(find.text('You owe ₹150'), findsOneWidget);
    expect(find.text('Net -₹150 to pay back'), findsOneWidget);

    await tester.tap(find.text('Bills (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Auto fare'), findsOneWidget);

    await tester.tap(find.byTooltip('Delete split'));
    await flushAsync(tester);
    expect(find.text('No split bills yet'), findsOneWidget);
  });

  testWidgets('SplitBillsScreen shows Balanced (₹0 net), validates errors, and fits 320dp 1.3x populated', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.runAsync(() async {
      final service = SplitBillService();
      await service.createStandaloneUdhaar(
        billName: 'Chai',
        totalAmount: 150,
        isPaidByMe: true,
        participants: const [SplitParticipantInput(name: 'Rahul', shareAmount: 150)],
      );
      await service.createStandaloneUdhaar(
        billName: 'Snacks',
        totalAmount: 150,
        isPaidByMe: false,
        participants: const [SplitParticipantInput(name: 'Rahul', shareAmount: 150)],
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        home: const SplitBillsScreen(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
      ),
    );
    await flushAsync(tester);

    expect(find.text('Balanced (₹0 net)'), findsNWidgets(2));
    expect(find.text('You owe ₹0'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Bills (2)'));
    await tester.pumpAndSettle();
    expect(find.text('Snacks'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Chai'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Chai'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Validation inside ADD UDHAAR dialog shows inline error instead of ignoring
    await tester.tap(find.byTooltip('Add split or udhaar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Amit');
    await tester.enterText(find.byType(TextField).at(1), 'Tea');
    await tester.enterText(find.byType(TextField).at(2), '0.004');
    await tester.tap(find.text('SAVE'));
    await tester.pump();
    expect(find.textContaining('at least'), findsOneWidget);
  });

  testWidgets('EDIT SPLIT pre-populates participants and preserves paid status', (
    tester,
  ) async {
    late final int txnId;
    late final Transaction savedTxn;
    await tester.runAsync(() async {
      final txn = Transaction(
        amount: 600,
        merchantName: 'Dinner',
        category: 'Food & Dining',
        type: TransactionType.expense,
        date: DateTime(2026, 12, 8, 20),
      );
      txnId = await DatabaseHelper.instance.create(txn);
      savedTxn = txn.copyWith(id: txnId);
      final service = SplitBillService();
      final billId = await service.createSplitForTransaction(
        transaction: savedTxn,
        participants: const [
          SplitParticipantInput(name: 'Rahul', shareAmount: 200),
          SplitParticipantInput(name: 'Amit', shareAmount: 200),
        ],
      );
      final split = await service.getSplitForTransaction(txnId);
      final rahul = split!.participants.firstWhere((p) => p.personName == 'Rahul');
      await service.markParticipantPaid(
        splitBillId: billId,
        participantId: rahul.id,
      );
    });

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => TransactionProvider(),
        child: MaterialApp(home: TransactionDetailScreen(transaction: savedTxn)),
      ),
    );
    await flushAsync(tester);

    await tester.tap(find.text('EDIT SPLIT'));
    await tester.pumpAndSettle();

    expect(find.text('Rahul'), findsOneWidget);
    expect(find.text('Amit'), findsOneWidget);
    expect(find.textContaining('Paid status stays checked'), findsOneWidget);

    await tester.tap(find.text('SAVE SPLIT'));
    await flushAsync(tester);
    await tester.pumpAndSettle();

    expect(find.text('Your share: ₹200 · Unpaid owed: ₹200'), findsOneWidget);
  });
}
