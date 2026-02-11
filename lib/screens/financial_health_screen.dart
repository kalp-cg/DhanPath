import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import '../providers/transaction_provider.dart';
import '../services/financial_health_engine.dart';
import '../widgets/performance_widgets.dart';

class FinancialHealthScreen extends StatefulWidget {
  const FinancialHealthScreen({super.key});

  @override
  State<FinancialHealthScreen> createState() => _FinancialHealthScreenState();
}

class _FinancialHealthScreenState extends State<FinancialHealthScreen> {
  HealthScoreResult? _result;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _calculate();
  }

  Future<void> _calculate() async {
    final provider = Provider.of<TransactionProvider>(context, listen: false);
    await provider.loadTransactions();
    final txns = provider.transactions;
    final result = FinancialHealthEngine.calculate(txns);
    if (mounted) {
      setState(() {
        _result = result;
        _isLoading = false;
      });
    }
  }

  Color _scoreColor(int score) {
    if (score >= 80) return const Color(0xFF2ECC71);
    if (score >= 60) return const Color(0xFFF1C40F);
    if (score >= 40) return const Color(0xFFE67E22);
    return const Color(0xFFE74C3C);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Financial Health'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () {
              setState(() => _isLoading = true);
              _calculate();
            },
          ),
        ],
      ),
      body: _isLoading
          ? Padding(
              padding: const EdgeInsets.all(24),
              child: ShimmerList(itemCount: 6),
            )
          : _buildContent(cs),
    );
  }

  Widget _buildContent(ColorScheme cs) {
    final r = _result!;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        // ─── Score Ring ───
        FadeSlideIn(child: _buildScoreCard(r, cs)),

        const SizedBox(height: 20),

        // ─── Sub-scores ───
        FadeSlideIn(
          delay: const Duration(milliseconds: 100),
          child: _buildSubScores(r, cs),
        ),

        const SizedBox(height: 20),

        // ─── 6-Month Trend ───
        if (r.trends.isNotEmpty)
          FadeSlideIn(
            delay: const Duration(milliseconds: 200),
            child: _buildTrendChart(r, cs),
          ),

        const SizedBox(height: 20),

        // ─── Insights ───
        FadeSlideIn(
          delay: const Duration(milliseconds: 300),
          child: _buildInsights(r, cs),
        ),
      ],
    );
  }

  Widget _buildScoreCard(HealthScoreResult r, ColorScheme cs) {
    final color = _scoreColor(r.overallScore);
    return GlassCard(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 24),
      child: Column(
        children: [
          AnimatedProgressRing(
            progress: r.overallScore / 100,
            size: 160,
            strokeWidth: 12,
            color: color,
            duration: const Duration(milliseconds: 1500),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedValue(
                  value: r.overallScore.toDouble(),
                  style: TextStyle(
                    fontSize: 42,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                  duration: const Duration(milliseconds: 1500),
                ),
                Text(
                  r.grade,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurface.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            r.gradeLabel,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Based on your last 90 days of activity',
            style: TextStyle(
              fontSize: 13,
              color: cs.onSurface.withValues(alpha: 0.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubScores(HealthScoreResult r, ColorScheme cs) {
    final items = [
      ('Savings', r.savingsScore, '💰', 'How much you save'),
      ('Consistency', r.consistencyScore, '📊', 'Spending stability'),
      ('Diversity', r.diversityScore, '⚖️', 'Category balance'),
      ('Impulse Control', r.impulseScore, '🧠', 'Avoiding impulse buys'),
      ('Emergency Fund', r.emergencyFundScore, '🛡️', 'Safety net readiness'),
    ];

    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Score Breakdown',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(height: 16),
          ...items.map((item) {
            final (name, score, emoji, desc) = item;
            final color = _scoreColor(score);
            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(emoji, style: const TextStyle(fontSize: 16)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          name,
                          style: TextStyle(
                            fontWeight: FontWeight.w500,
                            color: cs.onSurface,
                          ),
                        ),
                      ),
                      Text(
                        '$score',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: color,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: score / 100),
                      duration: const Duration(milliseconds: 1200),
                      curve: Curves.easeOutCubic,
                      builder: (context, value, _) {
                        return LinearProgressIndicator(
                          value: value,
                          minHeight: 6,
                          backgroundColor: cs.outline.withValues(alpha: 0.15),
                          valueColor: AlwaysStoppedAnimation(color),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    desc,
                    style: TextStyle(
                      fontSize: 11,
                      color: cs.onSurface.withValues(alpha: 0.45),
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

  Widget _buildTrendChart(HealthScoreResult r, ColorScheme cs) {
    final validTrends = r.trends.where((t) => t.score > 0).toList();
    if (validTrends.isEmpty) return const SizedBox.shrink();

    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '6-Month Trend',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            height: 180,
            child: RepaintBoundary(
              child: LineChart(
                LineChartData(
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: 25,
                    getDrawingHorizontalLine: (value) => FlLine(
                      color: cs.outline.withValues(alpha: 0.1),
                      strokeWidth: 1,
                    ),
                  ),
                  titlesData: FlTitlesData(
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 30,
                        interval: 25,
                        getTitlesWidget: (value, _) => Text(
                          '${value.toInt()}',
                          style: TextStyle(fontSize: 10, color: cs.outline),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (value, _) {
                          final idx = value.toInt();
                          if (idx < 0 || idx >= r.trends.length)
                            return const SizedBox();
                          return Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              r.trends[idx].month,
                              style: TextStyle(fontSize: 10, color: cs.outline),
                            ),
                          );
                        },
                      ),
                    ),
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  minY: 0,
                  maxY: 100,
                  lineBarsData: [
                    LineChartBarData(
                      spots: List.generate(
                        r.trends.length,
                        (i) =>
                            FlSpot(i.toDouble(), r.trends[i].score.toDouble()),
                      ),
                      isCurved: true,
                      color: cs.primary,
                      barWidth: 3,
                      dotData: FlDotData(
                        show: true,
                        getDotPainter: (spot, _, __, ___) => FlDotCirclePainter(
                          radius: 4,
                          color: cs.primary,
                          strokeWidth: 2,
                          strokeColor: cs.surface,
                        ),
                      ),
                      belowBarData: BarAreaData(
                        show: true,
                        color: cs.primary.withValues(alpha: 0.1),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInsights(HealthScoreResult r, ColorScheme cs) {
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Insights & Tips',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(height: 12),
          ...r.insights.asMap().entries.map((entry) {
            final insight = entry.value;
            final bgColor = switch (insight.type) {
              InsightType.positive => const Color(
                0xFF2ECC71,
              ).withValues(alpha: 0.1),
              InsightType.warning => const Color(
                0xFFF1C40F,
              ).withValues(alpha: 0.1),
              InsightType.critical => const Color(
                0xFFE74C3C,
              ).withValues(alpha: 0.1),
              InsightType.tip => cs.secondary.withValues(alpha: 0.1),
            };
            final borderColor = switch (insight.type) {
              InsightType.positive => const Color(
                0xFF2ECC71,
              ).withValues(alpha: 0.3),
              InsightType.warning => const Color(
                0xFFF1C40F,
              ).withValues(alpha: 0.3),
              InsightType.critical => const Color(
                0xFFE74C3C,
              ).withValues(alpha: 0.3),
              InsightType.tip => cs.secondary.withValues(alpha: 0.3),
            };

            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: borderColor),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(insight.emoji, style: const TextStyle(fontSize: 20)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            insight.title,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: cs.onSurface,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            insight.description,
                            style: TextStyle(
                              fontSize: 13,
                              color: cs.onSurface.withValues(alpha: 0.7),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}
