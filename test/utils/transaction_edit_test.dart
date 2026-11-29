import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/utils/transaction_edit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const originalDate = '2026-10-02T09:30:00.000';
  final original = Transaction(
    id: 42,
    amount: 125.50,
    merchantName: 'Unknown merchant',
    category: 'Other',
    type: TransactionType.expense,
    date: DateTime.parse(originalDate),
    smsBody: 'UPI/REF123 debit',
    bankName: 'HDFC',
    accountNumber: '1234',
    transactionHash: 'stable-hash',
  );

  test(
    'applies corrections while preserving the captured transaction data',
    () {
      final edited = applyTransactionEdits(
        original: original,
        amountText: '250.75',
        merchantName: 'Local shop',
        category: 'Groceries',
        type: TransactionType.expense,
        date: DateTime(2026, 10, 3, 9, 30),
        description: 'Weekly shopping',
      );

      expect(edited.id, 42);
      expect(edited.amount, 250.75);
      expect(edited.merchantName, 'Local shop');
      expect(edited.category, 'Groceries');
      expect(edited.date, DateTime(2026, 10, 3, 9, 30));
      expect(edited.description, 'Weekly shopping');
      expect(edited.smsBody, original.smsBody);
      expect(edited.bankName, original.bankName);
      expect(edited.accountNumber, original.accountNumber);
      expect(edited.transactionHash, original.transactionHash);
    },
  );

  test('rejects a missing or non-positive amount', () {
    for (final amount in ['', 'abc', 'NaN', '0', '-12']) {
      expect(
        () => applyTransactionEdits(
          original: original,
          amountText: amount,
          merchantName: 'Shop',
          category: 'Food',
          type: TransactionType.expense,
          date: original.date,
          description: '',
        ),
        throwsFormatException,
        reason: 'Amount "$amount" must be rejected',
      );
    }
  });

  test('rejects a blank merchant or category instead of inventing a value', () {
    for (final field in ['merchant', 'category']) {
      expect(
        () => applyTransactionEdits(
          original: original,
          amountText: '125.50',
          merchantName: field == 'merchant' ? ' ' : 'Shop',
          category: field == 'category' ? ' ' : 'Food',
          type: TransactionType.expense,
          date: original.date,
          description: '',
        ),
        throwsFormatException,
        reason: 'Blank $field must be rejected',
      );
    }
  });
}
