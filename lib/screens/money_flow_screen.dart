import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'dart:ui' as ui;
import '../providers/transaction_provider.dart';
import '../services/smart_prediction_engine.dart';
import '../widgets/performance_widgets.dart';
import 'dart:math' as math;
import '../services/user_preferences_service.dart';

/// Visual money flow diagram showing where your money comes from and goes
class MoneyFlowScreen extends StatefulWidget {
  const MoneyFlowScreen({super.key});

  @override
  State<MoneyFlowScreen> createState() => _MoneyFlowScreenState();
}

class _MoneyFlowScreenState extends State<MoneyFlowScreen> {
  MoneyFlowData? _data;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final provider = Provider.of<TransactionProvider>(context, listen: false);
    await provider.loadTransactions();
    final data = MoneyFlowAnalyzer.analyze(provider.transactions);
    if (mounted) {
      setState(() {
        _data = data;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Money Flow'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Chip(
              label: Text(
                DateFormat('MMMM').format(DateTime.now()),
                style: TextStyle(fontSize: 12, color: cs.primary),
              ),
              backgroundColor: cs.primary.withValues(alpha: 0.1),
              side: BorderSide.none,
              padding: EdgeInsets.zero,
            ),
          ),
        ],
      ),
      body: _isLoading
          ? const Padding(
              padding: EdgeInsets.all(24),
              child: ShimmerList(itemCount: 6),
            )
          : _data == null ||
                (_data!.totalIncome == 0 && _data!.totalExpense == 0)
          ? _buildEmptyState(cs)
          : _buildContent(cs),
    );
  }

  Widget _buildEmptyState(ColorScheme cs) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.account_tree_rounded,
              size: 64,
              color: cs.primary.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 16),
            Text(
              'No data this month',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Transactions will appear here as\na visual money flow diagram',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: cs.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(ColorScheme cs) {
    final d = _data!;
    final incomeSources = d.links.where((l) => l.to == 'You').toList();
    final expenseLinks = d.links.where((l) => l.from == 'You').toList();

    // Sort by amount desc
    incomeSources.sort((a, b) => b.amount.compareTo(a.amount));
    expenseLinks.sort((a, b) => b.amount.compareTo(a.amount));

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        // Summary
        FadeSlideIn(child: _buildSummaryCard(d, cs)),
        const SizedBox(height: 24),

        // Flow visualization
        FadeSlideIn(
          delay: const Duration(milliseconds: 150),
          child: _buildFlowDiagram(incomeSources, expenseLinks, d, cs),
        ),
        const SizedBox(height: 24),

        // Income breakdown
        if (incomeSources.isNotEmpty)
          FadeSlideIn(
            delay: const Duration(milliseconds: 250),
            child: _buildSection(
              'Income Sources',
              Icons.trending_up_rounded,
              cs.primary,
              incomeSources.map((l) => (l.from, l.amount)).toList(),
              d.totalIncome,
              cs,
            ),
          ),
        const SizedBox(height: 16),

        // Expense breakdown
        if (expenseLinks.isNotEmpty)
          FadeSlideIn(
            delay: const Duration(milliseconds: 350),
            child: _buildSection(
              'Where It Goes',
              Icons.trending_down_rounded,
              const Color(0xFFE74C3C),
              expenseLinks.map((l) => (l.to, l.amount)).toList(),
              d.totalExpense,
              cs,
            ),
          ),
      ],
    );
  }

  Widget _buildSummaryCard(MoneyFlowData d, ColorScheme cs) {
    final savingsRate = d.totalIncome > 0
        ? (d.savings / d.totalIncome * 100)
        : 0.0;

    return GlassCard(
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _summaryItem(
                  'Income',
                  d.totalIncome,
                  cs.primary,
                  Icons.arrow_downward_rounded,
                  cs,
                ),
              ),
              Container(
                height: 50,
                width: 1,
                color: cs.outline.withValues(alpha: 0.1),
              ),
              Expanded(
                child: _summaryItem(
                  'Expenses',
                  d.totalExpense,
                  const Color(0xFFE74C3C),
                  Icons.arrow_upward_rounded,
                  cs,
                ),
              ),
              Container(
                height: 50,
                width: 1,
                color: cs.outline.withValues(alpha: 0.1),
              ),
              Expanded(
                child: _summaryItem(
                  'Savings',
                  d.savings,
                  d.savings >= 0 ? cs.primary : const Color(0xFFE74C3C),
                  d.savings >= 0
                      ? Icons.savings_rounded
                      : Icons.warning_rounded,
                  cs,
                ),
              ),
            ],
          ),
          if (d.totalIncome > 0) ...[
            const SizedBox(height: 16),
            // Savings rate bar
            Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Savings Rate',
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurface.withValues(alpha: 0.5),
                      ),
                    ),
                    Text(
                      '${savingsRate.toStringAsFixed(1)}%',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: savingsRate >= 20
                            ? cs.primary
                            : savingsRate >= 0
                            ? const Color(0xFFF1C40F)
                            : const Color(0xFFE74C3C),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(
                      begin: 0,
                      end: (savingsRate / 100).clamp(0.0, 1.0),
                    ),
                    duration: const Duration(milliseconds: 1000),
                    curve: Curves.easeOutCubic,
                    builder: (context, value, _) => LinearProgressIndicator(
                      value: value,
                      minHeight: 8,
                      backgroundColor: cs.outline.withValues(alpha: 0.1),
                      valueColor: AlwaysStoppedAnimation(
                        savingsRate >= 20
                            ? cs.primary
                            : savingsRate >= 0
                            ? const Color(0xFFF1C40F)
                            : const Color(0xFFE74C3C),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _summaryItem(
    String label,
    double amount,
    Color color,
    IconData icon,
    ColorScheme cs,
  ) {
    return Column(
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(height: 6),
        AnimatedValue(
          value: amount.abs(),
          prefix: CurrencyHelper.symbol,
          formatter: (v) => _formatCompact(v),
          style: TextStyle(
            fontSize: 16,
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

  Widget _buildFlowDiagram(
    List<MoneyFlowLink> income,
    List<MoneyFlowLink> expenses,
    MoneyFlowData d,
    ColorScheme cs,
  ) {
    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Flow Diagram',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(height: 20),
          RepaintBoundary(
            child: SizedBox(
              height: math.max(income.length, expenses.length) * 40.0 + 80,
              child: CustomPaint(
                size: Size(
                  double.infinity,
                  math.max(income.length, expenses.length) * 40.0 + 80,
                ),
                painter: _FlowPainter(
                  incomeSources: income,
                  expenses: expenses,
                  totalIncome: d.totalIncome,
                  totalExpense: d.totalExpense,
                  primaryColor: cs.primary,
                  expenseColor: const Color(0xFFE74C3C),
                  savingsColor: const Color(0xFF2ECC71),
                  textColor: cs.onSurface,
                  bgColor: cs.outline.withValues(alpha: 0.1),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSection(
    String title,
    IconData icon,
    Color color,
    List<(String, double)> items,
    double total,
    ColorScheme cs,
  ) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 18),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: cs.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...items.take(8).map((item) {
            final (name, amount) = item;
            final percent = total > 0 ? (amount / total * 100) : 0.0;

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          style: TextStyle(fontSize: 13, color: cs.onSurface),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        '${CurrencyHelper.symbol}${_formatCompact(amount)}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: percent / 100),
                      duration: const Duration(milliseconds: 800),
                      curve: Curves.easeOutCubic,
                      builder: (_, value, __) => LinearProgressIndicator(
                        value: value,
                        minHeight: 4,
                        backgroundColor: cs.outline.withValues(alpha: 0.08),
                        valueColor: AlwaysStoppedAnimation(
                          color.withValues(alpha: 0.7),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${percent.toStringAsFixed(1)}%',
                    style: TextStyle(
                      fontSize: 10,
                      color: cs.onSurface.withValues(alpha: 0.4),
                    ),
                  ),
                ],
              ),
            );
          }),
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

class _FlowPainter extends CustomPainter {
  final List<MoneyFlowLink> incomeSources;
  final List<MoneyFlowLink> expenses;
  final double totalIncome;
  final double totalExpense;
  final Color primaryColor;
  final Color expenseColor;
  final Color savingsColor;
  final Color textColor;
  final Color bgColor;

  _FlowPainter({
    required this.incomeSources,
    required this.expenses,
    required this.totalIncome,
    required this.totalExpense,
    required this.primaryColor,
    required this.expenseColor,
    required this.savingsColor,
    required this.textColor,
    required this.bgColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2;
    final centerY = size.height / 2;

    // Center "You" circle
    final centerRadius = 30.0;
    canvas.drawCircle(
      Offset(centerX, centerY),
      centerRadius,
      Paint()..color = primaryColor.withValues(alpha: 0.2),
    );
    canvas.drawCircle(
      Offset(centerX, centerY),
      centerRadius,
      Paint()
        ..color = primaryColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    // Draw text "You" in center
    final textSpan = TextSpan(
      text: 'You',
      style: TextStyle(
        color: primaryColor,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    );
    final textPainter = TextPainter(
      text: textSpan,
      textAlign: TextAlign.center,
      textDirection: ui.TextDirection.ltr,
    )..layout();
    textPainter.paint(
      canvas,
      Offset(centerX - textPainter.width / 2, centerY - textPainter.height / 2),
    );

    // Income lines (left side)
    final leftX = 10.0;
    final incomeSpacing = incomeSources.isEmpty
        ? 0.0
        : size.height / (incomeSources.length + 1);

    for (int i = 0; i < incomeSources.length; i++) {
      final source = incomeSources[i];
      final y = incomeSpacing * (i + 1);
      final thickness = totalIncome > 0
          ? (source.amount / totalIncome * 8).clamp(1.0, 8.0)
          : 1.0;

      // Curved line
      final path = Path()
        ..moveTo(leftX + 60, y)
        ..cubicTo(
          centerX * 0.5,
          y,
          centerX * 0.5,
          centerY,
          centerX - centerRadius,
          centerY,
        );

      canvas.drawPath(
        path,
        Paint()
          ..color = primaryColor.withValues(alpha: 0.4)
          ..style = PaintingStyle.stroke
          ..strokeWidth = thickness,
      );

      // Label
      final label = TextSpan(
        text: _truncate(source.from, 10),
        style: TextStyle(color: textColor.withValues(alpha: 0.7), fontSize: 9),
      );
      final labelPainter = TextPainter(
        text: label,
        textDirection: ui.TextDirection.ltr,
      )..layout();
      labelPainter.paint(canvas, Offset(leftX, y - labelPainter.height / 2));
    }

    // Expense lines (right side)
    final rightX = size.width - 10;
    final expenseSpacing = expenses.isEmpty
        ? 0.0
        : size.height / (expenses.length + 1);

    for (int i = 0; i < expenses.length && i < 8; i++) {
      final expense = expenses[i];
      final y = expenseSpacing * (i + 1);
      final thickness = totalExpense > 0
          ? (expense.amount / totalExpense * 8).clamp(1.0, 8.0)
          : 1.0;

      final color = expense.to == 'Savings' ? savingsColor : expenseColor;

      // Curved line
      final path = Path()
        ..moveTo(centerX + centerRadius, centerY)
        ..cubicTo(
          centerX + (size.width - centerX) * 0.5,
          centerY,
          centerX + (size.width - centerX) * 0.5,
          y,
          rightX - 60,
          y,
        );

      canvas.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: 0.4)
          ..style = PaintingStyle.stroke
          ..strokeWidth = thickness,
      );

      // Label
      final label = TextSpan(
        text: _truncate(expense.to, 10),
        style: TextStyle(color: textColor.withValues(alpha: 0.7), fontSize: 9),
      );
      final labelPainter = TextPainter(
        text: label,
        textDirection: ui.TextDirection.ltr,
      )..layout();
      labelPainter.paint(
        canvas,
        Offset(rightX - labelPainter.width, y - labelPainter.height / 2),
      );
    }
  }

  String _truncate(String s, int maxLen) {
    return s.length > maxLen ? '${s.substring(0, maxLen)}…' : s;
  }

  @override
  bool shouldRepaint(covariant _FlowPainter old) => false;
}
