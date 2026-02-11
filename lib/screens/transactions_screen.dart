import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../providers/transaction_provider.dart';
import '../models/transaction_model.dart';
import '../widgets/transaction_card.dart';
import '../widgets/pennywise_components.dart';
import '../theme/app_theme.dart';
import 'transaction_detail_screen.dart';
import 'settings_screen.dart';
import '../services/export_service.dart';
import '../services/user_preferences_service.dart';

class TransactionsScreen extends StatefulWidget {
  final int initialFilterIndex;
  const TransactionsScreen({super.key, this.initialFilterIndex = 0});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  late int _selectedPeriod;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  TransactionType? _typeFilter;

  @override
  void initState() {
    super.initState();
    _selectedPeriod = widget.initialFilterIndex;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Transaction> _filterTransactions(List<Transaction> transactions) {
    final now = DateTime.now();
    List<Transaction> filtered = transactions;

    // Period filter
    switch (_selectedPeriod) {
      case 0:
        filtered = filtered
            .where((t) => t.date.year == now.year && t.date.month == now.month)
            .toList();
        break;
      case 1:
        final lastMonth = DateTime(now.year, now.month - 1);
        filtered = filtered
            .where(
              (t) =>
                  t.date.year == lastMonth.year &&
                  t.date.month == lastMonth.month,
            )
            .toList();
        break;
      case 2:
        break; // All
    }

    // Type filter
    if (_typeFilter != null) {
      filtered = filtered.where((t) => t.type == _typeFilter).toList();
    }

    // Search
    if (_searchQuery.isNotEmpty) {
      filtered = filtered
          .where(
            (t) =>
                t.merchantName.toLowerCase().contains(
                  _searchQuery.toLowerCase(),
                ) ||
                t.category.toLowerCase().contains(_searchQuery.toLowerCase()) ||
                (t.bankName ?? '').toLowerCase().contains(
                  _searchQuery.toLowerCase(),
                ),
          )
          .toList();
    }

    return filtered;
  }

  Map<String, List<Transaction>> _groupByDate(List<Transaction> transactions) {
    final Map<String, List<Transaction>> grouped = {};
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));

    for (var t in transactions) {
      final txDate = DateTime(t.date.year, t.date.month, t.date.day);
      String label;

      if (txDate.isAtSameMomentAs(today)) {
        label = 'TODAY';
      } else if (txDate.isAtSameMomentAs(yesterday)) {
        label = 'YESTERDAY';
      } else if (now.difference(t.date).inDays < 7) {
        label = 'THIS WEEK';
      } else {
        label = DateFormat('MMMM yyyy').format(t.date).toUpperCase();
      }

      grouped.putIfAbsent(label, () => []).add(t);
    }
    return grouped;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        title: Text('Transactions', style: theme.appBarTheme.titleTextStyle),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Settings',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
          ),
          Consumer<TransactionProvider>(
            builder: (context, provider, _) => IconButton(
              icon: const Icon(Icons.download_outlined),
              tooltip: 'Export',
              onPressed: () async {
                final transactions = _filterTransactions(provider.transactions);
                if (transactions.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('No transactions to export')),
                  );
                  return;
                }
                try {
                  await ExportService.shareCSV(transactions);
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Export failed: $e')),
                    );
                  }
                }
              },
            ),
          ),
        ],
      ),
      body: Consumer<TransactionProvider>(
        builder: (context, provider, _) {
          final filtered = _filterTransactions(provider.transactions);
          final grouped = _groupByDate(filtered);

          // Summary
          double income = 0, expense = 0;
          for (var t in filtered) {
            if (t.type == TransactionType.income)
              income += t.amount;
            else if (t.type == TransactionType.expense)
              expense += t.amount;
          }

          return Column(
            children: [
              // Search bar
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: 'Search transactions...',
                    prefixIcon: Icon(Icons.search, color: cs.outline),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: Icon(Icons.clear, color: cs.outline),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                  ),
                  onChanged: (v) => setState(() => _searchQuery = v),
                ),
              ),

              // Period filter chips
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    _buildPeriodChip('This Month', 0),
                    const SizedBox(width: 8),
                    _buildPeriodChip('Last Month', 1),
                    const SizedBox(width: 8),
                    _buildPeriodChip('All Time', 2),
                  ],
                ),
              ),
              const SizedBox(height: 8),

              // Type filter chips
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    _buildTypeChip('All', null),
                    const SizedBox(width: 8),
                    _buildTypeChip('Income', TransactionType.income),
                    const SizedBox(width: 8),
                    _buildTypeChip('Expense', TransactionType.expense),
                    const SizedBox(width: 8),
                    _buildTypeChip('Credit', TransactionType.credit),
                    const SizedBox(width: 8),
                    _buildTypeChip('Transfer', TransactionType.transfer),
                  ],
                ),
              ),
              const SizedBox(height: 8),

              // Summary bar
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                padding: const EdgeInsets.symmetric(
                  vertical: 14,
                  horizontal: 16,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? cs.surface
                      : cs.primaryContainer.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withOpacity(0.06)
                        : cs.primary.withOpacity(0.1),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildSummaryItem('Income', income, cs.income),
                    Container(
                      width: 1,
                      height: 32,
                      color: cs.outline.withOpacity(0.2),
                    ),
                    _buildSummaryItem('Expense', expense, cs.expense),
                    Container(
                      width: 1,
                      height: 32,
                      color: cs.outline.withOpacity(0.2),
                    ),
                    _buildSummaryItem(
                      'Net',
                      income - expense,
                      income >= expense ? cs.income : cs.expense,
                    ),
                  ],
                ),
              ),

              // Transaction list
              Expanded(
                child: filtered.isEmpty
                    ? EmptyStateWidget(
                        icon: Icons.search_off_rounded,
                        title: 'No transactions found',
                        subtitle: _searchQuery.isNotEmpty
                            ? 'Try a different search term'
                            : 'Transactions will appear here once scanned',
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 16),
                        itemCount: grouped.entries.length,
                        itemBuilder: (context, index) {
                          final entry = grouped.entries.elementAt(index);
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SectionHeader(
                                title: entry.key,
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  16,
                                  16,
                                  4,
                                ),
                              ),
                              ...entry.value.map(
                                (t) => TransactionCard(
                                  transaction: t,
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => TransactionDetailScreen(
                                        transaction: t,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSummaryItem(String label, double amount, Color color) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(label, style: theme.textTheme.labelSmall),
        const SizedBox(height: 4),
        Text(
          '${CurrencyHelper.symbol}${NumberFormat('#,##,###').format(amount.abs().round())}',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _buildPeriodChip(String label, int index) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isSelected = _selectedPeriod == index;

    return FilterChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) => setState(() => _selectedPeriod = index),
      selectedColor: cs.primaryContainer,
      labelStyle: TextStyle(
        color: isSelected ? cs.onPrimaryContainer : cs.onSurface,
        fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
        fontSize: 13,
      ),
      side: BorderSide(
        color: isSelected
            ? cs.primary.withOpacity(0.3)
            : cs.outline.withOpacity(0.3),
      ),
      showCheckmark: false,
    );
  }

  Widget _buildTypeChip(String label, TransactionType? type) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isSelected = _typeFilter == type;

    Color chipColor;
    if (type == null)
      chipColor = cs.primary;
    else {
      switch (type) {
        case TransactionType.income:
          chipColor = cs.income;
        case TransactionType.expense:
          chipColor = cs.expense;
        case TransactionType.credit:
          chipColor = cs.credit;
        case TransactionType.transfer:
          chipColor = cs.transfer;
        default:
          chipColor = cs.outline;
      }
    }

    return FilterChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) => setState(() => _typeFilter = type),
      selectedColor: chipColor.withOpacity(0.15),
      labelStyle: TextStyle(
        color: isSelected ? chipColor : cs.onSurface,
        fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
        fontSize: 12,
      ),
      side: BorderSide(
        color: isSelected
            ? chipColor.withOpacity(0.4)
            : cs.outline.withOpacity(0.2),
      ),
      showCheckmark: false,
    );
  }
}
