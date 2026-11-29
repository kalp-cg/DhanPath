import '../models/transaction_model.dart';

Transaction applyTransactionEdits({
  required Transaction original,
  required String amountText,
  required String merchantName,
  required String category,
  required TransactionType type,
  required DateTime date,
  required String description,
}) {
  final amount = double.tryParse(amountText.trim());
  if (amount == null || !amount.isFinite || amount <= 0) {
    throw const FormatException('Enter an amount greater than zero.');
  }

  final merchant = merchantName.trim();
  if (merchant.isEmpty) {
    throw const FormatException('Enter a merchant or source.');
  }

  final selectedCategory = category.trim();
  if (selectedCategory.isEmpty) {
    throw const FormatException('Enter a category.');
  }

  return original.copyWith(
    amount: amount,
    merchantName: merchant,
    category: selectedCategory,
    type: type,
    date: date,
    description: description.trim(),
  );
}
