import 'dart:math';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/transaction_model.dart';
import '../providers/transaction_provider.dart';
import '../services/amount_privacy_service.dart';
import '../services/database_helper.dart';
import '../services/smart_ledger_service.dart';
import 'transaction_detail_screen.dart';

class EmergencyRunwaySnapshot {
  final double liquidBalance;
  final double avgMonthlyBurn;
  final double runwayMonths;
  final bool hasBalances;

  const EmergencyRunwaySnapshot({
    required this.liquidBalance,
    required this.avgMonthlyBurn,
    required this.runwayMonths,
    required this.hasBalances,
  });

  /// Pure computation over trailing [lookbackDays] days (default 90 days)
  /// avoiding fabricated burn numbers when spend is zero.
  static EmergencyRunwaySnapshot calculate({
    required List<Transaction> transactions,
    required double liquidBalance,
    required bool hasBalances,
    DateTime? now,
    int lookbackDays = 90,
  }) {
    final refNow = now ?? DateTime.now();
    final cutoff = refNow.subtract(Duration(days: lookbackDays));
    final totalSpend = transactions
        .where(
          (t) =>
              SmartLedgerService.countsInAnalytics(t) &&
              (t.type == TransactionType.expense ||
                  t.type == TransactionType.credit) &&
              !t.date.isBefore(cutoff) &&
              !t.date.isAfter(refNow.add(const Duration(days: 1))),
        )
        .fold(0.0, (s, t) => s + t.amount);

    final monthlyBurn = totalSpend / (lookbackDays / 30.0);
    final months = (hasBalances && monthlyBurn > 0)
        ? (liquidBalance / monthlyBurn).clamp(0.0, 999.0).toDouble()
        : 0.0;

    return EmergencyRunwaySnapshot(
      liquidBalance: liquidBalance,
      avgMonthlyBurn: monthlyBurn,
      runwayMonths: months,
      hasBalances: hasBalances,
    );
  }
}

class SpendingCalendarEngine {
  static Map<int, double> dailySpendMap({
    required List<Transaction> transactions,
    required int year,
    required int month,
  }) {
    final totals = <int, double>{};
    for (final t in transactions) {
      if (!SmartLedgerService.countsInAnalytics(t)) continue;
      if (t.type != TransactionType.expense &&
          t.type != TransactionType.credit) {
        continue;
      }
      if (t.date.year == year && t.date.month == month) {
        totals[t.date.day] = (totals[t.date.day] ?? 0.0) + t.amount;
      }
    }
    return totals;
  }

  static Future<EmergencyRunwaySnapshot> loadRunway({DateTime? now}) async {
    final db = await DatabaseHelper.instance.database;
    final accounts = await db.query(
      'accounts',
      where: "is_active = 1 AND account_type IN ('Savings', 'Current', 'Cash')",
    );
    double liquid = 0.0;
    bool hasBal = false;
    for (final a in accounts) {
      final bal = (a['current_balance'] as num?)?.toDouble();
      if (bal != null) {
        hasBal = true;
        liquid += bal;
      }
    }
    final txns = await DatabaseHelper.instance.readAllTransactions();
    return EmergencyRunwaySnapshot.calculate(
      transactions: txns,
      liquidBalance: liquid,
      hasBalances: hasBal,
      now: now,
    );
  }
}

class SpendingCalendarScreen extends StatefulWidget {
  const SpendingCalendarScreen({super.key});

  @override
  State<SpendingCalendarScreen> createState() => _SpendingCalendarScreenState();
}

class _SpendingCalendarScreenState extends State<SpendingCalendarScreen> {
  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const saffron = Color(0xFFD97706);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);

  DateTime _visibleMonth = DateTime(DateTime.now().year, DateTime.now().month);
  int _selectedDay = DateTime.now().day;

  String _fmt(double v) => AmountPrivacyService.instance.maskText(
    '₹${NumberFormat('#,##,##0.##').format(v)}',
  );

  @override
  Widget build(BuildContext context) {
    final daysInMonth = DateTime(
      _visibleMonth.year,
      _visibleMonth.month + 1,
      0,
    ).day;
    if (_selectedDay > daysInMonth) _selectedDay = daysInMonth;
    final firstWeekdayOffset =
        DateTime(_visibleMonth.year, _visibleMonth.month, 1).weekday % 7;

    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        title: const Text(
          'Spending Calendar',
          style: TextStyle(
            color: textDark,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
        backgroundColor: canvasBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: textDark),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: ListenableBuilder(
        listenable: AmountPrivacyService.instance,
        builder: (context, _) => Consumer<TransactionProvider>(
          builder: (context, provider, _) {
            final allTxns = provider.transactions;
            final dayTotals = SpendingCalendarEngine.dailySpendMap(
              transactions: allTxns,
              year: _visibleMonth.year,
              month: _visibleMonth.month,
            );
            final maxSpend = dayTotals.values.fold(1.0, max);
            final monthTotal = dayTotals.values.fold(0.0, (a, b) => a + b);

            final selectedDayTxns = allTxns
                .where(
                  (t) =>
                      !t.isDeleted &&
                      t.date.year == _visibleMonth.year &&
                      t.date.month == _visibleMonth.month &&
                      t.date.day == _selectedDay,
                )
                .toList();

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Month Header
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: cardBg,
                    border: Border.all(color: borderColor),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.chevron_left, color: textDark),
                        onPressed: () => setState(() {
                          _visibleMonth = DateTime(
                            _visibleMonth.year,
                            _visibleMonth.month - 1,
                          );
                        }),
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            Text(
                              DateFormat('MMMM yyyy').format(_visibleMonth),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: textDark,
                              ),
                            ),
                            Text(
                              'Monthly Spend: ${_fmt(monthTotal)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: heroGreen,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.chevron_right, color: textDark),
                        onPressed: () => setState(() {
                          _visibleMonth = DateTime(
                            _visibleMonth.year,
                            _visibleMonth.month + 1,
                          );
                        }),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                // Calendar Grid
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: cardBg,
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: ['S', 'M', 'T', 'W', 'T', 'F', 'S']
                            .map(
                              (d) => Expanded(
                                child: Center(
                                  child: Text(
                                    d,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: textMuted,
                                    ),
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                      ),
                      const SizedBox(height: 6),
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 7,
                              mainAxisSpacing: 4,
                              crossAxisSpacing: 4,
                            ),
                        itemCount: firstWeekdayOffset + daysInMonth,
                        itemBuilder: (context, idx) {
                          if (idx < firstWeekdayOffset) {
                            return const SizedBox.shrink();
                          }
                          final day = idx - firstWeekdayOffset + 1;
                          final spend = dayTotals[day] ?? 0.0;
                          final intensity = spend > 0
                              ? (spend / maxSpend).clamp(0.15, 1.0)
                              : 0.0;
                          final isSelected = day == _selectedDay;

                          final bg = spend <= 0
                              ? canvasBg
                              : intensity > 0.7
                              ? const Color(0xFFFCA5A5)
                              : intensity > 0.35
                              ? const Color(0xFFFDE68A)
                              : const Color(0xFFDEE7DF);

                          return InkWell(
                            onTap: () => setState(() => _selectedDay = day),
                            child: Container(
                              decoration: BoxDecoration(
                                color: bg,
                                border: Border.all(
                                  color: isSelected ? heroGreen : borderColor,
                                  width: isSelected ? 2.0 : 0.8,
                                ),
                              ),
                              child: Center(
                                child: Text(
                                  '$day',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: isSelected || spend > 0
                                        ? FontWeight.w800
                                        : FontWeight.w500,
                                    color: textDark,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                Text(
                  'DAY $_selectedDay · ${_fmt(dayTotals[_selectedDay] ?? 0)}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: textMuted,
                  ),
                ),
                const SizedBox(height: 8),

                if (selectedDayTxns.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cardBg,
                      border: Border.all(color: borderColor),
                    ),
                    child: const Text(
                      'Zero spend day.',
                      style: TextStyle(
                        fontSize: 13,
                        color: heroGreen,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  )
                else
                  ...selectedDayTxns.map(
                    (t) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Material(
                        color: cardBg,
                        shape: const Border.fromBorderSide(
                          BorderSide(color: borderColor),
                        ),
                        child: ListTile(
                          dense: true,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  TransactionDetailScreen(transaction: t),
                            ),
                          ),
                          title: Text(
                            t.merchantName,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          subtitle: Text(
                            t.category,
                            style: const TextStyle(
                              fontSize: 11,
                              color: textMuted,
                            ),
                          ),
                          trailing: Text(
                            _fmt(t.amount),
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: t.type == TransactionType.income
                                  ? heroGreen
                                  : saffron,
                            ),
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
    );
  }
}
