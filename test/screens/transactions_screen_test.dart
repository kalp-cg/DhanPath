import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:dhanpath/core/utils/result.dart';
import 'package:dhanpath/domain/repositories/transaction_repository.dart';
import 'package:dhanpath/domain/usecases/get_all_transactions_usecase.dart';
import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/providers/transaction_provider.dart';
import 'package:dhanpath/screens/transactions_screen.dart';

class _Repo implements TransactionRepository {
  final List<Transaction> data;
  _Repo(this.data);

  @override
  Future<Result<List<Transaction>>> getAllTransactions() async => Success(data);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

List<Transaction> _history(int n) {
  final start = DateTime(2026, 11, 18, 20);
  return List.generate(
    n,
    (i) => Transaction(
      id: i + 1,
      amount: 100,
      merchantName: 'Merchant $i',
      category: 'Food & Dining',
      type: TransactionType.expense,
      // 4 per day, newest first
      date: start.subtract(Duration(hours: 6 * i)),
    ),
  );
}

void main() {
  Future<TransactionProvider> pump(WidgetTester tester, List<Transaction> d) async {
    final provider = TransactionProvider(getAllTransactionsUseCase: GetAllTransactionsUseCase(_Repo(d)));
    await provider.loadTransactions();
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(home: TransactionsScreen()),
      ),
    );
    await tester.pump();
    return provider;
  }

  testWidgets('builds only visible rows for a large history', (tester) async {
    await pump(tester, _history(5000));

    expect(find.text('Merchant 0'), findsOneWidget);
    expect(find.text('Merchant 4999'), findsNothing);
    final built = find.textContaining('Merchant ').evaluate().length;
    expect(built, lessThan(60), reason: 'rows must be built lazily');
  });

  testWidgets('groups by day with the day expense total', (tester) async {
    await pump(tester, _history(8));
    // Day 1 has 4 x ₹100
    expect(find.text('₹400'), findsWidgets);
  });

  testWidgets('soft-deleted rows are not listed', (tester) async {
    final data = _history(3);
    data[0] = data[0].copyWith(isDeleted: true);
    await pump(tester, data);
    expect(find.text('Merchant 0'), findsNothing);
    expect(find.text('Merchant 1'), findsOneWidget);
  });

  testWidgets('search filters the list', (tester) async {
    await pump(tester, _history(50));
    await tester.enterText(find.byType(TextField), 'Merchant 42');
    await tester.pump();
    Finder row(String t) =>
        find.descendant(of: find.byType(InkWell), matching: find.text(t));
    expect(row('Merchant 42'), findsOneWidget);
    expect(row('Merchant 0'), findsNothing);
  });
}
