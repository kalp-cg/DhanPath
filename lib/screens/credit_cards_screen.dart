import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/smart_ledger_service.dart';

class CreditCardsScreen extends StatefulWidget {
  const CreditCardsScreen({super.key});

  @override
  State<CreditCardsScreen> createState() => _CreditCardsScreenState();
}

class _CreditCardsScreenState extends State<CreditCardsScreen> {
  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const saffron = Color(0xFFD97706);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);

  final _ledger = SmartLedgerService();
  List<CreditCardSummary> _cards = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final cards = await _ledger.getCreditCardSummaries();
    if (mounted) {
      setState(() {
        _cards = cards;
        _loading = false;
      });
    }
  }

  String _fmt(double v) => '₹${NumberFormat('#,##,##0.##').format(v)}';

  Future<void> _showAddCardDialog() async {
    final nameCtrl = TextEditingController();
    final bankCtrl = TextEditingController();
    final last4Ctrl = TextEditingController();
    final limitCtrl = TextEditingController();
    final dueCtrl = TextEditingController();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        backgroundColor: cardBg,
        title: const Text(
          'ADD CREDIT CARD',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: heroGreen,
          ),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Card Name (e.g. HDFC Millennia)',
                  border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: bankCtrl,
                decoration: const InputDecoration(
                  labelText: 'Issuer Bank (e.g. HDFC Bank)',
                  border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: last4Ctrl,
                maxLength: 4,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Last 4 Digits',
                  border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: limitCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Credit Limit (₹)',
                  border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: dueCtrl,
                decoration: const InputDecoration(
                  labelText: 'Monthly Due Date (e.g. 5th)',
                  border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: heroGreen,
              foregroundColor: Colors.white,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.zero,
              ),
            ),
            onPressed: () async {
              final limit = double.tryParse(limitCtrl.text.trim()) ?? 0.0;
              if (nameCtrl.text.trim().isEmpty ||
                  bankCtrl.text.trim().isEmpty ||
                  last4Ctrl.text.trim().length < 4 ||
                  limit <= 0) {
                return;
              }
              await _ledger.saveCreditCard(
                cardName: nameCtrl.text.trim(),
                bankName: bankCtrl.text.trim(),
                last4: last4Ctrl.text.trim(),
                creditLimit: limit,
                dueDate: dueCtrl.text.trim().isEmpty
                    ? null
                    : dueCtrl.text.trim(),
              );
              if (ctx.mounted) Navigator.pop(ctx, true);
            },
            child: const Text('SAVE CARD'),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
    bankCtrl.dispose();
    last4Ctrl.dispose();
    limitCtrl.dispose();
    dueCtrl.dispose();
    if (saved == true) await _load();
  }

  Future<void> _recordPayment(CreditCardSummary card) async {
    final amtCtrl = TextEditingController(
      text: card.outstandingDue > 0
          ? card.outstandingDue.toStringAsFixed(2)
          : '',
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        backgroundColor: cardBg,
        title: Text(
          'PAY ${card.cardName.toUpperCase()}',
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: heroGreen,
          ),
        ),
        content: TextField(
          controller: amtCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Bill Payment Amount (₹)',
            border: OutlineInputBorder(borderRadius: BorderRadius.zero),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: heroGreen,
              foregroundColor: Colors.white,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.zero,
              ),
            ),
            onPressed: () async {
              final amt = double.tryParse(amtCtrl.text.trim());
              if (amt == null || amt <= 0) return;
              await _ledger.recordCardStatementPayment(
                bankName: card.bankName,
                last4: card.last4,
                paidAmount: amt,
                statementAmount: card.statementAmount > 0
                    ? card.statementAmount
                    : card.outstandingDue,
              );
              if (ctx.mounted) Navigator.pop(ctx, true);
            },
            child: const Text('RECORD PAYMENT'),
          ),
        ],
      ),
    );
    amtCtrl.dispose();
    if (ok == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final totalDue = _cards.fold(0.0, (s, c) => s + c.outstandingDue);
    final totalLimit = _cards.fold(0.0, (s, c) => s + c.creditLimit);
    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        title: const Text(
          'Credit Cards',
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
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded, color: heroGreen, size: 26),
            onPressed: _showAddCardDialog,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: heroGreen))
          : _cards.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.credit_card_outlined,
                      size: 52,
                      color: textMuted,
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'No credit cards tracked yet',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: textMuted,
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: heroGreen,
                        foregroundColor: Colors.white,
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.zero,
                        ),
                      ),
                      onPressed: _showAddCardDialog,
                      child: const Text('ADD CREDIT CARD'),
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cardBg,
                    border: Border.all(color: borderColor),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'TOTAL OUTSTANDING',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: textMuted,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _fmt(totalDue),
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: textDark,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            const Text(
                              'COMBINED LIMIT',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: textMuted,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              totalLimit > 0 ? _fmt(totalLimit) : 'Unknown',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: heroGreen,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                ..._cards.map((c) {
                  final pct = (c.utilizationRatio * 100).round();
                  final barColor = pct >= 70
                      ? const Color(0xFFDC2626)
                      : pct >= 30
                      ? saffron
                      : heroGreen;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: cardBg,
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                '${c.cardName} (XX${c.last4})',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: textDark,
                                ),
                              ),
                            ),
                            if (c.dueDate != null)
                              Text(
                                'Due ${c.dueDate}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: saffron,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        LinearProgressIndicator(
                          value: c.utilizationRatio,
                          minHeight: 7,
                          borderRadius: BorderRadius.zero,
                          backgroundColor: canvasBg,
                          valueColor: AlwaysStoppedAnimation(barColor),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 14,
                          runSpacing: 6,
                          children: [
                            Text(
                              'Due: ${_fmt(c.outstandingDue)}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: textDark,
                              ),
                            ),
                            if (c.availableCredit != null)
                              Text(
                                'Avl Limit: ${_fmt(c.availableCredit!)}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: textMuted,
                                ),
                              ),
                            Text(
                              'Utilization: $pct%',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: barColor,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerRight,
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: heroGreen),
                              shape: const RoundedRectangleBorder(
                                borderRadius: BorderRadius.zero,
                              ),
                            ),
                            onPressed: () => _recordPayment(c),
                            child: const Text(
                              'RECORD BILL PAYMENT',
                              style: TextStyle(
                                color: heroGreen,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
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
}
