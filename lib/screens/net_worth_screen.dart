import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/database_helper.dart';
import '../services/smart_ledger_service.dart';

class NetWorthScreen extends StatefulWidget {
  const NetWorthScreen({super.key});

  @override
  State<NetWorthScreen> createState() => _NetWorthScreenState();
}

class _NetWorthScreenState extends State<NetWorthScreen> {
  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const saffron = Color(0xFFD97706);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);

  List<Map<String, dynamic>> _assets = [];
  List<Map<String, dynamic>> _liabilities = [];
  List<Map<String, dynamic>> _history = [];
  double _linkedAccountsBalance = 0.0;
  double _cardDues = 0.0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final db = DatabaseHelper.instance;
    final assets = await db.getAllAssets();
    final liabilities = await db.getAllLiabilities();
    final history = await db.getNetWorthHistory(6);
    final ledger = SmartLedgerService();
    final accs = await ledger.getAllAccountsRaw();
    final cards = await ledger.getCreditCardSummaries();

    final bankBal = accs
        .where((a) => a['account_type'] != 'Credit Card')
        .fold(
          0.0,
          (s, a) => s + ((a['current_balance'] as num?)?.toDouble() ?? 0.0),
        );
    final dues = cards.fold(0.0, (s, c) => s + c.outstandingDue);

    if (mounted) {
      setState(() {
        _assets = assets;
        _liabilities = liabilities;
        _history = history;
        _linkedAccountsBalance = bankBal;
        _cardDues = dues;
        _loading = false;
      });
    }
  }

  String _fmt(double v) => '₹${NumberFormat('#,##,##0.##').format(v)}';

  Future<void> _addItemDialog({required bool isAsset}) async {
    final nameCtrl = TextEditingController();
    final valCtrl = TextEditingController();
    String category = isAsset ? 'Investments / Mutual Funds' : 'Loan';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        backgroundColor: cardBg,
        title: Text(
          isAsset ? 'ADD ASSET' : 'ADD LIABILITY',
          style: const TextStyle(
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
                decoration: InputDecoration(
                  labelText: isAsset
                      ? 'Asset Name (e.g. PPF, Gold)'
                      : 'Liability Name',
                  border: const OutlineInputBorder(
                    borderRadius: BorderRadius.zero,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: category,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Category',
                  border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                ),
                items:
                    (isAsset
                            ? const [
                                'Investments / Mutual Funds',
                                'Fixed Deposit / Bonds',
                                'Gold / Jewellery',
                                'Property / Real Estate',
                                'Cash / Savings',
                              ]
                            : const [
                                'Loan',
                                'Home Loan',
                                'Vehicle Loan',
                                'Education Loan',
                                'Credit Balance',
                              ])
                        .map(
                          (c) => DropdownMenuItem(
                            value: c,
                            child: Text(c, overflow: TextOverflow.ellipsis),
                          ),
                        )
                        .toList(),
                onChanged: (v) {
                  if (v != null) category = v;
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: valCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Current Value / Balance (₹)',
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
              final amt = double.tryParse(valCtrl.text.trim()) ?? 0.0;
              if (nameCtrl.text.trim().isEmpty || amt <= 0) return;
              final now = DateTime.now().toIso8601String();
              if (isAsset) {
                await DatabaseHelper.instance.insertAsset({
                  'name': nameCtrl.text.trim(),
                  'type': category,
                  'current_value': amt,
                  'valuation_date': now,
                  'is_active': 1,
                  'created_at': now,
                  'updated_at': now,
                });
              } else {
                await DatabaseHelper.instance.insertLiability({
                  'name': nameCtrl.text.trim(),
                  'type': category,
                  'current_balance': amt,
                  'balance_date': now,
                  'is_active': 1,
                  'created_at': now,
                  'updated_at': now,
                });
              }
              await DatabaseHelper.instance.createNetWorthSnapshot();
              if (ctx.mounted) Navigator.pop(ctx, true);
            },
            child: const Text('SAVE'),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
    valCtrl.dispose();
    if (ok == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final manualAssets = _assets.fold(
      0.0,
      (s, a) => s + ((a['current_value'] as num?)?.toDouble() ?? 0.0),
    );
    final manualLiabilities = _liabilities.fold(
      0.0,
      (s, l) => s + ((l['current_balance'] as num?)?.toDouble() ?? 0.0),
    );
    final totalAssets = manualAssets + _linkedAccountsBalance;
    final totalLiabilities = manualLiabilities + _cardDues;
    final netWorth = totalAssets - totalLiabilities;

    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        title: const Text(
          'Net Worth',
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
            tooltip: 'Save snapshot',
            icon: const Icon(Icons.bookmark_add_outlined, color: heroGreen),
            onPressed: () async {
              await DatabaseHelper.instance.createNetWorthSnapshot();
              await _load();
            },
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: heroGreen))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  color: heroGreen,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'TOTAL NET WORTH',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                          color: Colors.white70,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _fmt(netWorth),
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 16,
                        runSpacing: 6,
                        children: [
                          Text(
                            'Assets: ${_fmt(totalAssets)}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            'Liabilities: ${_fmt(totalLiabilities)}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFFFDE68A),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: heroGreen,
                          foregroundColor: Colors.white,
                          shape: const RoundedRectangleBorder(
                            borderRadius: BorderRadius.zero,
                          ),
                        ),
                        onPressed: () => _addItemDialog(isAsset: true),
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('ASSET'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: saffron),
                          shape: const RoundedRectangleBorder(
                            borderRadius: BorderRadius.zero,
                          ),
                        ),
                        onPressed: () => _addItemDialog(isAsset: false),
                        icon: const Icon(Icons.add, size: 16, color: saffron),
                        label: const Text(
                          'LIABILITY',
                          style: TextStyle(color: saffron),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text(
                  'ASSETS',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: textMuted,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: cardBg,
                    border: Border.all(color: borderColor),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          'Linked Bank & Cash Balances',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _fmt(_linkedAccountsBalance),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: heroGreen,
                        ),
                      ),
                    ],
                  ),
                ),
                ..._assets.map(
                  (a) => Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(12),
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
                              Text(
                                (a['name'] ?? '').toString(),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                (a['type'] ?? 'Asset').toString(),
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          _fmt((a['current_value'] as num?)?.toDouble() ?? 0),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: heroGreen,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.delete_outline,
                            size: 18,
                            color: Color(0xFFDC2626),
                          ),
                          onPressed: () async {
                            await DatabaseHelper.instance.deleteAsset(
                              (a['id'] as num).toInt(),
                            );
                            await _load();
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'LIABILITIES',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: textMuted,
                  ),
                ),
                const SizedBox(height: 8),
                if (_cardDues > 0)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cardBg,
                      border: Border.all(color: borderColor),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(
                          child: Text(
                            'Credit Card Outstanding',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _fmt(_cardDues),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: saffron,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (_liabilities.isEmpty && _cardDues <= 0)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: cardBg,
                      border: Border.all(color: borderColor),
                    ),
                    child: const Text(
                      'No liabilities tracked.',
                      style: TextStyle(fontSize: 12, color: textMuted),
                    ),
                  )
                else
                  ..._liabilities.map(
                    (l) => Container(
                      margin: const EdgeInsets.only(top: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: cardBg,
                        border: Border.all(color: borderColor),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              (l['name'] ?? '').toString(),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Text(
                            _fmt(
                              (l['current_balance'] as num?)?.toDouble() ?? 0,
                            ),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: saffron,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.delete_outline,
                              size: 18,
                              color: Color(0xFFDC2626),
                            ),
                            onPressed: () async {
                              await DatabaseHelper.instance.deleteLiability(
                                (l['id'] as num).toInt(),
                              );
                              await _load();
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                if (_history.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const Text(
                    'SNAPSHOT HISTORY',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                      color: textMuted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ..._history.map(
                    (h) => Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: cardBg,
                        border: Border.all(color: borderColor),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            (h['snapshot_date'] ?? '').toString(),
                            style: const TextStyle(
                              fontSize: 12,
                              color: textMuted,
                            ),
                          ),
                          Text(
                            _fmt((h['net_worth'] as num?)?.toDouble() ?? 0),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: textDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}
