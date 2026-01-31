import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import '../providers/transaction_provider.dart';
import '../models/category_spending.dart';
import '../models/transaction_model.dart';
import '../theme/app_theme.dart';
import 'settings_screen.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

enum TimePeriod { thisMonth, lastMonth, allTime, custom }

enum TransactionTypeFilter {
  all,
  income,
  expense,
  credit,
  transfer,
  investment,
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  TimePeriod _selectedPeriod = TimePeriod.thisMonth;
  TransactionTypeFilter _transactionTypeFilter = TransactionTypeFilter.all;
  DateTimeRange? _customDateRange;
  bool _showAdvancedFilters = false;

  List<CategorySpending> _calculateCategorySpending(
    List<Transaction> transactions,
  ) {
    // Apply transaction type filter first
    final filtered = _applyTypeFilter(transactions);

    final Map<String, double> categoryTotals = {};
    double totalSpending = 0;

    for (var transaction in filtered) {
      if (transaction.type == TransactionType.expense) {
        final category = transaction.category;
        categoryTotals[category] =
            (categoryTotals[category] ?? 0) + transaction.amount;
        totalSpending += transaction.amount;
      }
    }

    final List<CategorySpending> spending = [];
    categoryTotals.forEach((category, amount) {
      spending.add(
        CategorySpending(
          category: category,
          amount: amount,
          percentage: totalSpending > 0 ? (amount / totalSpending * 100) : 0,
        ),
      );
    });

    spending.sort((a, b) => b.amount.compareTo(a.amount));
    return spending;
  }

  /// Apply transaction type filter
  List<Transaction> _applyTypeFilter(List<Transaction> transactions) {
    switch (_transactionTypeFilter) {
      case TransactionTypeFilter.income:
        return transactions
            .where((t) => t.type == TransactionType.income)
            .toList();
      case TransactionTypeFilter.expense:
        return transactions
            .where((t) => t.type == TransactionType.expense)
            .toList();
      case TransactionTypeFilter.credit:
        return transactions
            .where((t) => t.type == TransactionType.credit)
            .toList();
      case TransactionTypeFilter.transfer:
        return transactions
            .where((t) => t.type == TransactionType.transfer)
            .toList();
      case TransactionTypeFilter.investment:
        return transactions
            .where((t) => t.type == TransactionType.investment)
            .toList();
      case TransactionTypeFilter.all:
      default:
        return transactions;
    }
  }

  Map<String, List<dynamic>> _calculateTopMerchants(
    List<Transaction> transactions,
  ) {
    final Map<String, double> merchantAmounts = {};
    final Map<String, int> merchantCounts = {};
    final Map<String, bool> merchantIsRecurring = {};

    for (var transaction in transactions) {
      if (transaction.type == TransactionType.expense ||
          transaction.type == TransactionType.credit) {
        final merchant = transaction.merchantName.trim();
        // Skip Unknown merchants
        if (merchant.toLowerCase() != 'unknown' &&
            merchant.toLowerCase() != 'unknown merchant') {
          merchantAmounts[merchant] =
              (merchantAmounts[merchant] ?? 0) + transaction.amount;
          merchantCounts[merchant] = (merchantCounts[merchant] ?? 0) + 1;
          // If any transaction is recurring, mark merchant as recurring
          merchantIsRecurring[merchant] =
              (merchantIsRecurring[merchant] ?? false) ||
              transaction.isRecurring;
        }
      }
    }

    final sortedEntries = merchantAmounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final Map<String, List<dynamic>> result = {};
    // Take top 10 merchants like Kotlin version
    for (var entry in sortedEntries.take(10)) {
      result[entry.key] = [
        entry.value,
        merchantCounts[entry.key],
        merchantIsRecurring[entry.key] ?? false,
      ];
    }
    return result;
  }

  List<Transaction> _filterByPeriod(List<Transaction> transactions) {
    final now = DateTime.now();

    switch (_selectedPeriod) {
      case TimePeriod.thisMonth:
        return transactions
            .where((t) => t.date.year == now.year && t.date.month == now.month)
            .toList();
      case TimePeriod.lastMonth:
        final lastMonth = DateTime(now.year, now.month - 1);
        return transactions
            .where(
              (t) =>
                  t.date.year == lastMonth.year &&
                  t.date.month == lastMonth.month,
            )
            .toList();
      case TimePeriod.custom:
        if (_customDateRange != null) {
          return transactions
              .where(
                (t) =>
                    t.date.isAfter(
                      _customDateRange!.start.subtract(const Duration(days: 1)),
                    ) &&
                    t.date.isBefore(
                      _customDateRange!.end.add(const Duration(days: 1)),
                    ),
              )
              .toList();
        }
        return transactions;
      case TimePeriod.allTime:
      default:
        return transactions;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Force Light Theme for this screen
    return Theme(
      data: AppTheme.lightTheme,
      child: Builder(
        builder: (context) {
          // Dynamic Theme Colors (will be light due to the wrapper)
          final theme = Theme.of(context);
          final isDark = theme.brightness == Brightness.dark;

          final backgroundColor = theme.scaffoldBackgroundColor;
          final cardColor = theme.cardTheme.color;
          final textPrimary = theme.textTheme.bodyLarge?.color;
          final textSecondary = theme.textTheme.bodySmall?.color;
          final accentColor = theme.colorScheme.secondary;

          return Scaffold(
            backgroundColor: backgroundColor,
            appBar: AppBar(
              title: Text(
                'Analytics',
                style: GoogleFonts.inter(
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                  color: textPrimary,
                ),
              ),
              backgroundColor: backgroundColor,
              elevation: 0,
              actions: [
                IconButton(
                  icon: Icon(Icons.settings, color: textPrimary),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SettingsScreen()),
                  ),
                ),
              ],
            ),
            body: Consumer<TransactionProvider>(
              builder: (context, provider, child) {
                final filteredTransactions = _filterByPeriod(
                  provider.transactions,
                );
                final categorySpending = _calculateCategorySpending(
                  filteredTransactions,
                );
                final topMerchants = _calculateTopMerchants(
                  filteredTransactions,
                );

                final totalSpent = filteredTransactions
                    .where((t) => t.type == TransactionType.expense)
                    .fold(0.0, (sum, t) => sum + t.amount);

                final txCount = filteredTransactions
                    .where((t) => t.type == TransactionType.expense)
                    .length;
                final average = txCount > 0 ? totalSpent / txCount : 0.0;

                return SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Period Filters
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _buildFilterChip(
                              'This Month',
                              TimePeriod.thisMonth,
                              accentColor,
                            ),
                            const SizedBox(width: 12),
                            _buildFilterChip(
                              'Last Month',
                              TimePeriod.lastMonth,
                              accentColor,
                            ),
                            const SizedBox(width: 12),
                            _buildFilterChip(
                              'All Time',
                              TimePeriod.allTime,
                              accentColor,
                            ),
                            const SizedBox(width: 12),
                            _buildCustomDateChip(
                              accentColor,
                              textPrimary,
                              textSecondary,
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),

                      // More Filters - Interactive
                      GestureDetector(
                        onTap: () {
                          setState(() {
                            _showAdvancedFilters = !_showAdvancedFilters;
                          });
                        },
                        child: Row(
                          children: [
                            Icon(
                              Icons.filter_list,
                              color: textSecondary,
                              size: 16,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'More Filters',
                              style: GoogleFonts.inter(
                                color: textSecondary,
                                fontSize: 14,
                              ),
                            ),
                            const Spacer(),
                            Icon(
                              _showAdvancedFilters
                                  ? Icons.keyboard_arrow_up
                                  : Icons.keyboard_arrow_down,
                              color: textSecondary,
                            ),
                          ],
                        ),
                      ),

                      // Transaction Type Filter (shown when expanded)
                      if (_showAdvancedFilters) ...[
                        const SizedBox(height: 12),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _buildTypeFilterChip(
                                'All',
                                TransactionTypeFilter.all,
                                accentColor,
                              ),
                              const SizedBox(width: 8),
                              _buildTypeFilterChip(
                                'Income',
                                TransactionTypeFilter.income,
                                Colors.green,
                              ),
                              const SizedBox(width: 8),
                              _buildTypeFilterChip(
                                'Expense',
                                TransactionTypeFilter.expense,
                                Colors.red,
                              ),
                              const SizedBox(width: 8),
                              _buildTypeFilterChip(
                                'Credit',
                                TransactionTypeFilter.credit,
                                Colors.blue,
                              ),
                              const SizedBox(width: 8),
                              _buildTypeFilterChip(
                                'Transfer',
                                TransactionTypeFilter.transfer,
                                Colors.orange,
                              ),
                            ],
                          ),
                        ),
                      ],

                      const SizedBox(height: 16),

                      // Main Summary Card
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: cardColor,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Total',
                                  style: GoogleFonts.inter(
                                    color: textSecondary,
                                    fontSize: 14,
                                  ),
                                ),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.receipt_long,
                                      color: textSecondary,
                                      size: 16,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '$txCount transactions',
                                      style: GoogleFonts.inter(
                                        color: textSecondary,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '₹${totalSpent.toStringAsFixed(0)}',
                              style: GoogleFonts.inter(
                                color: textPrimary,
                                fontSize: 32,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 24),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Average',
                                      style: GoogleFonts.inter(
                                        color: textSecondary,
                                        fontSize: 12,
                                      ),
                                    ),
                                    Text(
                                      '₹${average.toStringAsFixed(2)}',
                                      style: GoogleFonts.inter(
                                        color: textPrimary,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.pie_chart,
                                      color: Colors.blue,
                                      size: 16,
                                    ),
                                    const SizedBox(width: 4),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          'Others',
                                          style: GoogleFonts.inter(
                                            color: textSecondary,
                                            fontSize: 10,
                                          ),
                                        ),
                                        Text(
                                          '100% of total',
                                          style: GoogleFonts.inter(
                                            color: textSecondary,
                                            fontSize: 10,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),

                      // Spending by Category
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: cardColor,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Spending by Category',
                              style: GoogleFonts.inter(
                                color: textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 16),
                            if (categorySpending.isEmpty)
                              Text(
                                'No spending data',
                                style: GoogleFonts.inter(color: textSecondary),
                              )
                            else
                              ...categorySpending
                                  .take(5)
                                  .map(
                                    (cat) => Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: 12.0,
                                      ),
                                      child: Column(
                                        children: [
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              Text(
                                                cat.category,
                                                style: GoogleFonts.inter(
                                                  color: textPrimary,
                                                  fontSize: 14,
                                                ),
                                              ),
                                              Row(
                                                children: [
                                                  Text(
                                                    '${cat.percentage.toStringAsFixed(0)}%',
                                                    style: GoogleFonts.inter(
                                                      color: textSecondary,
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Text(
                                                    '₹${cat.amount.toStringAsFixed(0)}',
                                                    style: GoogleFonts.inter(
                                                      color: textPrimary,
                                                      fontSize: 14,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          LinearProgressIndicator(
                                            value: cat.percentage / 100,
                                            backgroundColor: isDark
                                                ? Colors.grey[800]
                                                : Colors.grey[200],
                                            valueColor:
                                                AlwaysStoppedAnimation<Color>(
                                                  isDark
                                                      ? Colors.grey
                                                      : AppTheme.primaryColor,
                                                ),
                                            minHeight: 6,
                                            borderRadius: BorderRadius.circular(
                                              3,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),

                      Text(
                        'Top Merchants',
                        style: GoogleFonts.inter(
                          color: textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 12),

                      if (topMerchants.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: cardColor,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            'No merchant data',
                            style: GoogleFonts.inter(color: textSecondary),
                          ),
                        )
                      else
                        ...topMerchants.entries.map((entry) {
                          final merchantName = entry.key;
                          final amount = entry.value[0] as double;
                          final count = entry.value[1] as int;
                          final isRecurring = entry.value[2] as bool;

                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: cardColor,
                              borderRadius: BorderRadius.circular(16),
                              border: isRecurring
                                  ? Border.all(
                                      color: Colors.orange.withValues(
                                        alpha: 0.3,
                                      ),
                                      width: 1.5,
                                    )
                                  : null,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: isRecurring
                                        ? Colors.orange.withValues(alpha: 0.1)
                                        : (isDark
                                              ? const Color(0xFF333333)
                                              : Colors.grey[200]),
                                  ),
                                  child: Icon(
                                    isRecurring ? Icons.sync : Icons.store,
                                    color: isRecurring
                                        ? Colors.orange
                                        : (isDark
                                              ? Colors.white
                                              : AppTheme.primaryColor),
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        merchantName,
                                        style: GoogleFonts.inter(
                                          color: textPrimary,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w500,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                        maxLines: 1,
                                      ),
                                      const SizedBox(height: 2),
                                      Row(
                                        children: [
                                          Text(
                                            '$count transaction${count > 1 ? 's' : ''}',
                                            style: GoogleFonts.inter(
                                              color: textSecondary,
                                              fontSize: 12,
                                            ),
                                          ),
                                          if (isRecurring) ...[
                                            const SizedBox(width: 8),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 2,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: Colors.orange.withValues(
                                                  alpha: 0.1,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                              ),
                                              child: Text(
                                                'Subscription',
                                                style: GoogleFonts.inter(
                                                  color: Colors.orange,
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '₹${amount.toStringAsFixed(0)}',
                                  style: GoogleFonts.inter(
                                    color: textPrimary,
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),

                      const SizedBox(height: 80),
                    ],
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }

  Widget _buildFilterChip(String label, TimePeriod period, Color? activeColor) {
    final isSelected = _selectedPeriod == period;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return GestureDetector(
      onTap: () => setState(() => _selectedPeriod = period),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark
                    ? const Color(0xFF2C3E50)
                    : activeColor?.withOpacity(0.1))
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected
                ? (activeColor ?? Colors.blue)
                : theme.dividerColor,
          ),
        ),
        child: Text(
          label,
          style: GoogleFonts.inter(
            color: isSelected
                ? (isDark ? const Color(0xFF64B5F6) : activeColor)
                : theme.textTheme.bodySmall?.color,
            fontSize: 13,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
      ),
    );
  }

  /// Custom date range picker chip
  Widget _buildCustomDateChip(
    Color? activeColor,
    Color? textPrimary,
    Color? textSecondary,
  ) {
    final isSelected = _selectedPeriod == TimePeriod.custom;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    String label = 'Custom';
    if (_customDateRange != null && isSelected) {
      final start = _customDateRange!.start;
      final end = _customDateRange!.end;
      label = '${start.day}/${start.month} - ${end.day}/${end.month}';
    }

    return GestureDetector(
      onTap: () async {
        final picked = await showDateRangePicker(
          context: context,
          firstDate: DateTime(2020),
          lastDate: DateTime.now(),
          initialDateRange:
              _customDateRange ??
              DateTimeRange(
                start: DateTime.now().subtract(const Duration(days: 30)),
                end: DateTime.now(),
              ),
        );

        if (picked != null) {
          setState(() {
            _customDateRange = picked;
            _selectedPeriod = TimePeriod.custom;
          });
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark
                    ? const Color(0xFF2C3E50)
                    : activeColor?.withOpacity(0.1))
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected
                ? (activeColor ?? Colors.blue)
                : theme.dividerColor,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.calendar_today,
              size: 14,
              color: isSelected
                  ? (isDark ? const Color(0xFF64B5F6) : activeColor)
                  : textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: GoogleFonts.inter(
                color: isSelected
                    ? (isDark ? const Color(0xFF64B5F6) : activeColor)
                    : theme.textTheme.bodySmall?.color,
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Transaction type filter chip
  Widget _buildTypeFilterChip(
    String label,
    TransactionTypeFilter type,
    Color activeColor,
  ) {
    final isSelected = _transactionTypeFilter == type;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return GestureDetector(
      onTap: () => setState(() => _transactionTypeFilter = type),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? activeColor.withOpacity(isDark ? 0.3 : 0.15)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? activeColor : theme.dividerColor,
          ),
        ),
        child: Text(
          label,
          style: GoogleFonts.inter(
            color: isSelected ? activeColor : theme.textTheme.bodySmall?.color,
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}
