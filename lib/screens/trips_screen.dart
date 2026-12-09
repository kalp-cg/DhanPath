import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/smart_ledger_service.dart';

class TripsScreen extends StatefulWidget {
  const TripsScreen({super.key});

  @override
  State<TripsScreen> createState() => _TripsScreenState();
}

class _TripsScreenState extends State<TripsScreen> {
  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const saffron = Color(0xFFD97706);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);

  final _ledger = SmartLedgerService();
  List<TransactionGroup> _groups = [];
  Map<int, Map<String, double>> _categoryTotals = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final groups = await _ledger.getTransactionGroups();
    final totals = <int, Map<String, double>>{};
    for (final g in groups) {
      if (g.id != null) {
        totals[g.id!] = await _ledger.getGroupCategoryTotals(g.id!);
      }
    }
    if (mounted) {
      setState(() {
        _groups = groups;
        _categoryTotals = totals;
        _loading = false;
      });
    }
  }

  String _fmt(double v) => '₹${NumberFormat('#,##,##0.##').format(v)}';

  Future<void> _addTripDialog() async {
    final nameCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    var range = DateTimeRange(
      start: DateTime.now().subtract(const Duration(days: 3)),
      end: DateTime.now(),
    );
    bool autoAttach = true;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
          backgroundColor: cardBg,
          title: const Text(
            'NEW TRIP / EVENT GROUP',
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
                    labelText: 'Trip or Event Name',
                    border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.zero,
                    ),
                  ),
                  onPressed: () async {
                    final picked = await showDateRangePicker(
                      context: ctx,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2035),
                      initialDateRange: range,
                    );
                    if (picked != null) {
                      setDlgState(() => range = picked);
                    }
                  },
                  child: Text(
                    '${DateFormat('dd MMM').format(range.start)} → ${DateFormat('dd MMM yyyy').format(range.end)}',
                  ),
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: autoAttach,
                  activeThumbColor: heroGreen,
                  title: const Text(
                    'Auto-attach matching date expenses',
                    style: TextStyle(fontSize: 13),
                  ),
                  onChanged: (v) => setDlgState(() => autoAttach = v),
                ),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Notes (optional)',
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
                if (nameCtrl.text.trim().isEmpty) return;
                await _ledger.saveTransactionGroup(
                  TransactionGroup(
                    name: nameCtrl.text.trim(),
                    startDate: range.start,
                    endDate: range.end,
                    autoAttach: autoAttach,
                    notes: notesCtrl.text.trim().isEmpty
                        ? null
                        : notesCtrl.text.trim(),
                  ),
                );
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: const Text('CREATE'),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
    notesCtrl.dispose();
    if (ok == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        title: const Text(
          'Trips & Events',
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
            onPressed: _addTripDialog,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: heroGreen))
          : _groups.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.flight_takeoff_outlined,
                      size: 52,
                      color: textMuted,
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Group trip or event expenses cleanly in one folder',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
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
                      onPressed: _addTripDialog,
                      child: const Text('CREATE TRIP / EVENT'),
                    ),
                  ],
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _groups.length,
              itemBuilder: (context, i) {
                final g = _groups[i];
                final cats = _categoryTotals[g.id] ?? const {};
                final totalSpent = cats.values.fold(0.0, (a, b) => a + b);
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
                              g.name,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: textDark,
                              ),
                            ),
                          ),
                          Text(
                            _fmt(totalSpent),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: heroGreen,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${DateFormat('dd MMM').format(g.startDate)} – ${DateFormat('dd MMM yyyy').format(g.endDate)}',
                        style: const TextStyle(fontSize: 12, color: textMuted),
                      ),
                      if (cats.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: cats.entries
                              .map(
                                (e) => Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: canvasBg,
                                    border: Border.all(color: borderColor),
                                  ),
                                  child: Text(
                                    '${e.key}: ${_fmt(e.value)}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: textDark,
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        children: [
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: saffron),
                              shape: const RoundedRectangleBorder(
                                borderRadius: BorderRadius.zero,
                              ),
                            ),
                            onPressed: () async {
                              if (g.id == null) return;
                              final count = await _ledger
                                  .autoAttachGroupTransactions(g.id!);
                              await _load();
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Attached $count matching transactions.',
                                  ),
                                ),
                              );
                            },
                            child: const Text(
                              'SYNC DATES',
                              style: TextStyle(
                                color: saffron,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () async {
                              if (g.id == null) return;
                              await _ledger.deleteTransactionGroup(g.id!);
                              await _load();
                            },
                            child: const Text(
                              'DELETE',
                              style: TextStyle(
                                color: Color(0xFFDC2626),
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
