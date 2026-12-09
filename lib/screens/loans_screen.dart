import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/transaction_model.dart';
import '../services/smart_ledger_service.dart';

class LoansScreen extends StatefulWidget {
  final int initialTab;

  const LoansScreen({super.key, this.initialTab = 0});

  @override
  State<LoansScreen> createState() => _LoansScreenState();
}

class _LoansScreenState extends State<LoansScreen>
    with SingleTickerProviderStateMixin {
  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const saffron = Color(0xFFD97706);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);

  final _ledger = SmartLedgerService();
  late TabController _tabs;
  List<LoanRecord> _loans = [];
  List<Transaction> _reimbursables = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTab,
    );
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final loans = await _ledger.getLoans();
    final reimb = await _ledger.getReimbursableTransactions();
    if (mounted) {
      setState(() {
        _loans = loans;
        _reimbursables = reimb;
        _loading = false;
      });
    }
  }

  String _fmt(double v) => '₹${NumberFormat('#,##,##0.##').format(v)}';

  Future<void> _addLoanDialog() async {
    final personCtrl = TextEditingController();
    final amtCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    String direction = 'LENT';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
          backgroundColor: cardBg,
          title: const Text(
            'ADD LOAN / UDHAAR',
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
                DropdownButtonFormField<String>(
                  initialValue: direction,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Direction',
                    border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'LENT',
                      child: Text('Lent (To Receive)'),
                    ),
                    DropdownMenuItem(
                      value: 'BORROWED',
                      child: Text('Borrowed (To Pay)'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setDlgState(() => direction = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: personCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Person Name',
                    border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amtCtrl,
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
                final amt = double.tryParse(amtCtrl.text.trim()) ?? 0;
                if (personCtrl.text.trim().isEmpty || amt <= 0) return;
                await _ledger.saveLoan(
                  personName: personCtrl.text.trim(),
                  direction: direction,
                  principalAmount: amt,
                  notes: notesCtrl.text.trim().isEmpty
                      ? null
                      : notesCtrl.text.trim(),
                );
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: const Text('SAVE'),
            ),
          ],
        ),
      ),
    );
    personCtrl.dispose();
    amtCtrl.dispose();
    notesCtrl.dispose();
    if (ok == true) await _load();
  }

  Future<void> _recordLoanPaymentDialog(LoanRecord loan) async {
    final amtCtrl = TextEditingController(
      text: loan.remainingAmount.toStringAsFixed(2),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        backgroundColor: cardBg,
        title: Text(
          'PAYMENT · ${loan.personName.toUpperCase()}',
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
            labelText: 'Amount (₹)',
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
              final amt = double.tryParse(amtCtrl.text.trim()) ?? 0;
              if (amt <= 0 || loan.id == null) return;
              await _ledger.addLoanPayment(loanId: loan.id!, amount: amt);
              if (ctx.mounted) Navigator.pop(ctx, true);
            },
            child: const Text('RECORD'),
          ),
        ],
      ),
    );
    amtCtrl.dispose();
    if (ok == true) await _load();
  }

  String _nextReimbursementStatus(String? current) {
    switch (current) {
      case 'pending':
        return 'submitted';
      case 'submitted':
        return 'reimbursed';
      default:
        return 'pending';
    }
  }

  @override
  Widget build(BuildContext context) {
    final lentTotal = _loans
        .where((l) => l.direction == 'LENT' && !l.isSettled)
        .fold(0.0, (s, l) => s + l.remainingAmount);
    final borrowedTotal = _loans
        .where((l) => l.direction == 'BORROWED' && !l.isSettled)
        .fold(0.0, (s, l) => s + l.remainingAmount);

    final pendingReimb = _reimbursables
        .where((t) => t.reimbursementStatus != 'reimbursed')
        .fold(0.0, (s, t) => s + t.amount);

    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        title: const Text(
          'Loans & Reimbursements',
          style: TextStyle(
            color: textDark,
            fontSize: 19,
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
            onPressed: _addLoanDialog,
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          labelColor: heroGreen,
          unselectedLabelColor: textMuted,
          indicatorColor: heroGreen,
          tabs: const [
            Tab(text: 'LOANS'),
            Tab(text: 'REIMBURSEMENTS'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: heroGreen))
          : TabBarView(
              controller: _tabs,
              children: [
                // ── Tab 1: Loans ──
                ListView(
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
                                  'YOU ARE OWED',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: textMuted,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _fmt(lentTotal),
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: heroGreen,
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
                                  'YOU OWE',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: textMuted,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _fmt(borrowedTotal),
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: saffron,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (_loans.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(
                          child: Text(
                            'No loans or personal udhaar recorded.',
                            style: TextStyle(color: textMuted),
                          ),
                        ),
                      )
                    else
                      ..._loans.map((l) {
                        final isLent = l.direction == 'LENT';
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: cardBg,
                            border: Border.all(color: borderColor),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      l.personName,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                        color: textDark,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    color: l.isSettled
                                        ? const Color(0xFFDEE7DF)
                                        : isLent
                                        ? const Color(0xFFECFDF5)
                                        : const Color(0xFFFFFBEB),
                                    child: Text(
                                      l.isSettled
                                          ? 'SETTLED'
                                          : (isLent ? 'LENT' : 'BORROWED'),
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        color: isLent ? heroGreen : saffron,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Remaining: ${_fmt(l.remainingAmount)} of ${_fmt(l.principalAmount)}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: textDark,
                                ),
                              ),
                              if (l.notes != null && l.notes!.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  l.notes!,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: textMuted,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                children: [
                                  if (!l.isSettled)
                                    OutlinedButton(
                                      style: OutlinedButton.styleFrom(
                                        side: const BorderSide(
                                          color: heroGreen,
                                        ),
                                        shape: const RoundedRectangleBorder(
                                          borderRadius: BorderRadius.zero,
                                        ),
                                      ),
                                      onPressed: () =>
                                          _recordLoanPaymentDialog(l),
                                      child: const Text(
                                        'RECORD PAYMENT',
                                        style: TextStyle(
                                          color: heroGreen,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  TextButton(
                                    onPressed: () async {
                                      if (l.id != null) {
                                        await _ledger.deleteLoan(l.id!);
                                        await _load();
                                      }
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
                      }),
                  ],
                ),

                // ── Tab 2: Reimbursements ──
                ListView(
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
                            'PENDING CLAIM AMOUNT',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: textMuted,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _fmt(pendingReimb),
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: saffron,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (_reimbursables.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(
                          child: Text(
                            'Mark any expense as Reimbursable from its Detail or Edit screen to track claims here.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: textMuted),
                          ),
                        ),
                      )
                    else
                      ..._reimbursables.map((t) {
                        final st = t.reimbursementStatus ?? 'pending';
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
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
                                    Text(
                                      t.merchantName,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: textDark,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${_fmt(t.amount)} · ${DateFormat('dd MMM yyyy').format(t.date)}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  side: BorderSide(
                                    color: st == 'reimbursed'
                                        ? heroGreen
                                        : saffron,
                                  ),
                                  shape: const RoundedRectangleBorder(
                                    borderRadius: BorderRadius.zero,
                                  ),
                                ),
                                onPressed: () async {
                                  if (t.id == null) return;
                                  await _ledger.updateReimbursementStatus(
                                    t.id!,
                                    _nextReimbursementStatus(st),
                                  );
                                  await _load();
                                },
                                child: Text(
                                  st.toUpperCase(),
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: st == 'reimbursed'
                                        ? heroGreen
                                        : saffron,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                  ],
                ),
              ],
            ),
    );
  }
}
