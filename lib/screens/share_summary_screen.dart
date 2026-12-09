import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../widgets/dhanpath_logo.dart';

/// Preview and share a spending summary as an image. Amounts are off by
/// default so the card shows only shares of spending; the user chooses what
/// to reveal before anything leaves the phone.
class ShareSummaryScreen extends StatefulWidget {
  final String periodLabel;
  final String prevLabel;
  final double totalSpent;
  final double prevSpent;
  final int expenseCount;
  final List<MapEntry<String, double>> topCategories;

  const ShareSummaryScreen({
    super.key,
    required this.periodLabel,
    required this.prevLabel,
    required this.totalSpent,
    required this.prevSpent,
    required this.expenseCount,
    required this.topCategories,
  });

  @override
  State<ShareSummaryScreen> createState() => _ShareSummaryScreenState();
}

class _ShareSummaryScreenState extends State<ShareSummaryScreen> {
  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const saffron = Color(0xFFD97706);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);

  final _cardKey = GlobalKey();
  bool _showAmounts = false;
  bool _showComparison = true;
  bool _sharing = false;

  String _money(double v) => '₹${NumberFormat('#,##,###').format(v.round())}';

  Future<void> _share() async {
    if (_sharing) return;
    HapticFeedback.mediumImpact();
    setState(() => _sharing = true);
    try {
      final boundary =
          _cardKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/dhanpath_summary.png');
      await file.writeAsBytes(data!.buffer.asUint8List(), flush: true);
      await Share.shareXFiles([XFile(file.path, mimeType: 'image/png')]);
    } catch (error) {
      debugPrint('Share summary failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not create the image. Try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        backgroundColor: canvasBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: textDark,
        title: const Text(
          'Share summary',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          children: [
            RepaintBoundary(key: _cardKey, child: _buildCard()),
            const SizedBox(height: 16),
            _toggle(
              'Show amounts',
              'Off: only percentages are shown',
              _showAmounts,
              (v) => setState(() => _showAmounts = v),
            ),
            _toggle(
              'Compare with ${widget.prevLabel.toLowerCase()}',
              'Shows whether spending went up or down',
              _showComparison,
              (v) => setState(() => _showComparison = v),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 50,
              child: ElevatedButton.icon(
                onPressed: _sharing ? null : _share,
                icon: _sharing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.ios_share, size: 18),
                label: const Text(
                  'Share image',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: heroGreen,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: const RoundedRectangleBorder(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _toggle(
    String title,
    String subtitle,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      value: value,
      onChanged: onChanged,
      activeThumbColor: heroGreen,
      title: Text(
        title,
        style: const TextStyle(
          fontWeight: FontWeight.w700,
          color: textDark,
          fontSize: 14.5,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(color: textMuted, fontSize: 12),
      ),
    );
  }

  Widget _buildCard() {
    final total = widget.totalSpent;
    final prev = widget.prevSpent;
    String? comparison;
    var comparisonDown = true;
    if (_showComparison && prev > 0 && total > 0) {
      final pct = ((total - prev) / prev * 100).round();
      comparisonDown = pct <= 0;
      comparison = pct == 0
          ? 'Same as ${widget.prevLabel.toLowerCase()}'
          : '${pct.abs()}% ${pct < 0 ? 'less' : 'more'} than ${widget.prevLabel.toLowerCase()}';
    }

    return Container(
      color: cardBg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: heroGreen,
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
            child: Row(
              children: [
                const DhanPathLogo(fontSize: 22, isDark: true),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.periodLabel,
                    textAlign: TextAlign.end,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'SPENT',
                  style: TextStyle(
                    color: textMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _showAmounts
                      ? _money(total)
                      : '${widget.expenseCount} expenses',
                  style: const TextStyle(
                    color: textDark,
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
                if (comparison != null) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    color: comparisonDown ? heroGreen : saffron,
                    child: Text(
                      comparison.toUpperCase(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                if (widget.topCategories.isEmpty)
                  const Text(
                    'No expenses in this period.',
                    style: TextStyle(color: textMuted, fontSize: 13),
                  )
                else
                  for (final c in widget.topCategories.take(4))
                    _categoryRow(c.key, c.value, total),
              ],
            ),
          ),
          Container(
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: borderColor)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: const Row(
              children: [
                Icon(Icons.shield_outlined, size: 13, color: heroGreen),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Tracked privately on my phone with DhanPath',
                    style: TextStyle(
                      color: textMuted,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _categoryRow(String name, double amount, double total) {
    final share = total > 0 ? amount / total : 0.0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: textDark,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                _showAmounts
                    ? '${_money(amount)} · ${(share * 100).round()}%'
                    : '${(share * 100).round()}%',
                style: const TextStyle(
                  color: textDark,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Stack(
            children: [
              Container(height: 6, color: const Color(0xFFE8EDE6)),
              FractionallySizedBox(
                widthFactor: share.clamp(0.0, 1.0),
                child: Container(height: 6, color: heroGreen),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
