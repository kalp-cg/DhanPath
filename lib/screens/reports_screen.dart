import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';

import '../providers/transaction_provider.dart';
import '../models/transaction_model.dart';
import '../services/export_service.dart';
import 'tax_export_screen.dart';

class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key});

  String _formatAmount(double amount) {
    if (amount >= 100000) {
      return '${(amount / 100000).toStringAsFixed(1)}L';
    }
    if (amount >= 1000) {
      return NumberFormat('#,##,###').format(amount.round());
    }
    return amount.toStringAsFixed(amount == amount.roundToDouble() ? 0 : 2);
  }

  Future<void> _exportFile(BuildContext context, bool isPdf) async {
    HapticFeedback.mediumImpact();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Generating ${isPdf ? 'PDF statement' : 'CSV data'}...'),
        duration: const Duration(seconds: 2),
      ),
    );
    try {
      final exportService = ExportService();
      await exportService.exportTransactions(
        startDate: DateTime.now().subtract(const Duration(days: 90)),
        endDate: DateTime.now(),
        isPdf: isPdf,
      );
    } catch (e) {
      debugPrint('Export error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    const canvasBg = Color(0xFFF5F2EB);
    const cardBg = Color(0xFFFBFAF6);
    const heroGreen = Color(0xFF14532D);
    const saffronOrange = Color(0xFFD97706);
    const textDark = Color(0xFF1C1917);
    const textMuted = Color(0xFF66605B);
    const borderColor = Color(0xFFD9D3C5);

    final now = DateTime.now();
    final monthBadge = DateFormat('MMM').format(now).toUpperCase();

    return Scaffold(
      backgroundColor: canvasBg,
      body: SafeArea(
        child: Consumer<TransactionProvider>(
          builder: (context, provider, child) {
            final breakdown = provider.currentMonthBreakdown;
            final totalSpent = breakdown.expenses;

            // Group by category for current month
            final categoryMap = <String, double>{};
            final dailySpendMap = <int, double>{};
            final daysInMonth = DateTime(now.year, now.month + 1, 0).day;

            for (var t in provider.thisMonthTransactions) {
              if (t.type == TransactionType.expense && !t.isDeleted) {
                categoryMap[t.category] =
                    (categoryMap[t.category] ?? 0.0) + t.amount;
                dailySpendMap[t.date.day] =
                    (dailySpendMap[t.date.day] ?? 0.0) + t.amount;
              }
            }

            final sortedCategories = categoryMap.entries.toList()
              ..sort((a, b) => b.value.compareTo(a.value));

            // Top categories
            final topCats = sortedCategories.take(4).toList();

            // Find peak daily spend for heatmap scaling
            double maxDaySpend = 0.0;
            for (final v in dailySpendMap.values) {
              if (v > maxDaySpend) maxDaySpend = v;
            }

            // Real Month-over-Month comparison
            final lastMonthSpent = provider.lastMonthBreakdown.expenses;
            final prevMonthDate = DateTime(now.year, now.month - 1, 1);
            final prevMonthName = DateFormat(
              'MMM',
            ).format(prevMonthDate).toUpperCase();
            String compBadgeText = '';
            Color compBadgeBg = heroGreen;

            if (lastMonthSpent > 0 && totalSpent > 0) {
              final pct =
                  (((totalSpent - lastMonthSpent) / lastMonthSpent) * 100)
                      .round();
              if (pct > 0) {
                compBadgeText = '$pct% MORE THAN $prevMonthName';
                compBadgeBg = saffronOrange;
              } else if (pct < 0) {
                compBadgeText = '${pct.abs()}% LESS THAN $prevMonthName';
                compBadgeBg = heroGreen;
              } else {
                compBadgeText = 'SAME AS $prevMonthName';
                compBadgeBg = heroGreen;
              }
            } else if (totalSpent > 0) {
              compBadgeText = 'ACTIVE THIS MONTH';
              compBadgeBg = heroGreen;
            } else {
              compBadgeText = 'NO EXPENSES';
              compBadgeBg = textMuted;
            }

            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ─── 1. TOP BAR ───
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const Expanded(
                        child: Text(
                          'Reports',
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            color: textDark,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: cardBg,
                          border: Border.all(color: borderColor, width: 1.0),
                        ),
                        child: Text(
                          monthBadge,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: textDark,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 20),

                  // ─── 2. HERO BLACK SPENT THIS MONTH CARD ───
                  Container(
                    padding: const EdgeInsets.all(22),
                    color: textDark, // Deep Stone Black
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'SPENT THIS MONTH',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            Text(
                              '₹${_formatAmount(totalSpent)}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 32,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.5,
                              ),
                            ),
                            if (compBadgeText.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 5,
                                ),
                                color: compBadgeBg,
                                child: Text(
                                  compBadgeText,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 18),

                  // ─── 3. DAILY SPENDING HEATMAP GRID ───
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: cardBg,
                      border: Border.all(color: borderColor, width: 1.0),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'DAILY SPENDING',
                              style: TextStyle(
                                color: textMuted,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.8,
                              ),
                            ),
                            Text(
                              totalSpent > 0 ? '$daysInMonth DAYS' : 'NO SPEND',
                              style: const TextStyle(
                                color: textMuted,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // 7 columns grid for days in month
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 7,
                                mainAxisSpacing: 4,
                                crossAxisSpacing: 4,
                                childAspectRatio: 1.0,
                              ),
                          itemCount: daysInMonth,
                          itemBuilder: (ctx, i) {
                            final day = i + 1;
                            final spend = dailySpendMap[day] ?? 0.0;
                            Color cellColor;

                            if (spend == 0.0) {
                              cellColor = const Color(0xFFE8EDE6); // Zero spend
                            } else if (maxDaySpend > 0 &&
                                spend >= maxDaySpend * 0.85) {
                              cellColor =
                                  saffronOrange; // High peak anomaly day
                            } else if (maxDaySpend > 0 &&
                                spend >= maxDaySpend * 0.5) {
                              cellColor = heroGreen; // High spend
                            } else if (maxDaySpend > 0 &&
                                spend >= maxDaySpend * 0.25) {
                              cellColor = const Color(
                                0xFF6B9B7B,
                              ); // Medium spend
                            } else {
                              cellColor = const Color(0xFFB8D3BF); // Low spend
                            }

                            final isDarkCell =
                                cellColor == heroGreen ||
                                cellColor == saffronOrange;

                            return Container(
                              color: cellColor,
                              alignment: Alignment.center,
                              child: Text(
                                '$day',
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w600,
                                  color: isDarkCell ? Colors.white : textMuted,
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 18),

                  // ─── 4. CATEGORY BREAKDOWN BARS ───
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: cardBg,
                      border: Border.all(color: borderColor, width: 1.0),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'TOP CATEGORIES',
                          style: TextStyle(
                            color: textMuted,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (topCats.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 20),
                            child: Center(
                              child: Text(
                                'No categorized spending recorded this month',
                                style: TextStyle(
                                  color: textMuted,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          )
                        else
                          ...topCats.asMap().entries.map((entry) {
                            final idx = entry.key;
                            final e = entry.value;
                            return Padding(
                              padding: EdgeInsets.only(
                                bottom: idx < topCats.length - 1 ? 16 : 0,
                              ),
                              child: _buildReportCategoryRow(
                                e.key,
                                e.value,
                                totalSpent > 0 ? totalSpent : e.value,
                              ),
                            );
                          }),
                      ],
                    ),
                  ),

                  const SizedBox(height: 18),

                  // ─── 5. EXPORT BUTTONS (PDF & CSV) ───
                  Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => _exportFile(context, true),
                          child: Container(
                            height: 50,
                            color: heroGreen,
                            child: const Center(
                              child: Text(
                                'Export PDF',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: GestureDetector(
                          onTap: () => _exportFile(context, false),
                          child: Container(
                            height: 50,
                            decoration: BoxDecoration(
                              color: cardBg,
                              border: Border.all(color: textDark, width: 1.0),
                            ),
                            child: const Center(
                              child: Text(
                                'Export CSV',
                                style: TextStyle(
                                  color: textDark,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 12),

                  // ─── 6. FINANCIAL YEAR EXPORT LINK ───
                  GestureDetector(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const TaxExportScreen(),
                      ),
                    ),
                    child: Container(
                      height: 48,
                      decoration: BoxDecoration(
                        color: cardBg,
                        border: Border.all(color: heroGreen, width: 1.5),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.receipt_long_outlined,
                            size: 18,
                            color: heroGreen,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Financial Year Export',
                            style: TextStyle(
                              color: heroGreen,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildReportCategoryRow(String name, double spent, double totalRef) {
    const textDark = Color(0xFF1C1917);
    const heroGreen = Color(0xFF14532D);
    const trackColor = Color(0xFFE8EDE6);
    final ratio = totalRef > 0 ? (spent / totalRef).clamp(0.0, 1.0) : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              name,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: textDark,
              ),
            ),
            Text(
              '₹${_formatAmount(spent)}',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: textDark,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.zero,
          child: SizedBox(
            height: 8,
            child: Row(
              children: [
                Expanded(
                  flex: (ratio * 100).round().clamp(1, 100),
                  child: Container(color: heroGreen),
                ),
                if (ratio < 1.0)
                  Expanded(
                    flex: ((1.0 - ratio) * 100).round().clamp(1, 100),
                    child: Container(color: trackColor),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
