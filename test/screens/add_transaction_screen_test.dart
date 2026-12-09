import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:dhanpath/core/error/failures.dart';
import 'package:dhanpath/core/utils/result.dart';
import 'package:dhanpath/domain/repositories/transaction_repository.dart';
import 'package:dhanpath/domain/usecases/add_transaction_usecase.dart';
import 'package:dhanpath/domain/usecases/get_all_transactions_usecase.dart';
import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/providers/transaction_provider.dart';
import 'package:dhanpath/screens/add_transaction_screen.dart';

class _FakeRepo implements TransactionRepository {
  final List<Transaction> stored = [];
  bool shouldFail = false;
  int _nextId = 1;

  @override
  Future<Result<int>> insertTransaction(Transaction transaction) async {
    if (shouldFail) {
      return ResultFailure(DatabaseFailure('Disk full'));
    }
    final saved = transaction.copyWith(id: _nextId++);
    stored.add(saved);
    return Success(saved.id!);
  }

  @override
  Future<Result<List<Transaction>>> getAllTransactions() async =>
      Success(List.of(stored));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TransactionProvider makeProvider(_FakeRepo repo) {
    return TransactionProvider(
      getAllTransactionsUseCase: GetAllTransactionsUseCase(repo),
      addTransactionUseCase: AddTransactionUseCase(repo),
    );
  }

  Widget wrap(TransactionProvider provider, Widget child) {
    return ChangeNotifierProvider.value(
      value: provider,
      child: MaterialApp(home: child),
    );
  }

  group('AddTransactionScreen', () {
    testWidgets('saves cash expense with merchant and null smsBody', (
      tester,
    ) async {
      final repo = _FakeRepo();
      final provider = makeProvider(repo);

      await tester.pumpWidget(wrap(provider, const AddTransactionScreen()));
      await tester.pump();

      await tester.enterText(find.byType(TextField), 'Chai Stall');
      await tester.tap(find.text('Cash'));
      await tester.tap(find.text('4'));
      await tester.tap(find.text('5'));
      await tester.tap(find.text('Save expense'));
      await tester.pumpAndSettle();

      expect(repo.stored, hasLength(1));
      final txn = repo.stored.single;
      expect(txn.amount, 45);
      expect(txn.merchantName, 'Chai Stall');
      expect(txn.bankName, 'Cash');
      expect(txn.type, TransactionType.expense);
      expect(txn.smsBody, isNull);
    });

    testWidgets('calculator keys: 1240÷4 saves the result', (tester) async {
      final repo = _FakeRepo();
      final provider = makeProvider(repo);

      await tester.pumpWidget(wrap(provider, const AddTransactionScreen()));
      await tester.pump();

      for (final key in ['1', '2', '4', '0', '÷', '4']) {
        await tester.tap(find.text(key).last);
        await tester.pump();
      }
      expect(find.text('= ₹310'), findsOneWidget);
      await tester.tap(find.text('Save expense'));
      await tester.pumpAndSettle();

      expect(repo.stored.single.amount, 310);
    });

    testWidgets('supports income entry and prefilledDescription', (
      tester,
    ) async {
      final repo = _FakeRepo();
      final provider = makeProvider(repo);

      await tester.pumpWidget(
        wrap(
          provider,
          const AddTransactionScreen(
            prefilledDescription: 'Refund from merchant',
          ),
        ),
      );
      await tester.pump();

      expect(find.textContaining('Refund from merchant'), findsOneWidget);

      await tester.tap(find.text('Income'));
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'Rahul');
      await tester.tap(find.text('5'));
      await tester.tap(find.text('0'));
      await tester.tap(find.text('0'));
      await tester.tap(find.text('Save income'));
      await tester.pumpAndSettle();

      expect(repo.stored, hasLength(1));
      final txn = repo.stored.single;
      expect(txn.amount, 500);
      expect(txn.type, TransactionType.income);
      expect(txn.category, 'Income');
      expect(txn.merchantName, 'Rahul');
      expect(txn.description, 'Refund from merchant');
    });

    testWidgets('shows error and stays on screen when save fails', (
      tester,
    ) async {
      final repo = _FakeRepo()..shouldFail = true;
      final provider = makeProvider(repo);

      await tester.pumpWidget(wrap(provider, const AddTransactionScreen()));
      await tester.pump();

      await tester.tap(find.text('2'));
      await tester.tap(find.text('0'));
      await tester.tap(find.text('Save expense'));
      await tester.pumpAndSettle();

      expect(find.text('Save expense'), findsOneWidget);
      expect(find.text('Disk full'), findsOneWidget);
    });

    testWidgets('fits 320dp screen at 1.3x font scale without overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320 * 3, 640 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      final repo = _FakeRepo();
      final provider = makeProvider(repo);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: MaterialApp(
            home: const AddTransactionScreen(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.3)),
              child: child!,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
    });

    testWidgets('supports selecting a custom date from the date picker', (
      tester,
    ) async {
      final repo = _FakeRepo();
      final provider = makeProvider(repo);
      await tester.pumpWidget(wrap(provider, const AddTransactionScreen()));

      await tester.tap(find.byIcon(Icons.calendar_today_outlined));
      await tester.pumpAndSettle();

      final now = DateTime.now();
      late final int expectedDay;
      final picker = find.byType(DatePickerDialog);
      if (now.day > 1) {
        expectedDay = 1;
        await tester.tap(find.descendant(of: picker, matching: find.text('1')));
      } else {
        expectedDay = 15;
        await tester.tap(find.byTooltip('Previous month'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(of: picker, matching: find.text('15')),
        );
      }
      await tester.tap(find.descendant(of: picker, matching: find.text('OK')));
      await tester.pumpAndSettle();

      await tester.tap(find.text('7'));
      await tester.tap(find.text('5'));
      await tester.tap(find.text('Save expense'));
      await tester.pumpAndSettle();

      expect(repo.stored, hasLength(1));
      expect(repo.stored.single.date.day, expectedDay);
    });
  });
}
