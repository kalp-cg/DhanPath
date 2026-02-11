import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:fl_chart/fl_chart.dart';
import '../providers/student_budget_provider.dart';
import '../providers/transaction_provider.dart';
import '../utils/category_icons.dart';
import '../services/user_preferences_service.dart';
import '../theme/app_theme.dart';
import 'quick_expense_screen.dart';
import 'monthly_report_screen.dart';

class StudentDashboardScreen extends StatefulWidget {
  const StudentDashboardScreen({super.key});

  @override
  State<StudentDashboardScreen> createState() => _StudentDashboardScreenState();
}

class _StudentDashboardScreenState extends State<StudentDashboardScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<StudentBudgetProvider>().loadCurrentMonth();
    });
  }

  String _fmt(double amount) {
    if (amount >= 100000) {
      return '${CurrencyHelper.symbol}${(amount / 100000).toStringAsFixed(1)}L';
    }
    if (amount >= 1000) {
      return '${CurrencyHelper.symbol}${NumberFormat('#,##,###').format(amount.round())}';
    }
    return '${CurrencyHelper.symbol}${amount.toStringAsFixed(amount == amount.roundToDouble() ? 0 : 2)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: Consumer<StudentBudgetProvider>(
        builder: (context, budget, _) {
          if (budget.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }

          return SafeArea(
            child: CustomScrollView(
              slivers: [
                // ── Header ──
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: cs.primary.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(
                            Icons.school_rounded,
                            color: cs.primary,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'STUDENT BUDGET',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: cs.outline,
                                  letterSpacing: 1.2,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                DateFormat('MMMM yyyy').format(DateTime.now()),
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: Icon(
                            Icons.assessment_rounded,
                            color: cs.onSurface,
                            size: 22,
                          ),
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const MonthlyReportScreen(),
                            ),
                          ),
                          tooltip: 'Monthly Report',
                        ),
                      ],
                    ),
                  ),
                ),

                // ── Budget Overview Card ──
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                    child: _buildBudgetOverview(budget, cs, isDark),
                  ),
                ),

                // ── Quick Stats Row ──
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                    child: Row(
                      children: [
                        _buildStatChip(
                          '📊',
                          'Daily Avg',
                          _fmt(budget.dailyAverage),
                          cs.secondary,
                          isDark,
                        ),
                        const SizedBox(width: 12),
                        _buildStatChip(
                          '🎯',
                          'Safe to Spend',
                          _fmt(budget.suggestedDailySpend),
                          cs.primary,
                          isDark,
                        ),
                        const SizedBox(width: 12),
                        _buildStatChip(
                          '🏆',
                          'Top Spend',
                          budget.topCategory,
                          const Color(0xFFE67E22),
                          isDark,
                        ),
                      ],
                    ),
                  ),
                ),

                // ── Quick Actions ──
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                    child: Text(
                      'QUICK ACTIONS',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: cs.outline,
                        letterSpacing: 1.0,
                      ),
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                    child: Row(
                      children: [
                        _buildActionCard(
                          Icons.add_rounded,
                          'Quick Expense',
                          'Log in 2 taps',
                          cs.primary,
                          isDark,
                          () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const QuickExpenseScreen(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        _buildActionCard(
                          Icons.tune_rounded,
                          'Set Budget',
                          'Per category',
                          cs.secondary,
                          isDark,
                          () => _showSetBudgetSheet(context, budget),
                        ),
                      ],
                    ),
                  ),
                ),

                // ── Category Breakdown ──
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
                    child: Text(
                      'SPENDING BY CATEGORY',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: cs.outline,
                        letterSpacing: 1.0,
                      ),
                    ),
                  ),
                ),

                if (budget.categorySpending.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(40),
                      child: Column(
                        children: [
                          Icon(
                            Icons.pie_chart_outline_rounded,
                            size: 48,
                            color: cs.outline.withOpacity(0.3),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'No expenses yet this month',
                            style: TextStyle(color: cs.outline),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Start tracking to see your breakdown',
                            style: TextStyle(
                              color: cs.outline.withOpacity(0.6),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  SliverToBoxAdapter(
                    child: _buildCategoryBreakdown(budget, cs, isDark),
                  ),

                // ── Budget Alerts ──
                if (budget.overBudgetCategories.isNotEmpty) ...[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                      child: Row(
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            size: 16,
                            color: cs.error,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'OVER BUDGET',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: cs.error,
                              letterSpacing: 1.0,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SliverList(
                    delegate: SliverChildBuilderDelegate((context, index) {
                      final entry = budget.overBudgetCategories[index];
                      final budgetAmt = budget.categoryBudgets[entry.key] ?? 0;
                      final overBy = entry.value - budgetAmt;
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 4,
                        ),
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: cs.error.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: cs.error.withOpacity(0.2),
                            ),
                          ),
                          child: Row(
                            children: [
                              Text(
                                CategoryIcons.getIcon(entry.key),
                                style: const TextStyle(fontSize: 24),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      entry.key,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    Text(
                                      'Over by ${_fmt(overBy)}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: cs.error,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                '${_fmt(entry.value)} / ${_fmt(budgetAmt)}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: cs.error,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }, childCount: budget.overBudgetCategories.length),
                  ),
                ],

                const SliverToBoxAdapter(child: SizedBox(height: 100)),
              ],
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const QuickExpenseScreen()),
        ),
        backgroundColor: cs.primaryContainer,
        foregroundColor: cs.onPrimaryContainer,
        icon: const Icon(Icons.add),
        label: const Text('Quick Expense'),
      ),
    );
  }

  // ── Budget Overview Card ──
  Widget _buildBudgetOverview(
    StudentBudgetProvider budget,
    ColorScheme cs,
    bool isDark,
  ) {
    final percentUsed = budget.spentPercent;
    final progressColor = percentUsed > 0.9
        ? cs.error
        : percentUsed > 0.7
        ? const Color(0xFFF39C12)
        : cs.primary;

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [const Color(0xFF1A1F2E), const Color(0xFF0D1117)]
              : [cs.primary.withOpacity(0.06), cs.primary.withOpacity(0.02)],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark
              ? cs.primary.withOpacity(0.15)
              : cs.primary.withOpacity(0.1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Monthly Budget',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: cs.onSurface.withOpacity(0.6),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: progressColor.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  budget.monthlyBudget > 0
                      ? '${(percentUsed * 100).toStringAsFixed(0)}% used'
                      : 'No budget set',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: progressColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                _fmt(budget.totalSpent),
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  color: cs.onSurface,
                  letterSpacing: -0.5,
                ),
              ),
              if (budget.monthlyBudget > 0) ...[
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '/ ${_fmt(budget.monthlyBudget)}',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: cs.onSurface.withOpacity(0.4),
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (budget.monthlyBudget > 0) ...[
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: percentUsed,
                minHeight: 8,
                backgroundColor: isDark
                    ? Colors.white.withOpacity(0.08)
                    : cs.primary.withOpacity(0.1),
                valueColor: AlwaysStoppedAnimation(progressColor),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Remaining: ${_fmt(budget.remaining.clamp(0, double.infinity))}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurface.withOpacity(0.6),
                  ),
                ),
                Text(
                  '${DateTime(DateTime.now().year, DateTime.now().month + 1, 0).day - DateTime.now().day} days left',
                  style: TextStyle(
                    fontSize: 12,
                    color: cs.onSurface.withOpacity(0.4),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ── Stat Chip ──
  Widget _buildStatChip(
    String emoji,
    String label,
    String value,
    Color color,
    bool isDark,
  ) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isDark ? cs.surface : color.withOpacity(0.05),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark
                ? Colors.white.withOpacity(0.06)
                : color.withOpacity(0.1),
          ),
        ),
        child: Column(
          children: [
            Text(emoji, style: const TextStyle(fontSize: 20)),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                color: cs.onSurface.withOpacity(0.5),
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  // ── Action Card ──
  Widget _buildActionCard(
    IconData icon,
    String label,
    String subtitle,
    Color color,
    bool isDark,
    VoidCallback onTap,
  ) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: isDark ? cs.surface : color.withOpacity(0.05),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark
                  ? Colors.white.withOpacity(0.06)
                  : color.withOpacity(0.12),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withOpacity(isDark ? 0.2 : 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(height: 12),
              Text(
                label,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 11,
                  color: cs.onSurface.withOpacity(0.4),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Category Breakdown List ──
  Widget _buildCategoryBreakdown(
    StudentBudgetProvider budget,
    ColorScheme cs,
    bool isDark,
  ) {
    final sorted = budget.categorySpending.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final total = budget.totalSpent;

    return Column(
      children: sorted.map((entry) {
        final percent = total > 0 ? entry.value / total : 0.0;
        final catBudget = budget.categoryBudgets[entry.key];
        final isOver = catBudget != null && entry.value > catBudget;
        final color = isOver ? cs.error : cs.primary;

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark ? cs.surface : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark
                    ? Colors.white.withOpacity(0.06)
                    : const Color(0xFFF0F0F0),
              ),
            ),
            child: Row(
              children: [
                Text(
                  CategoryIcons.getIcon(entry.key),
                  style: const TextStyle(fontSize: 28),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.key,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: percent,
                          minHeight: 5,
                          backgroundColor: isDark
                              ? Colors.white.withOpacity(0.06)
                              : Colors.grey.withOpacity(0.1),
                          valueColor: AlwaysStoppedAnimation(color),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      _fmt(entry.value),
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: color,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      '${(percent * 100).toStringAsFixed(0)}%',
                      style: TextStyle(
                        fontSize: 11,
                        color: cs.onSurface.withOpacity(0.4),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  // ── Set Budget Bottom Sheet ──
  void _showSetBudgetSheet(BuildContext context, StudentBudgetProvider budget) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.7,
          maxChildSize: 0.9,
          minChildSize: 0.4,
          expand: false,
          builder: (_, scrollController) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: cs.outline.withOpacity(0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Set Category Budgets',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Set spending limits for each category',
                    style: TextStyle(color: cs.outline, fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: ListView.separated(
                      controller: scrollController,
                      itemCount: CategoryIcons.studentCategories.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, index) {
                        final cat = CategoryIcons.studentCategories[index];
                        final icon = CategoryIcons.getIcon(cat);
                        final currentBudget =
                            budget.categoryBudgets[cat]?.toStringAsFixed(0) ??
                            '';

                        return _BudgetCategoryRow(
                          category: cat,
                          icon: icon,
                          currentBudget: currentBudget,
                          onSave: (amount) {
                            budget.setCategoryBudget(cat, amount);
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

/// Row for setting per-category budget
class _BudgetCategoryRow extends StatefulWidget {
  final String category;
  final String icon;
  final String currentBudget;
  final ValueChanged<double> onSave;

  const _BudgetCategoryRow({
    required this.category,
    required this.icon,
    required this.currentBudget,
    required this.onSave,
  });

  @override
  State<_BudgetCategoryRow> createState() => _BudgetCategoryRowState();
}

class _BudgetCategoryRowState extends State<_BudgetCategoryRow> {
  late TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.currentBudget);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? cs.surface : Colors.grey.withOpacity(0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? Colors.white.withOpacity(0.06)
              : const Color(0xFFF0F0F0),
        ),
      ),
      child: Row(
        children: [
          Text(widget.icon, style: const TextStyle(fontSize: 24)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              widget.category,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          SizedBox(
            width: 100,
            child: TextField(
              controller: _controller,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: cs.primary,
              ),
              decoration: InputDecoration(
                hintText: '0',
                hintStyle: TextStyle(color: cs.outline.withOpacity(0.3)),
                prefixText: '${CurrencyHelper.symbol} ',
                prefixStyle: TextStyle(
                  color: cs.onSurface.withOpacity(0.5),
                  fontSize: 13,
                ),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 8,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: cs.outline.withOpacity(0.2)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: cs.outline.withOpacity(0.1)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: cs.primary),
                ),
              ),
              onSubmitted: (val) {
                final amount = double.tryParse(val);
                if (amount != null && amount > 0) {
                  widget.onSave(amount);
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}
