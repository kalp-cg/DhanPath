import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';

import '../providers/transaction_provider.dart';
import '../models/transaction_model.dart';
import '../services/amount_privacy_service.dart';
import '../services/export_service.dart';
import '../services/smart_ledger_service.dart';
import 'daily_boss_wrap_up_screen.dart';
import 'share_summary_screen.dart';
import 'spending_calendar_screen.dart';
import 'split_bills_screen.dart';
import 'tax_export_screen.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

enum ReportPeriod { thisMonth, lastMonth, last3Months, custom }

/// A report window: [start, end) plus the window it is compared against.
class ReportRange {
  final DateTime start;
  final DateTime end;
  final DateTime prevStart;
  final DateTime prevEnd;
  final String label;
  final String prevLabel;

  const ReportRange(
    this.start,
    this.end,
    this.prevStart,
    this.prevEnd,
    this.label,
    this.prevLabel,
  );

  static ReportRange of(
    ReportPeriod period,
    DateTime now, {
    DateTimeRange? custom,
  }) {
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final monthStart = DateTime(now.year, now.month, 1);
    final lastMonthStart = DateTime(now.year, now.month - 1, 1);
    String mon(DateTime d) => DateFormat('MMM').format(d).toUpperCase();
    switch (period) {
      case ReportPeriod.thisMonth:
        final lastDays = DateTime(now.year, now.month, 0).day;
        final sameDay = now.day < lastDays ? now.day : lastDays;
        return ReportRange(
          monthStart,
          tomorrow,
          lastMonthStart,
          DateTime(lastMonthStart.year, lastMonthStart.month, sameDay + 1),
          'THIS MONTH',
          mon(lastMonthStart),
        );
      case ReportPeriod.lastMonth:
        final before = DateTime(now.year, now.month - 2, 1);
        return ReportRange(
          lastMonthStart,
          monthStart,
          before,
          lastMonthStart,
          DateFormat('MMMM').format(lastMonthStart).toUpperCase(),
          mon(before),
        );
      case ReportPeriod.last3Months:
        final start = DateTime(now.year, now.month - 2, 1);
        return ReportRange(
          start,
          tomorrow,
          DateTime(now.year, now.month - 5, 1),
          DateTime(now.year, now.month - 5, 1).add(tomorrow.difference(start)),
          'LAST 3 MONTHS',
          'PREVIOUS 3 MONTHS',
        );
      case ReportPeriod.custom:
        final r = custom!;
        final start = DateTime(r.start.year, r.start.month, r.start.day);
        final end = DateTime(r.end.year, r.end.month, r.end.day + 1);
        final length = end.difference(start);
        final fmt = DateFormat('d MMM');
        return ReportRange(
          start,
          end,
          start.subtract(length),
          start,
          '${fmt.format(start)} – ${fmt.format(r.end)}'.toUpperCase(),
          'PREVIOUS ${length.inDays} DAYS',
        );
    }
  }

  bool contains(DateTime d) => !d.isBefore(start) && d.isBefore(end);
  bool inPrevious(DateTime d) => !d.isBefore(prevStart) && d.isBefore(prevEnd);
}

class _ReportsScreenState extends State<ReportsScreen> {
  EmergencyRunwaySnapshot? _runway;
  ReportPeriod _period = ReportPeriod.thisMonth;
  DateTimeRange? _customRange;

  ReportRange get _range =>
      ReportRange.of(_period, DateTime.now(), custom: _customRange);

  Future<void> _choosePeriod() async {
    HapticFeedback.selectionClick();
    const labels = {
      ReportPeriod.thisMonth: 'This month',
      ReportPeriod.lastMonth: 'Last month',
      ReportPeriod.last3Months: 'Last 3 months',
      ReportPeriod.custom: 'Custom range…',
    };
    final picked = await showModalBottomSheet<ReportPeriod>(
      context: context,
      backgroundColor: const Color(0xFFFBFAF6),
      shape: const RoundedRectangleBorder(),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 18, 20, 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'REPORT PERIOD',
                  style: TextStyle(
                    color: Color(0xFF66605B),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ),
            for (final e in labels.entries)
              ListTile(
                title: Text(
                  e.value,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                trailing: _period == e.key
                    ? const Icon(Icons.check, color: Color(0xFF14532D))
                    : null,
                onTap: () => Navigator.pop(ctx, e.key),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    if (picked == ReportPeriod.custom) {
      final now = DateTime.now();
      final range = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: now,
        initialDateRange:
            _customRange ??
            DateTimeRange(
              start: now.subtract(const Duration(days: 29)),
              end: now,
            ),
      );
      if (range == null || !mounted) return;
      setState(() {
        _customRange = range;
        _period = ReportPeriod.custom;
      });
    } else {
      setState(() => _period = picked);
    }
  }

  @override
  void initState() {
    super.initState();
    _loadRunway();
  }

  Future<void> _loadRunway() async {
    try {
      final r = await SpendingCalendarEngine.loadRunway();
      if (mounted) setState(() => _runway = r);
    } catch (_) {}
  }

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
      final range = _range;
      await exportService.exportTransactions(
        startDate: range.start,
        endDate: range.end.subtract(const Duration(milliseconds: 1)),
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

    final range = _range;

    return Scaffold(
      backgroundColor: canvasBg,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: AmountPrivacyService.instance,
          builder: (context, _) => Consumer<TransactionProvider>(
            builder: (context, provider, child) {
              var totalSpent = 0.0;
              var lastMonthSpent = 0.0;
              var expenseCount = 0;

              // Group by category, merchant, account, and weekday for current month
              final categoryMap = <String, double>{};
              final merchantMap = <String, double>{};
              final accountMap = <String, double>{};
              final weekdayMap = <int, double>{};
              final dailySpendMap = <DateTime, double>{};
              final days = <DateTime>[
                for (
                  var d = range.start;
                  d.isBefore(range.end);
                  d = DateTime(d.year, d.month, d.day + 1)
                )
                  d,
              ];

              for (final t in provider.allTransactions) {
                if (!SmartLedgerService.countsInAnalytics(t) ||
                    t.type != TransactionType.expense) {
                  continue;
                }
                if (range.inPrevious(t.date)) lastMonthSpent += t.amount;
                if (range.contains(t.date)) {
                  totalSpent += t.amount;
                  expenseCount++;
                  categoryMap[t.category] =
                      (categoryMap[t.category] ?? 0.0) + t.amount;
                  final merch = t.merchantName.trim().isEmpty
                      ? 'Other'
                      : t.merchantName.trim();
                  merchantMap[merch] = (merchantMap[merch] ?? 0.0) + t.amount;
                  final acc = t.bankName != null && t.bankName!.isNotEmpty
                      ? t.bankName!
                      : 'Manual / Other';
                  accountMap[acc] = (accountMap[acc] ?? 0.0) + t.amount;
                  weekdayMap[t.date.weekday] =
                      (weekdayMap[t.date.weekday] ?? 0.0) + t.amount;
                  final dayKey = DateTime(
                    t.date.year,
                    t.date.month,
                    t.date.day,
                  );
                  dailySpendMap[dayKey] =
                      (dailySpendMap[dayKey] ?? 0.0) + t.amount;
                }
              }

              final topMerchants = merchantMap.entries.toList()
                ..sort((a, b) => b.value.compareTo(a.value));
              final topAccounts = accountMap.entries.toList()
                ..sort((a, b) => b.value.compareTo(a.value));

              final sortedCategories = categoryMap.entries.toList()
                ..sort((a, b) => b.value.compareTo(a.value));

              // Top categories
              final topCats = sortedCategories.take(4).toList();

              // Find peak daily spend for heatmap scaling
              double maxDaySpend = 0.0;
              for (final v in dailySpendMap.values) {
                if (v > maxDaySpend) maxDaySpend = v;
              }

              // Comparison with the matching previous window
              final prevMonthName = range.prevLabel;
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
                compBadgeText = 'NOTHING IN $prevMonthName';
                compBadgeBg = heroGreen;
              } else {
                compBadgeText = 'NO EXPENSES';
                compBadgeBg = textMuted;
              }

              return SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 16,
                ),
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
                        Semantics(
                          button: true,
                          label: 'Report period: ${range.label}. Change',
                          excludeSemantics: true,
                          child: Material(
                            color: cardBg,
                            shape: const RoundedRectangleBorder(
                              side: BorderSide(color: borderColor, width: 1.0),
                            ),
                            child: InkWell(
                              onTap: _choosePeriod,
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(10, 7, 6, 7),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.calendar_today_outlined,
                                      size: 13,
                                      color: heroGreen,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      range.label,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                        color: textDark,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                    const Icon(
                                      Icons.arrow_drop_down,
                                      size: 18,
                                      color: textDark,
                                    ),
                                  ],
                                ),
                              ),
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
                          Text(
                            'SPENT · ${range.label}',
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
                                AmountPrivacyService.instance.maskText(
                                  '₹${_formatAmount(totalSpent)}',
                                ),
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
                    // Up to about three months; longer ranges would be too
                    // small to read.
                    if (days.length <= 93) ...[
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: cardBg,
                          border: Border.all(color: borderColor, width: 1.0),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              runSpacing: 4,
                              spacing: 8,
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
                                  totalSpent > 0
                                      ? '${days.length} DAYS'
                                      : 'NO SPEND',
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
                              itemCount: days.length,
                              itemBuilder: (ctx, i) {
                                final day = days[i].day;
                                final spend = dailySpendMap[days[i]] ?? 0.0;
                                Color cellColor;

                                if (spend == 0.0) {
                                  cellColor = const Color(
                                    0xFFE8EDE6,
                                  ); // Zero spend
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
                                  cellColor = const Color(
                                    0xFFB8D3BF,
                                  ); // Low spend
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
                                      color: isDarkCell
                                          ? Colors.white
                                          : textMuted,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 18),
                    ],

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
                                  'No categorized spending recorded in this period',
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

                    // ─── EMERGENCY RUNWAY & SPENDING CALENDAR ───
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: cardBg,
                        border: Border.all(color: borderColor, width: 1.0),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            runSpacing: 4,
                            spacing: 8,
                            children: [
                              const Text(
                                'EMERGENCY RUNWAY',
                                style: TextStyle(
                                  color: textMuted,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.8,
                                ),
                              ),
                              InkWell(
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        const SpendingCalendarScreen(),
                                  ),
                                ),
                                child: const Text(
                                  'Calendar View →',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: heroGreen,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ListenableBuilder(
                            listenable: AmountPrivacyService.instance,
                            builder: (_, _) {
                              final r = _runway;
                              final privacy = AmountPrivacyService.instance;
                              if (r == null || !r.hasBalances) {
                                return const Text(
                                  'Add account balances in Manage Accounts to compute cash runway.',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: textMuted,
                                  ),
                                );
                              }
                              if (r.avgMonthlyBurn <= 0) {
                                return Text(
                                  'Liquid ${privacy.maskText('₹${_formatAmount(r.liquidBalance)}')} · Zero trailing 90d burn',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: heroGreen,
                                  ),
                                );
                              }
                              return Text(
                                '${r.runwayMonths.toStringAsFixed(1)} months · '
                                '${privacy.maskText('₹${_formatAmount(r.liquidBalance)}')} at '
                                '${privacy.maskText('₹${_formatAmount(r.avgMonthlyBurn)}/mo')}',
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                  color: heroGreen,
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),

                    if (topMerchants.isNotEmpty || topAccounts.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: cardBg,
                          border: Border.all(color: borderColor, width: 1.0),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (topMerchants.isNotEmpty) ...[
                              Text(
                                'TOP MERCHANTS · ${range.label}',
                                style: const TextStyle(
                                  color: textMuted,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.8,
                                ),
                              ),
                              const SizedBox(height: 10),
                              ...topMerchants
                                  .take(5)
                                  .map(
                                    (m) => Padding(
                                      padding: const EdgeInsets.only(bottom: 6),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              m.key,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 13,
                                                color: textDark,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            AmountPrivacyService.instance
                                                .maskText(
                                                  '₹${_formatAmount(m.value)}',
                                                ),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 13,
                                              color: textDark,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                            ],
                            if (topAccounts.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              const Text(
                                'SPEND BY ACCOUNT & WEEKDAY',
                                style: TextStyle(
                                  color: textMuted,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.8,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: topAccounts
                                    .take(4)
                                    .map(
                                      (a) => Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: canvasBg,
                                          border: Border.all(
                                            color: borderColor,
                                          ),
                                        ),
                                        child: Text(
                                          '${a.key}: ${AmountPrivacyService.instance.maskText('₹${_formatAmount(a.value)}')}',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    )
                                    .toList(),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children:
                                    const [
                                      (1, 'Mon'),
                                      (2, 'Tue'),
                                      (3, 'Wed'),
                                      (4, 'Thu'),
                                      (5, 'Fri'),
                                      (6, 'Sat'),
                                      (7, 'Sun'),
                                    ].map((pair) {
                                      final val = weekdayMap[pair.$1] ?? 0.0;
                                      return Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 3,
                                        ),
                                        color: val > 0
                                            ? const Color(0xFFDEE7DF)
                                            : canvasBg,
                                        child: Text(
                                          '${pair.$2} ${AmountPrivacyService.instance.maskText('₹${_formatAmount(val)}')}',
                                          style: const TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      );
                                    }).toList(),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],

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

                    // ─── SHARE SUMMARY IMAGE ───
                    Material(
                      color: cardBg,
                      shape: const RoundedRectangleBorder(
                        side: BorderSide(color: heroGreen, width: 1.5),
                      ),
                      child: InkWell(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ShareSummaryScreen(
                              periodLabel: range.label,
                              prevLabel: range.prevLabel,
                              totalSpent: totalSpent,
                              prevSpent: lastMonthSpent,
                              expenseCount: expenseCount,
                              topCategories: sortedCategories,
                            ),
                          ),
                        ),
                        child: const SizedBox(
                          height: 48,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.ios_share, size: 18, color: heroGreen),
                              SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'Share summary image',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: heroGreen,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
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
                            Flexible(
                              child: Text(
                                'Financial Year Export',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: heroGreen,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const SplitBillsScreen(),
                              ),
                            ),
                            child: Container(
                              height: 48,
                              decoration: BoxDecoration(
                                color: cardBg,
                                border: Border.all(
                                  color: borderColor,
                                  width: 1.0,
                                ),
                              ),
                              child: const Center(
                                child: Text(
                                  'Splits & Udhaar',
                                  style: TextStyle(
                                    color: textDark,
                                    fontSize: 13.5,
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
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const DailyBossWrapUpScreen(),
                              ),
                            ),
                            child: Container(
                              height: 48,
                              decoration: BoxDecoration(
                                color: cardBg,
                                border: Border.all(
                                  color: borderColor,
                                  width: 1.0,
                                ),
                              ),
                              child: const Center(
                                child: Text(
                                  '9 PM Daily Audit',
                                  style: TextStyle(
                                    color: textDark,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 24),
                  ],
                ),
              );
            },
          ),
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
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: textDark,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              AmountPrivacyService.instance.maskText(
                '₹${_formatAmount(spent)}',
              ),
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
