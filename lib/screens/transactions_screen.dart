import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/transaction_provider.dart';
import '../models/transaction_model.dart';
import '../widgets/transaction_card.dart';
import 'transaction_detail_screen.dart';
import 'settings_screen.dart';

class TransactionsScreen extends StatefulWidget {
  final int initialFilterIndex;

  const TransactionsScreen({super.key, this.initialFilterIndex = 0});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  late int
  _selectedPeriod; // 0: This Month, 1: Last Month, 2: All, 3: Daily(<5k)
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _selectedPeriod = widget.initialFilterIndex;
  }

  List<Transaction> _filterTransactions(List<Transaction> transactions) {
    final now = DateTime.now();
    List<Transaction> filtered = transactions;

    // Filter by period
    switch (_selectedPeriod) {
      case 0: // This Month
        filtered = filtered
            .where((t) => t.date.year == now.year && t.date.month == now.month)
            .toList();
        break;
      case 1: // Last Month
        final lastMonth = DateTime(now.year, now.month - 1);
        filtered = filtered
            .where(
              (t) =>
                  t.date.year == lastMonth.year &&
                  t.date.month == lastMonth.month,
            )
            .toList();
        break;
      case 2: // All
        // No filtering
        break;
      case 3: // Daily (< 5k)
        filtered = filtered
            .where(
              (t) =>
                  t.date.year == now.year &&
                  t.date.month == now.month &&
                  t.amount <= 5000 &&
                  !t.category.contains('IPO') &&
                  t.category != 'Investment' &&
                  !t.merchantName.toLowerCase().contains('ipo') &&
                  !_isAutoPay(
                    t,
                  ), // Reuse the helper or copy logic if private in Home
            )
            .toList();
        break;
    }

    // Filter by search query
    if (_searchQuery.isNotEmpty) {
      filtered = filtered
          .where(
            (t) =>
                t.merchantName.toLowerCase().contains(
                  _searchQuery.toLowerCase(),
                ) ||
                (t.category.toLowerCase().contains(_searchQuery.toLowerCase())),
          )
          .toList();
    }

    return filtered;
  }

  Map<String, List<Transaction>> _groupTransactionsByWeek(
    List<Transaction> transactions,
  ) {
    final Map<String, List<Transaction>> grouped = {};
    final now = DateTime.now();

    for (var transaction in transactions) {
      final daysDiff = now.difference(transaction.date).inDays;
      String period;

      if (daysDiff < 7) {
        period = 'This Week';
      } else if (daysDiff < 14) {
        period = 'Last Week';
      } else if (daysDiff < 30) {
        period = 'This Month';
      } else {
        period = 'Older';
      }

      if (!grouped.containsKey(period)) {
        grouped[period] = [];
      }
      grouped[period]!.add(transaction);
    }

    return grouped;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bgColor = theme.scaffoldBackgroundColor;
    final cardColor = isDark ? const Color(0xFF1E1E1E) : Colors.white;
    final textColor = theme.textTheme.bodyLarge?.color ?? Colors.black;
    final subtextColor = theme.textTheme.bodySmall?.color ?? Colors.grey;

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: bgColor,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: textColor),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text('Transactions', style: TextStyle(color: textColor)),
        actions: [
          IconButton(
            icon: Icon(Icons.settings, color: textColor),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      body: Consumer<TransactionProvider>(
        builder: (context, provider, child) {
          final filteredTransactions = _filterTransactions(
            provider.transactions,
          );
          final groupedTransactions = _groupTransactionsByWeek(
            filteredTransactions,
          );

          // Calculate Summary
          double income = 0;
          double expense = 0;
          for (var t in filteredTransactions) {
            if (t.type == TransactionType.income) {
              income += t.amount;
            } else if (t.type == TransactionType.expense) {
              expense += t.amount;
            }
          }
          final net = income - expense;

          return Column(
            children: [
              // Search Bar
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                color: bgColor,
                child: TextField(
                  controller: _searchController,
                  style: TextStyle(color: textColor),
                  decoration: InputDecoration(
                    hintText: 'Search Transactions...',
                    hintStyle: TextStyle(color: subtextColor),
                    prefixIcon: Icon(Icons.search, color: subtextColor),
                    filled: true,
                    fillColor: cardColor,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                  ),
                  onChanged: (value) {
                    setState(() {
                      _searchQuery = value;
                    });
                  },
                ),
              ),

              // Filter Chips
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                color: bgColor,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      // Clear All (Visual only for now, logically matches 'All' or specific reset)
                      if (_selectedPeriod != 2)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: GestureDetector(
                            onTap: () => setState(() => _selectedPeriod = 2),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(
                                  0xFF2C1B1B,
                                ), // Reddish background
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: const Color(0xFFEF5350),
                                ),
                              ),
                              child: const Row(
                                children: [
                                  Icon(
                                    Icons.close,
                                    size: 16,
                                    color: Color(0xFFEF5350),
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'Clear all',
                                    style: TextStyle(
                                      color: Color(0xFFEF5350),
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),

                      _buildPeriodChip('This Month', 0),
                      const SizedBox(width: 8),
                      _buildPeriodChip('Daily (< 5k)', 3),
                      const SizedBox(width: 8),
                      _buildPeriodChip('Last Month', 1),
                      const SizedBox(width: 8),
                      _buildPeriodChip('All', 2),
                    ],
                  ),
                ),
              ),

              // Summary Dashboard
              Container(
                margin: const EdgeInsets.all(16),
                padding: const EdgeInsets.symmetric(
                  vertical: 20,
                  horizontal: 16,
                ),
                decoration: BoxDecoration(
                  color: cardColor,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withOpacity(0.05)
                        : Colors.grey.withOpacity(0.2),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _buildSummaryItem(
                      'Income',
                      income,
                      Colors.greenAccent[400]!,
                      Icons.arrow_upward,
                    ),
                    _buildSummaryItem(
                      'Expenses',
                      expense,
                      Colors.redAccent[200]!,
                      Icons.arrow_downward,
                    ),
                    _buildSummaryItem(
                      'Net',
                      net,
                      net >= 0 ? Colors.white : Colors.redAccent[200]!,
                      null,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 8),

              // Transactions List
              Expanded(
                child: filteredTransactions.isEmpty
                    ? Center(
                        child: Text(
                          'No transactions found',
                          style: TextStyle(color: Colors.grey[600]),
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.only(bottom: 16),
                        children: groupedTransactions.entries.map((entry) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  16,
                                  16,
                                  8,
                                ),
                                child: Text(
                                  entry.key,
                                  style: TextStyle(
                                    fontSize:
                                        14, // Smaller header like screenshot
                                    fontWeight: FontWeight.w600,
                                    color: Colors.grey[400],
                                  ),
                                ),
                              ),
                              ...entry.value.map(
                                (transaction) => TransactionCard(
                                  transaction: transaction,
                                  onTap: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (context) =>
                                            TransactionDetailScreen(
                                              transaction: transaction,
                                            ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          );
                        }).toList(),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSummaryItem(
    String label,
    double amount,
    Color color,
    IconData? icon,
  ) {
    return Column(
      children: [
        Row(
          children: [
            if (icon != null) Icon(icon, size: 14, color: color),
            if (icon != null) const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(color: Colors.grey[400], fontSize: 12),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '₹${amount.abs().toStringAsFixed(0)}', // Rounded like screenshot
          style: TextStyle(
            color: color,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _buildPeriodChip(String label, int index) {
    final isSelected = _selectedPeriod == index;
    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedPeriod = index;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFF2C3E50)
              : const Color(0xFF1E1E1E), // Blue-ish selected, Dark unselected
          borderRadius: BorderRadius.circular(8), // Square-ish like screenshot
          border: Border.all(
            color: isSelected
                ? const Color(0xFF64B5F6)
                : Colors.transparent, // Highlight border
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: isSelected ? const Color(0xFF64B5F6) : Colors.grey[400],
          ),
        ),
      ),
    );
  }

  bool _isAutoPay(Transaction t) {
    final body = (t.smsBody ?? '').toLowerCase();
    final merchant = t.merchantName.toLowerCase();

    if (body.contains('ipo') ||
        body.contains('mandate') ||
        body.contains('auto pay') ||
        body.contains('autopay') ||
        body.contains('recurring') ||
        body.contains('subscription') ||
        body.contains('si for') ||
        body.contains('standing instruction')) {
      return true;
    }

    if (merchant.contains('ipo') ||
        merchant.contains('mutual fund') ||
        merchant.contains('sip') ||
        merchant.contains('mandate')) {
      return true;
    }

    return false;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }
}
