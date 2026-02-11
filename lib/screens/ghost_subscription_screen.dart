import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../providers/transaction_provider.dart';
import '../services/smart_prediction_engine.dart';
import '../widgets/performance_widgets.dart';
import '../services/user_preferences_service.dart';

/// Finds hidden/forgotten recurring charges that may be "ghost" subscriptions
class GhostSubscriptionScreen extends StatefulWidget {
  const GhostSubscriptionScreen({super.key});

  @override
  State<GhostSubscriptionScreen> createState() =>
      _GhostSubscriptionScreenState();
}

class _GhostSubscriptionScreenState extends State<GhostSubscriptionScreen> {
  List<GhostSubscription>? _ghosts;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final provider = Provider.of<TransactionProvider>(context, listen: false);
    await provider.loadTransactions();
    final ghosts = GhostSubscriptionFinder.find(provider.transactions);
    if (mounted) {
      setState(() {
        _ghosts = ghosts;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ghost Subscriptions'),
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
              child: ShimmerList(itemCount: 4),
            )
          : _ghosts == null || _ghosts!.isEmpty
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
              Icons.check_circle_rounded,
              size: 64,
              color: cs.primary.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 16),
            Text(
              'No ghost subscriptions found',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Your recurring charges look intentional.\nNo hidden subscriptions detected.',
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
    final ghosts = _ghosts!;
    final totalMonthly = ghosts.fold<double>(0, (sum, g) => sum + g.amount);
    final totalAnnual = totalMonthly * 12;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        // Summary
        FadeSlideIn(
          child: _buildSummaryCard(ghosts, totalMonthly, totalAnnual, cs),
        ),
        const SizedBox(height: 16),

        // Annual waste meter
        FadeSlideIn(
          delay: const Duration(milliseconds: 100),
          child: _buildAnnualMeter(totalAnnual, cs),
        ),
        const SizedBox(height: 20),

        // Header
        FadeSlideIn(
          delay: const Duration(milliseconds: 150),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Icon(
                  Icons.visibility_off_rounded,
                  size: 16,
                  color: cs.onSurface.withValues(alpha: 0.5),
                ),
                const SizedBox(width: 6),
                Text(
                  'Detected Subscriptions',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurface.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
        ),

        // Ghost items
        ...ghosts.asMap().entries.map((entry) {
          final idx = entry.key;
          final ghost = entry.value;
          return FadeSlideIn(
            delay: Duration(milliseconds: 200 + idx * 60),
            child: _buildGhostItem(ghost, cs),
          );
        }),
      ],
    );
  }

  Widget _buildSummaryCard(
    List<GhostSubscription> ghosts,
    double monthly,
    double annual,
    ColorScheme cs,
  ) {
    return GlassCard(
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF9B59B6).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(
              Icons.auto_awesome_rounded,
              color: Color(0xFF9B59B6),
              size: 28,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${ghosts.length} ghost subscription${ghosts.length == 1 ? '' : 's'}',
                  style: TextStyle(
                    fontSize: 14,
                    color: cs.onSurface.withValues(alpha: 0.6),
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    AnimatedValue(
                      value: monthly,
                      prefix: CurrencyHelper.symbol,
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3, left: 4),
                      child: Text(
                        '/month',
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurface.withValues(alpha: 0.4),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAnnualMeter(double annual, ColorScheme cs) {
    // Show potential annual waste
    final warnColor = annual > 12000
        ? const Color(0xFFE74C3C)
        : annual > 5000
        ? const Color(0xFFF39C12)
        : const Color(0xFFF1C40F);

    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Annual Impact',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: cs.onSurface.withValues(alpha: 0.6),
                ),
              ),
              AnimatedValue(
                value: annual,
                prefix: CurrencyHelper.symbol,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: warnColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: (annual / 50000).clamp(0.0, 1.0)),
              duration: const Duration(milliseconds: 1200),
              curve: Curves.easeOutCubic,
              builder: (_, value, __) => LinearProgressIndicator(
                value: value,
                minHeight: 10,
                backgroundColor: cs.outline.withValues(alpha: 0.08),
                valueColor: AlwaysStoppedAnimation(warnColor),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'You could save this much by cancelling unused subscriptions',
            style: TextStyle(
              fontSize: 11,
              color: cs.onSurface.withValues(alpha: 0.4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGhostItem(GhostSubscription ghost, ColorScheme cs) {
    final iconMap = <String, IconData>{
      'netflix': Icons.movie_rounded,
      'spotify': Icons.music_note_rounded,
      'youtube': Icons.play_circle_filled_rounded,
      'amazon': Icons.shopping_bag_rounded,
      'apple': Icons.phone_iphone_rounded,
      'google': Icons.cloud_rounded,
      'microsoft': Icons.computer_rounded,
      'adobe': Icons.brush_rounded,
    };

    IconData icon = Icons.repeat_rounded;
    for (final key in iconMap.keys) {
      if (ghost.merchant.toLowerCase().contains(key)) {
        icon = iconMap[key]!;
        break;
      }
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: BounceTap(
        onTap: () => _showGhostDetail(ghost, cs),
        child: GlassCard(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF9B59B6).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 22, color: const Color(0xFF9B59B6)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ghost.merchant,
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
                      '${ghost.frequency} • ${ghost.totalCharges} charges',
                      style: TextStyle(
                        fontSize: 11,
                        color: cs.onSurface.withValues(alpha: 0.5),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF39C12).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        ghost.reason,
                        style: const TextStyle(
                          fontSize: 10,
                          color: Color(0xFFF39C12),
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${CurrencyHelper.symbol}${NumberFormat('#,##0').format(ghost.amount)}',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    ),
                  ),
                  Text(
                    '/month',
                    style: TextStyle(
                      fontSize: 10,
                      color: cs.onSurface.withValues(alpha: 0.4),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Total: ${CurrencyHelper.symbol}${NumberFormat('#,##0').format(ghost.totalSpent)}',
                    style: TextStyle(
                      fontSize: 10,
                      color: const Color(0xFFE74C3C).withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showGhostDetail(GhostSubscription ghost, ColorScheme cs) {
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
              ghost.merchant,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 16),
            _detailRow(
              'Amount per charge',
              '${CurrencyHelper.symbol}${NumberFormat('#,##0').format(ghost.amount)}',
              cs,
            ),
            _detailRow('Frequency', ghost.frequency, cs),
            _detailRow('Total charges', '${ghost.totalCharges}', cs),
            _detailRow(
              'Total spent',
              '${CurrencyHelper.symbol}${NumberFormat('#,##0').format(ghost.totalSpent)}',
              cs,
            ),
            _detailRow(
              'Annual projection',
              '${CurrencyHelper.symbol}${NumberFormat('#,##0').format(ghost.amount * 12)}',
              cs,
            ),
            _detailRow('Detection reason', ghost.reason, cs),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF39C12).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.lightbulb_outline_rounded,
                    color: Color(0xFFF39C12),
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Check if you still use this service.\nIf not, consider cancelling to save ${CurrencyHelper.symbol}${NumberFormat('#,##0').format(ghost.amount * 12)}/year.',
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurface.withValues(alpha: 0.7),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value, ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              color: cs.onSurface.withValues(alpha: 0.5),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: cs.onSurface,
            ),
          ),
        ],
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
              'Ghost Subscription Finder',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'This tool scans your transactions for recurring charges that '
              'might be forgotten or unused subscriptions.',
              style: TextStyle(
                fontSize: 13,
                color: cs.onSurface.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: 12),
            _infoItem('🔍', 'Detects recurring same-amount charges', cs),
            _infoItem('📅', 'Identifies monthly/bi-weekly patterns', cs),
            _infoItem(
              '💰',
              'Flags charges under ${CurrencyHelper.symbol}2,000',
              cs,
            ),
            _infoItem('🏷️', 'Recognizes known subscription services', cs),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _infoItem(String emoji, String text, ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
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
