import 'package:flutter/material.dart';
import '../models/transaction_model.dart';
import '../services/database_helper.dart';
import '../services/sms_parser.dart';

class TransactionProvider extends ChangeNotifier {
  List<Transaction> _transactions = [];
  List<Transaction> _filteredTransactions = [];
  bool _isLoading = false;
  String _searchQuery = '';

  List<Transaction> get transactions =>
      _filteredTransactions.isEmpty ? _transactions : _filteredTransactions;
  bool get isLoading => _isLoading;
  String get searchQuery => _searchQuery;

  // Advanced getters matching Kotlin version
  double get totalIncome => _getEffectiveTransactions()
      .where((t) => t.type == TransactionType.income)
      .fold(0.0, (sum, t) => sum + t.amount);

  double get totalExpense => _getEffectiveTransactions()
      .where((t) => t.type == TransactionType.expense)
      .fold(0.0, (sum, t) => sum + t.amount);

  double get totalCredit => _getEffectiveTransactions()
      .where((t) => t.type == TransactionType.credit)
      .fold(0.0, (sum, t) => sum + t.amount);

  List<Transaction> get recurringTransactions =>
      _getEffectiveTransactions().where((t) {
        final body = (t.smsBody ?? '').toLowerCase();
        final merchant = t.merchantName.toLowerCase();
        return t.isRecurring ||
            merchant.contains('autopay') ||
            body.contains('mandate') ||
            body.contains('auto-debit') ||
            body.contains('subscription');
      }).toList();

  double get totalRecurring =>
      recurringTransactions.fold(0.0, (sum, t) => sum + t.amount);

  double get balance => totalIncome + totalCredit - totalExpense;

  List<Transaction> get todayTransactions {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));

    return _getEffectiveTransactions().where((t) {
      return t.date.isAfter(today) && t.date.isBefore(tomorrow);
    }).toList();
  }

  List<Transaction> get thisMonthTransactions {
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month, 1);
    final monthEnd = DateTime(now.year, now.month + 1, 0, 23, 59, 59);

    return _getEffectiveTransactions().where((t) {
      return t.date.isAfter(monthStart) && t.date.isBefore(monthEnd);
    }).toList();
  }

  // Get effective transactions (excluding deleted ones)
  List<Transaction> _getEffectiveTransactions() {
    final sourceTransactions = _filteredTransactions.isEmpty
        ? _transactions
        : _filteredTransactions;
    return sourceTransactions.where((t) => !t.isDeleted).toList();
  }

  Future<void> loadTransactions() async {
    _isLoading = true;
    notifyListeners();

    try {
      _transactions = await DatabaseHelper.instance.readAllTransactions();
      debugPrint('Loaded ${_transactions.length} transactions');
      for (var t in _transactions.take(5)) {
        debugPrint(
          'Transaction: ${t.merchantName} - ₹${t.amount} - ${t.bankName} - ${t.category}',
        );
      }
    } catch (e) {
      debugPrint('Error loading transactions: $e');
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<void> addTransaction(Transaction transaction) async {
    try {
      await DatabaseHelper.instance.create(transaction);
      await loadTransactions();
    } catch (e) {
      debugPrint('Error adding transaction: $e');
    }
  }

  Future<void> updateTransaction(Transaction transaction) async {
    try {
      await DatabaseHelper.instance.update(transaction);
      await loadTransactions();
    } catch (e) {
      debugPrint('Error updating transaction: $e');
    }
  }

  Future<void> deleteTransaction(int id) async {
    try {
      await DatabaseHelper.instance.delete(id);
      await loadTransactions();
    } catch (e) {
      debugPrint('Error deleting transaction: $e');
    }
  }

  Future<void> softDeleteTransaction(int id) async {
    try {
      await DatabaseHelper.instance.softDelete(id);
      await loadTransactions();
    } catch (e) {
      debugPrint('Error soft deleting transaction: $e');
    }
  }

  Future<void> clearAllTransactions() async {
    try {
      await DatabaseHelper.instance.deleteAllTransactions();
      _transactions = [];
      _filteredTransactions = [];
      notifyListeners();
      debugPrint('All transactions cleared');
    } catch (e) {
      debugPrint('Error clearing all transactions: $e');
      rethrow;
    }
  }

  // SMS parsing and auto-import
  Future<void> parseAndImportSMS(List<Map<String, dynamic>> smsMessages) async {
    _isLoading = true;
    notifyListeners();

    try {
      final parser = SmsParser();
      int importedCount = 0;

      for (var sms in smsMessages) {
        final sender = sms['sender'] ?? '';
        final body = sms['body'] ?? '';
        final timestamp =
            sms['timestamp'] ?? DateTime.now().millisecondsSinceEpoch;

        final result = parser.parse(sender, body, timestamp);
        if (result.transaction != null) {
          await DatabaseHelper.instance.create(result.transaction!);
          importedCount++;
        } else if (!result.isIgnored) {
          // Save to unrecognized SMS for manual review
          await DatabaseHelper.instance.insertUnrecognizedSms({
            'sender': sender,
            'body': body,
            'timestamp': timestamp,
            'reason': result.failureReason ?? 'Unknown',
            'status': 'PENDING',
            'created_at': DateTime.now().toIso8601String(),
          });
        }
      }

      await loadTransactions();
      debugPrint('Imported $importedCount transactions');
    } catch (e) {
      debugPrint('Error importing SMS: $e');
    }

    _isLoading = false;
    notifyListeners();
  }

  // Filtering and search
  void setSearchQuery(String query) {
    _searchQuery = query;
    _applyFilters();
  }

  void clearFilters() {
    _searchQuery = '';
    _filteredTransactions = [];
    notifyListeners();
  }

  void _applyFilters() {
    if (_searchQuery.isEmpty) {
      _filteredTransactions = [];
    } else {
      _filteredTransactions = _transactions.where((transaction) {
        final query = _searchQuery.toLowerCase();
        final matchesMerchant = transaction.merchantName.toLowerCase().contains(
          query,
        );
        final matchesCategory = transaction.category.toLowerCase().contains(
          query,
        );
        final matchesBank = (transaction.bankName ?? '').toLowerCase().contains(
          query,
        );
        final matchesDescription = (transaction.description ?? '')
            .toLowerCase()
            .contains(query);

        return matchesMerchant ||
            matchesCategory ||
            matchesBank ||
            matchesDescription;
      }).toList();
    }

    notifyListeners();
  }

  // Categories and banks for filters
  List<String> get categories {
    final categorySet = <String>{};
    for (var transaction in _transactions) {
      categorySet.add(transaction.category);
    }
    final categoryList = categorySet.toList();
    categoryList.sort();
    return categoryList;
  }

  List<String> get banks {
    final bankSet = <String>{};
    for (var transaction in _transactions) {
      if (transaction.bankName != null) {
        bankSet.add(transaction.bankName!);
      }
    }
    final bankList = bankSet.toList();
    bankList.sort();
    return bankList;
  }
}
