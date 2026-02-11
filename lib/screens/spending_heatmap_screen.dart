import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../providers/transaction_provider.dart';
import '../models/transaction_model.dart';
import '../widgets/performance_widgets.dart';
import '../services/user_preferences_service.dart';

/// GitHub-style spending heatmap calendar
/// Shows daily spending intensity at a glance
class SpendingHeatmapScreen extends StatefulWidget {
  const SpendingHeatmapScreen({super.key});

  @override
  State<SpendingHeatmapScreen> createState() => _SpendingHeatmapScreenState();
}

class _SpendingHeatmapScreenState extends State<SpendingHeatmapScreen> {
  int _selectedYear = DateTime.now().year;
  int _selectedMonth = DateTime.now().month;
  Map<String, double> _dailySpending = {};
  bool _isLoading = true;
  String? _selectedDayKey;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final provider = Provider.of<TransactionProvider>(context, listen: false);
    await provider.loadTransactions();
    final txns = provider.transactions;

    final Map<String, double> daily = {};
    for (final t in txns) {
      if (t.type == TransactionType.expense) {
        final key = DateFormat('yyyy-MM-dd').format(t.date);
        daily[key] = (daily[key] ?? 0) + t.amount;
      }
    }

    if (mounted) {
      setState(() {
        _dailySpending = daily;
        _isLoading = false;
      });
    }
  }

  double get _maxDailySpend {
    if (_dailySpending.isEmpty) return 1;
    return _dailySpending.values.reduce((a, b) => a > b ? a : b);
  }

  double get _monthlyTotal {
    double total = 0;
    final daysInMonth = DateTime(_selectedYear, _selectedMonth + 1, 0).day;
    for (int d = 1; d <= daysInMonth; d++) {
      final key =
          '${_selectedYear}-${_selectedMonth.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
      total += _dailySpending[key] ?? 0;
    }
    return total;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Spending Heatmap')),
      body: _isLoading
          ? const Padding(
              padding: EdgeInsets.all(24),
              child: ShimmerList(itemCount: 8),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                // Month/Year selector
                FadeSlideIn(child: _buildMonthSelector(cs)),
                const SizedBox(height: 16),

                // Month summary
                FadeSlideIn(
                  delay: const Duration(milliseconds: 100),
                  child: _buildMonthSummary(cs),
                ),
                const SizedBox(height: 20),

                // Heatmap grid
                FadeSlideIn(
                  delay: const Duration(milliseconds: 200),
                  child: _buildHeatmapGrid(cs),
                ),
                const SizedBox(height: 16),

                // Legend
                FadeSlideIn(
                  delay: const Duration(milliseconds: 250),
                  child: _buildLegend(cs),
                ),
                const SizedBox(height: 20),

                // Selected day details
                if (_selectedDayKey != null)
                  FadeSlideIn(
                    delay: const Duration(milliseconds: 300),
                    child: _buildDayDetail(cs),
                  ),

                const SizedBox(height: 20),

                // Year overview
                FadeSlideIn(
                  delay: const Duration(milliseconds: 350),
                  child: _buildYearOverview(cs),
                ),
              ],
            ),
    );
  }

  Widget _buildMonthSelector(ColorScheme cs) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton(
          icon: const Icon(Icons.chevron_left_rounded),
          onPressed: () {
            setState(() {
              _selectedMonth--;
              if (_selectedMonth < 1) {
                _selectedMonth = 12;
                _selectedYear--;
              }
              _selectedDayKey = null;
            });
          },
        ),
        BounceTap(
          onTap: () => _pickMonth(cs),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            decoration: BoxDecoration(
              color: cs.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              DateFormat(
                'MMMM yyyy',
              ).format(DateTime(_selectedYear, _selectedMonth)),
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 16,
                color: cs.primary,
              ),
            ),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.chevron_right_rounded),
          onPressed: () {
            final now = DateTime.now();
            if (_selectedYear < now.year ||
                (_selectedYear == now.year && _selectedMonth < now.month)) {
              setState(() {
                _selectedMonth++;
                if (_selectedMonth > 12) {
                  _selectedMonth = 1;
                  _selectedYear++;
                }
                _selectedDayKey = null;
              });
            }
          },
        ),
      ],
    );
  }

  void _pickMonth(ColorScheme cs) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(_selectedYear, _selectedMonth),
      firstDate: DateTime(now.year - 3),
      lastDate: now,
      initialDatePickerMode: DatePickerMode.year,
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedYear = picked.year;
        _selectedMonth = picked.month;
        _selectedDayKey = null;
      });
    }
  }

  Widget _buildMonthSummary(ColorScheme cs) {
    final total = _monthlyTotal;
    final daysInMonth = DateTime(_selectedYear, _selectedMonth + 1, 0).day;
    int activeDays = 0;
    double maxDay = 0;
    String maxDayName = '';

    for (int d = 1; d <= daysInMonth; d++) {
      final key =
          '${_selectedYear}-${_selectedMonth.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
      final amount = _dailySpending[key] ?? 0;
      if (amount > 0) activeDays++;
      if (amount > maxDay) {
        maxDay = amount;
        maxDayName = DateFormat(
          'MMM d',
        ).format(DateTime(_selectedYear, _selectedMonth, d));
      }
    }

    return GlassCard(
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _statItem(
                'Total Spent',
                '${CurrencyHelper.symbol}${_formatCompact(total)}',
                cs,
              ),
              Container(
                height: 40,
                width: 1,
                color: cs.outline.withValues(alpha: 0.15),
              ),
              _statItem('Active Days', '$activeDays/$daysInMonth', cs),
              Container(
                height: 40,
                width: 1,
                color: cs.outline.withValues(alpha: 0.15),
              ),
              _statItem(
                'Avg/Day',
                '${CurrencyHelper.symbol}${activeDays > 0 ? _formatCompact(total / activeDays) : '0'}',
                cs,
              ),
            ],
          ),
          if (maxDay > 0) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFE74C3C).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('🔥', style: TextStyle(fontSize: 14)),
                  const SizedBox(width: 6),
                  Text(
                    'Heaviest: $maxDayName — ${CurrencyHelper.symbol}${_formatCompact(maxDay)}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: cs.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _statItem(String label, String value, ColorScheme cs) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: cs.onSurface,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: cs.onSurface.withValues(alpha: 0.5),
          ),
        ),
      ],
    );
  }

  Widget _buildHeatmapGrid(ColorScheme cs) {
    final daysInMonth = DateTime(_selectedYear, _selectedMonth + 1, 0).day;
    final firstDayWeekday = DateTime(_selectedYear, _selectedMonth, 1).weekday;
    // Monday = 1, Sunday = 7

    final cells = <Widget>[];
    // Header row
    for (final day in ['M', 'T', 'W', 'T', 'F', 'S', 'S']) {
      cells.add(
        Center(
          child: Text(
            day,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: cs.onSurface.withValues(alpha: 0.4),
            ),
          ),
        ),
      );
    }

    // Empty cells before first day
    for (int i = 1; i < firstDayWeekday; i++) {
      cells.add(const SizedBox());
    }

    // Day cells
    for (int d = 1; d <= daysInMonth; d++) {
      final key =
          '${_selectedYear}-${_selectedMonth.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
      final amount = _dailySpending[key] ?? 0;
      final intensity = _maxDailySpend > 0
          ? (amount / _maxDailySpend).clamp(0.0, 1.0)
          : 0.0;
      final isSelected = key == _selectedDayKey;
      final isToday =
          DateTime(_selectedYear, _selectedMonth, d).day ==
              DateTime.now().day &&
          _selectedMonth == DateTime.now().month &&
          _selectedYear == DateTime.now().year;

      cells.add(
        GestureDetector(
          onTap: () => setState(() => _selectedDayKey = key),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            margin: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              color: amount > 0
                  ? _heatColor(intensity, cs)
                  : cs.outline.withValues(alpha: 0.06),
              border: Border.all(
                color: isSelected
                    ? cs.primary
                    : isToday
                    ? cs.secondary.withValues(alpha: 0.5)
                    : Colors.transparent,
                width: isSelected ? 2 : 1,
              ),
            ),
            child: Center(
              child: Text(
                '$d',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
                  color: intensity > 0.6
                      ? Colors.white
                      : cs.onSurface.withValues(alpha: 0.6),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return RepaintBoundary(
      child: GridView.count(
        crossAxisCount: 7,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        childAspectRatio: 1.1,
        children: cells,
      ),
    );
  }

  Color _heatColor(double intensity, ColorScheme cs) {
    // Green (low) → Yellow → Orange → Red (high)
    if (intensity <= 0.25) {
      return Color.lerp(
        cs.primary.withValues(alpha: 0.2),
        cs.primary.withValues(alpha: 0.5),
        intensity * 4,
      )!;
    } else if (intensity <= 0.5) {
      return Color.lerp(
        cs.primary.withValues(alpha: 0.5),
        const Color(0xFFF1C40F),
        (intensity - 0.25) * 4,
      )!;
    } else if (intensity <= 0.75) {
      return Color.lerp(
        const Color(0xFFF1C40F),
        const Color(0xFFE67E22),
        (intensity - 0.5) * 4,
      )!;
    } else {
      return Color.lerp(
        const Color(0xFFE67E22),
        const Color(0xFFE74C3C),
        (intensity - 0.75) * 4,
      )!;
    }
  }

  Widget _buildLegend(ColorScheme cs) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'Less',
          style: TextStyle(
            fontSize: 11,
            color: cs.onSurface.withValues(alpha: 0.5),
          ),
        ),
        const SizedBox(width: 6),
        for (final i in [0.0, 0.25, 0.5, 0.75, 1.0])
          Container(
            width: 16,
            height: 16,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(3),
              color: i == 0
                  ? cs.outline.withValues(alpha: 0.06)
                  : _heatColor(i, cs),
            ),
          ),
        const SizedBox(width: 6),
        Text(
          'More',
          style: TextStyle(
            fontSize: 11,
            color: cs.onSurface.withValues(alpha: 0.5),
          ),
        ),
      ],
    );
  }

  Widget _buildDayDetail(ColorScheme cs) {
    final amount = _dailySpending[_selectedDayKey!] ?? 0;
    final date = DateTime.parse(_selectedDayKey!);
    final dayName = DateFormat('EEEE, MMMM d').format(date);

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            dayName,
            style: TextStyle(fontWeight: FontWeight.w600, color: cs.onSurface),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                amount > 0
                    ? Icons.trending_down_rounded
                    : Icons.check_circle_outline,
                color: amount > 0 ? const Color(0xFFE74C3C) : cs.primary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                amount > 0
                    ? 'Spent ${CurrencyHelper.symbol}${_formatCompact(amount)}'
                    : 'No expenses!',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: amount > 0 ? const Color(0xFFE74C3C) : cs.primary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildYearOverview(ColorScheme cs) {
    // Mini heatmap for all 12 months
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$_selectedYear Overview',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(height: 16),
          GridView.count(
            crossAxisCount: 4,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: 2,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            children: List.generate(12, (i) {
              final month = i + 1;
              double monthTotal = 0;
              final daysInM = DateTime(_selectedYear, month + 1, 0).day;
              for (int d = 1; d <= daysInM; d++) {
                final key =
                    '$_selectedYear-${month.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
                monthTotal += _dailySpending[key] ?? 0;
              }

              final isCurrentMonth = month == _selectedMonth;

              return BounceTap(
                onTap: () => setState(() {
                  _selectedMonth = month;
                  _selectedDayKey = null;
                }),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    color: isCurrentMonth
                        ? cs.primary.withValues(alpha: 0.15)
                        : cs.outline.withValues(alpha: 0.06),
                    border: Border.all(
                      color: isCurrentMonth ? cs.primary : Colors.transparent,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        DateFormat(
                          'MMM',
                        ).format(DateTime(_selectedYear, month)),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isCurrentMonth
                              ? cs.primary
                              : cs.onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                      Text(
                        monthTotal > 0
                            ? '${CurrencyHelper.symbol}${_formatCompact(monthTotal)}'
                            : '-',
                        style: TextStyle(
                          fontSize: 10,
                          color: cs.onSurface.withValues(alpha: 0.45),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  String _formatCompact(double amount) {
    if (amount >= 10000000)
      return '${(amount / 10000000).toStringAsFixed(1)}Cr';
    if (amount >= 100000) return '${(amount / 100000).toStringAsFixed(1)}L';
    if (amount >= 1000) return '${(amount / 1000).toStringAsFixed(1)}K';
    return amount.toStringAsFixed(0);
  }
}
