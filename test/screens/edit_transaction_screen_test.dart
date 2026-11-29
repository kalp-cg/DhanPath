import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/providers/transaction_provider.dart';
import 'package:dhanpath/screens/edit_transaction_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('edit form rejects a zero amount and keeps the screen open', (
    tester,
  ) async {
    final transaction = Transaction(
      id: 1,
      amount: 125.5,
      merchantName: 'Market',
      category: 'Food',
      type: TransactionType.expense,
      date: DateTime(2026, 10, 2),
    );

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => TransactionProvider(),
        child: MaterialApp(
          home: EditTransactionScreen(transaction: transaction),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, '0');
    await tester.tap(find.text('SAVE CHANGES'));
    await tester.pumpAndSettle();

    expect(find.text('Enter an amount greater than zero'), findsOneWidget);
    expect(find.text('Edit transaction'), findsOneWidget);
  });
}
