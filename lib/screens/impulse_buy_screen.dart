import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../providers/transaction_provider.dart';
import '../services/smart_prediction_engine.dart';
import '../widgets/performance_widgets.dart';
import '../services/user_preferences_service.dart';

/// Detects and displays potential impulse purchases with risk analysis
class ImpulseBuyScreen extends StatefulWidget {
  const ImpulseBuyScreen({super.key});

  @override
  State<ImpulseBuyScreen> createState() => _ImpulseBuyScreenState();
}

class _ImpulseBuyScreenState extends State<ImpulseBuyScreen> {
  ImpulseBuyResult? _result;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final provider = Provider.of<TransactionProvider>(context, listen: false);
    await provider.loadTransactions();
    final result = ImpulseBuyDetector.detect(provider.transactions);
    if (mounted) {
      setState(() {
        _result = result;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Impulse Detector'),
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline_rounded),
            onPressed: () => _showInfo(cs),
          ),
        ],
      ),
      body: _isLoading
          ? const Padding(
              padding: EdgeInsets.all(24),
              child: ShimmerList(itemCount: 5),
            )
          : _result == null || _result!.impulsebuys.isEmpty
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
              Icons.verified_rounded,
              size: 64,
              color: cs.primary.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 16),
            Text(
              'No impulse buys detected!',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Your spending patterns look healthy.\nKeep up the discipline!',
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
    final r = _result!;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        // Summary card
        FadeSlideIn(child: _buildSummaryCard(r, cs)),
        const SizedBox(height: 16),

        // Patterns card
        FadeSlideIn(
          delay: const Duration(milliseconds: 100),
          child: _buildPatternsCard(r, cs),
        ),
        const SizedBox(height: 20),

        // Flagged transactions
        FadeSlideIn(
          delay: const Duration(milliseconds: 200),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Flagged Transactions',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: cs.onSurface,
              ),
            ),
          ),
        ),

        ...r.impulsebuys.asMap().entries.map((entry) {
          final idx = entry.key;
          final flag = entry.value;
          return FadeSlideIn(
            delay: Duration(milliseconds: 250 + idx * 50),
            child: _buildFlaggedItem(flag, cs),
          );
        }),
      ],
    );
  }

  Widget _buildSummaryCard(ImpulseBuyResult r, ColorScheme cs) {
    final riskColor = r.totalImpulseAmount > 5000
        ? const Color(0xFFE74C3C)
        : r.totalImpulseAmount > 1000
        ? const Color(0xFFF39C12)
        : cs.primary;

    return GlassCard(
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: riskColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(Icons.flash_on_rounded, color: riskColor, size: 28),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Impulse Spending',
                      style: TextStyle(
                        fontSize: 14,
                        color: cs.onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                    AnimatedValue(
                      value: r.totalImpulseAmount,
                      prefix: CurrencyHelper.symbol,
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: riskColor,
                      ),
                    ),
                  ],
                ),
              ),
              // Count badge
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${r.impulsebuys.length} flagged',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurface.withValues(alpha: 0.7),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPatternsCard(ImpulseBuyResult r, ColorScheme cs) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Your Patterns',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _patternItem(
                  Icons.nightlight_round,
                  'Worst Time',
                  r.worstTime.isNotEmpty ? r.worstTime : 'N/A',
                  const Color(0xFF9B59B6),
                  cs,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _patternItem(
                  Icons.calendar_today_rounded,
                  'Worst Day',
                  r.worstDay.isNotEmpty ? r.worstDay : 'N/A',
                  const Color(0xFFE67E22),
                  cs,
                ),
              ),
            ],
          ),
          if (r.impulsebuys.isNotEmpty) ...[
            const SizedBox(height: 16),
            // Top risk reasons
            _buildTopReasons(r, cs),
          ],
        ],
      ),
    );
  }

  Widget _buildTopReasons(ImpulseBuyResult r, ColorScheme cs) {
    final Map<String, int> reasonCounts = {};
    for (final f in r.impulsebuys) {
      for (final reason in f.reasons) {
        reasonCounts[reason] = (reasonCounts[reason] ?? 0) + 1;
      }
    }
    final sorted = reasonCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Common Triggers',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: cs.onSurface.withValues(alpha: 0.5),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: sorted.take(4).map((e) {
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFFE74C3C).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${e.key} (${e.value}x)',
                style: const TextStyle(
                  fontSize: 11,
                  color: Color(0xFFE74C3C),
                  fontWeight: FontWeight.w500,
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _patternItem(
    IconData icon,
    String label,
    String value,
    Color color,
    ColorScheme cs,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: cs.onSurface,
            ),
          ),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: cs.onSurface.withValues(alpha: 0.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFlaggedItem(ImpulseBuy flag, ColorScheme cs) {
    final riskColor = flag.riskScore >= 70
        ? const Color(0xFFE74C3C)
        : flag.riskScore >= 50
        ? const Color(0xFFF39C12)
        : const Color(0xFFF1C40F);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassCard(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            // Risk meter
            SizedBox(
              width: 44,
              height: 44,
              child: AnimatedProgressRing(
                progress: flag.riskScore / 100,
                strokeWidth: 4,
                color: riskColor,
                duration: const Duration(milliseconds: 800),
                child: Text(
                  flag.riskScore.round().toString(),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: riskColor,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            // Details
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    flag.transaction.merchantName,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: cs.onSurface,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    DateFormat('MMM d, h:mm a').format(flag.transaction.date),
                    style: TextStyle(
                      fontSize: 11,
                      color: cs.onSurface.withValues(alpha: 0.5),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 4,
                    runSpacing: 2,
                    children: flag.reasons.take(3).map((r) {
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: riskColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          r,
                          style: TextStyle(
                            fontSize: 9,
                            color: riskColor,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            // Amount
            Text(
              '${CurrencyHelper.symbol}${NumberFormat('#,##0').format(flag.transaction.amount)}',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showInfo(ColorScheme cs) {
    showModalBottomSheet(
      context: context,
      backgroundColor: cs.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'How Impulse Detection Works',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 16),
            _infoRow('🌙', 'Late-night purchases (11 PM – 4 AM)', cs),
            _infoRow('📅', 'Weekend splurges', cs),
            _infoRow('📈', 'Spends 2x+ your category average', cs),
            _infoRow('🛒', '3+ purchases on the same day', cs),
            _infoRow('🎮', 'Non-essential category spending', cs),
            const SizedBox(height: 12),
            Text(
              'Risk score ranges 0-100. Higher = more likely impulse.',
              style: TextStyle(
                fontSize: 12,
                color: cs.onSurface.withValues(alpha: 0.5),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(String emoji, String text, ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Text(emoji, style: const TextStyle(fontSize: 16)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                color: cs.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
