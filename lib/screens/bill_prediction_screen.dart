import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../providers/transaction_provider.dart';
import '../services/smart_prediction_engine.dart';
import '../widgets/performance_widgets.dart';
import '../services/user_preferences_service.dart';

class BillPredictionScreen extends StatefulWidget {
  const BillPredictionScreen({super.key});

  @override
  State<BillPredictionScreen> createState() => _BillPredictionScreenState();
}

class _BillPredictionScreenState extends State<BillPredictionScreen> {
  List<PredictedBill> _predictions = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final provider = Provider.of<TransactionProvider>(context, listen: false);
    await provider.loadTransactions();
    final predictions = BillPredictionEngine.predict(provider.transactions);
    if (mounted) {
      setState(() {
        _predictions = predictions;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Predicted Bills'),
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
              child: ShimmerList(itemCount: 6),
            )
          : _predictions.isEmpty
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
              Icons.auto_awesome_rounded,
              size: 64,
              color: cs.primary.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 16),
            Text(
              'No predictions yet',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Keep tracking your transactions —\npredictions appear after regular spending patterns emerge',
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
    final now = DateTime.now();
    final upcoming = _predictions
        .where(
          (p) => p.predictedDate.isAfter(now.subtract(const Duration(days: 2))),
        )
        .toList();
    final overdue = _predictions
        .where(
          (p) =>
              p.predictedDate.isBefore(now.subtract(const Duration(days: 2))),
        )
        .toList();

    final totalUpcoming = upcoming.fold<double>(
      0,
      (s, p) => s + p.estimatedAmount,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        // Summary card
        FadeSlideIn(
          child: GlassCard(
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Upcoming Bills',
                          style: TextStyle(
                            fontSize: 13,
                            color: cs.onSurface.withValues(alpha: 0.6),
                          ),
                        ),
                        const SizedBox(height: 4),
                        AnimatedValue(
                          value: totalUpcoming,
                          prefix: CurrencyHelper.symbol,
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w700,
                            color: cs.onSurface,
                          ),
                          formatter: (v) => _formatAmount(v),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: cs.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${upcoming.length} bills',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: cs.primary,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Based on your transaction patterns from the last 90 days',
                  style: TextStyle(
                    fontSize: 12,
                    color: cs.onSurface.withValues(alpha: 0.4),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),

        if (overdue.isNotEmpty) ...[
          _sectionHeader('⚠️ Possibly Missed', cs),
          const SizedBox(height: 8),
          ...overdue.asMap().entries.map(
            (e) => StaggeredItem(
              index: e.key,
              child: _buildBillCard(e.value, cs, isOverdue: true),
            ),
          ),
          const SizedBox(height: 20),
        ],

        _sectionHeader('📅 Coming Up', cs),
        const SizedBox(height: 8),
        ...upcoming.asMap().entries.map(
          (e) =>
              StaggeredItem(index: e.key, child: _buildBillCard(e.value, cs)),
        ),
      ],
    );
  }

  Widget _sectionHeader(String text, ColorScheme cs) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: cs.onSurface,
      ),
    );
  }

  Widget _buildBillCard(
    PredictedBill bill,
    ColorScheme cs, {
    bool isOverdue = false,
  }) {
    final now = DateTime.now();
    final daysUntil = bill.predictedDate.difference(now).inDays;
    final dateStr = DateFormat('MMM d').format(bill.predictedDate);

    String daysLabel;
    Color daysColor;
    if (daysUntil < 0) {
      daysLabel = '${-daysUntil}d ago';
      daysColor = const Color(0xFFE74C3C);
    } else if (daysUntil == 0) {
      daysLabel = 'Today';
      daysColor = const Color(0xFFF1C40F);
    } else if (daysUntil <= 3) {
      daysLabel = 'In $daysUntil day${daysUntil > 1 ? 's' : ''}';
      daysColor = const Color(0xFFE67E22);
    } else {
      daysLabel = 'In $daysUntil days';
      daysColor = cs.primary;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: BounceTap(
        child: GlassCard(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              // Confidence ring
              SizedBox(
                width: 44,
                height: 44,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CircularProgressIndicator(
                      value: bill.confidence / 100,
                      strokeWidth: 3,
                      backgroundColor: cs.outline.withValues(alpha: 0.1),
                      valueColor: AlwaysStoppedAnimation(
                        bill.confidence > 70
                            ? cs.primary
                            : bill.confidence > 40
                            ? const Color(0xFFF1C40F)
                            : cs.outline,
                      ),
                    ),
                    Text(
                      '${bill.confidence}%',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      bill.merchant,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${bill.frequency} · $dateStr',
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurface.withValues(alpha: 0.5),
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${CurrencyHelper.symbol}${_formatAmount(bill.estimatedAmount)}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      color: isOverdue ? const Color(0xFFE74C3C) : cs.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: daysColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      daysLabel,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: daysColor,
                      ),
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

  void _showInfo(ColorScheme cs) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'How Bill Prediction Works',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 16),
            _infoRow(
              '🔍',
              'Analyzes your transaction history for recurring patterns',
            ),
            _infoRow(
              '📊',
              'Calculates average intervals and amounts per merchant',
            ),
            _infoRow('🎯', 'Higher confidence = more regular pattern detected'),
            _infoRow('📅', 'Predicts next charge date within 45 days'),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(String emoji, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(emoji, style: const TextStyle(fontSize: 16)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 14,
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatAmount(double amount) {
    if (amount >= 100000) return '${(amount / 100000).toStringAsFixed(1)}L';
    if (amount >= 1000) return NumberFormat('#,##,###').format(amount.round());
    return amount.toStringAsFixed(0);
  }
}
