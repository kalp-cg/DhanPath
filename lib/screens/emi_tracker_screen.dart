import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/database_helper.dart';
import '../services/smart_ledger_service.dart';

class EmiTrackerScreen extends StatefulWidget {
  const EmiTrackerScreen({super.key});

  @override
  State<EmiTrackerScreen> createState() => _EmiTrackerScreenState();
}

class _EmiTrackerScreenState extends State<EmiTrackerScreen> {
  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const saffron = Color(0xFFD97706);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);

  final _ledger = SmartLedgerService();
  List<Map<String, dynamic>> _emis = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final rows = await DatabaseHelper.instance.getAllEmis();
    if (mounted) {
      setState(() {
        _emis = rows;
        _loading = false;
      });
    }
  }

  String _fmt(double v) => '₹${NumberFormat('#,##,##0.##').format(v)}';

  Future<void> _addEmiDialog() async {
    final lenderCtrl = TextEditingController();
    final principalCtrl = TextEditingController();
    final emiCtrl = TextEditingController();
    final tenureCtrl = TextEditingController(text: '12');
    final dueDayCtrl = TextEditingController();
    final paidCtrl = TextEditingController(text: '0');
    String type = 'No-Cost / Card EMI';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        backgroundColor: cardBg,
        title: const Text(
          'ADD EMI SCHEDULE',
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
                controller: lenderCtrl,
                decoration: const InputDecoration(
                  labelText: 'Lender / Card / Product',
                  border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: type,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'EMI Type',
                  border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                ),
                items:
                    const [
                          'No-Cost / Card EMI',
                          'Personal Loan',
                          'Home Loan',
                          'Vehicle Loan',
                          'Education Loan',
                        ]
                        .map(
                          (t) => DropdownMenuItem(
                            value: t,
                            child: Text(t, overflow: TextOverflow.ellipsis),
                          ),
                        )
                        .toList(),
                onChanged: (v) {
                  if (v != null) type = v;
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: principalCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Principal Amount (₹)',
                  border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: emiCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Monthly EMI (₹)',
                  border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: tenureCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Tenure (mo)',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.zero,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: paidCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Paid (mo)',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.zero,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: dueDayCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Due day of the month (1-31)',
                  helperText: 'You are reminded the day before',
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
              final principal = double.tryParse(principalCtrl.text.trim()) ?? 0;
              final emi = double.tryParse(emiCtrl.text.trim()) ?? 0;
              final tenure = int.tryParse(tenureCtrl.text.trim()) ?? 1;
              final paid = int.tryParse(paidCtrl.text.trim()) ?? 0;
              final dueDay = int.tryParse(dueDayCtrl.text.trim()) ?? 0;
              if (lenderCtrl.text.trim().isEmpty ||
                  emi <= 0 ||
                  tenure <= 0 ||
                  dueDay < 1 ||
                  dueDay > 31) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Enter the lender, EMI, tenure and due day.'),
                  ),
                );
                return;
              }
              final p = principal > 0 ? principal : emi * tenure;
              final outstanding = (p - (p / tenure) * paid).clamp(0.0, p);
              final today = DateTime.now();
              final now = today.toIso8601String();
              await DatabaseHelper.instance.insertEmi({
                'lender_name': lenderCtrl.text.trim(),
                'type': type,
                'principal_amount': p,
                'emi_amount': emi,
                'interest_rate': 0.0,
                'tenure_months': tenure,
                'paid_months': paid,
                // Only the day of the month is used. January has all 31.
                'start_date': DateTime(
                  today.year,
                  1,
                  dueDay,
                ).toIso8601String(),
                'current_outstanding': outstanding,
                'is_active': 1,
                'created_at': now,
                'updated_at': now,
              });
              if (ctx.mounted) Navigator.pop(ctx, true);
            },
            child: const Text('ADD EMI'),
          ),
        ],
      ),
    );
    lenderCtrl.dispose();
    principalCtrl.dispose();
    emiCtrl.dispose();
    tenureCtrl.dispose();
    paidCtrl.dispose();
    dueDayCtrl.dispose();
    if (ok == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final monthlyTotal = _emis.fold(
      0.0,
      (s, e) => s + ((e['emi_amount'] as num?)?.toDouble() ?? 0.0),
    );
    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        title: const Text(
          'EMI Tracker',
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
            onPressed: _addEmiDialog,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: heroGreen))
          : _emis.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.payments_outlined,
                      size: 52,
                      color: textMuted,
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'No active EMIs tracked',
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
                      onPressed: _addEmiDialog,
                      child: const Text('ADD EMI'),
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'MONTHLY EMI COMMITMENT',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: textMuted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${_fmt(monthlyTotal)} / mo · ${_emis.length} active',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: textDark,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                ..._emis.map((emi) {
                  final id = (emi['id'] as num).toInt();
                  final paid = (emi['paid_months'] as num?)?.toInt() ?? 0;
                  final tenure = (emi['tenure_months'] as num?)?.toInt() ?? 1;
                  final ratio = (paid / tenure).clamp(0.0, 1.0);
                  final emiAmt = (emi['emi_amount'] as num?)?.toDouble() ?? 0.0;
                  final out =
                      (emi['current_outstanding'] as num?)?.toDouble() ?? 0.0;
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
                                (emi['lender_name'] ?? 'EMI').toString(),
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: textDark,
                                ),
                              ),
                            ),
                            Text(
                              '${_fmt(emiAmt)}/mo',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: saffron,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                          value: ratio,
                          minHeight: 7,
                          borderRadius: BorderRadius.zero,
                          backgroundColor: canvasBg,
                          valueColor: const AlwaysStoppedAnimation(heroGreen),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 12,
                          runSpacing: 4,
                          children: [
                            Text(
                              '$paid / $tenure paid',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: textDark,
                              ),
                            ),
                            Text(
                              'Remaining: ${_fmt(out)}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: textMuted,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton(
                              onPressed: () async {
                                await DatabaseHelper.instance.deleteEmi(id);
                                await _load();
                              },
                              child: const Text(
                                'DELETE',
                                style: TextStyle(color: Color(0xFFDC2626)),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: heroGreen,
                                foregroundColor: Colors.white,
                                shape: const RoundedRectangleBorder(
                                  borderRadius: BorderRadius.zero,
                                ),
                              ),
                              onPressed: () async {
                                await _ledger.recordEmiInstallment(id);
                                await _load();
                              },
                              child: const Text('PAY INSTALLMENT'),
                            ),
                          ],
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
