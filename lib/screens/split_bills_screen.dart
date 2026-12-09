import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../services/split_bill_service.dart';
import '../services/user_preferences_service.dart';

class SplitBillsScreen extends StatefulWidget {
  final SplitBillService? service;
  final Future<void> Function(String text)? onShareReminder;

  const SplitBillsScreen({super.key, this.service, this.onShareReminder});

  @override
  State<SplitBillsScreen> createState() => _SplitBillsScreenState();
}

class _SplitBillsScreenState extends State<SplitBillsScreen> {
  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const saffronOrange = Color(0xFFD97706);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);
  static const sageTint = Color(0xFFDEE7DF);

  late final SplitBillService _service;
  List<SplitBillRecord> _bills = const [];
  double _owedToMe = 0;
  double _iOwe = 0;
  bool _isLoading = true;
  int _activeTab = 0; // 0: People, 1: Bills

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? SplitBillService();
    _load();
  }

  Future<void> _load() async {
    try {
      final bills = await _service.getAllSplits();
      final totals = await _service.getTotals();
      if (!mounted) return;
      setState(() {
        _bills = bills;
        _owedToMe = totals.owedToMe;
        _iOwe = totals.iOwe;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('Failed to load split bills: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _fmt(double amount) {
    if (amount >= 100000) {
      return '${(amount / 100000).toStringAsFixed(1)}L';
    }
    if (amount >= 1000) {
      return NumberFormat('#,##,###').format(amount.round());
    }
    return amount.toStringAsFixed(amount == amount.roundToDouble() ? 0 : 2);
  }

  Future<void> _shareReminder(PersonUdhaarBalance person) async {
    final msg = SplitBillService.buildReminderMessage(
      personName: person.personName,
      amount: person.net,
      billNames: person.billNames,
    );
    try {
      if (widget.onShareReminder != null) {
        await widget.onShareReminder!(msg);
      } else {
        await Share.share(msg);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open share sheet.')),
        );
      }
    }
  }

  Future<void> _settlePerson(PersonUdhaarBalance person) async {
    HapticFeedback.mediumImpact();
    await _service.settleAllForPerson(person.personName);
    await _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Settled all entries with ${person.personName}'),
        ),
      );
    }
  }

  Future<void> _toggleParticipant(
    SplitBillRecord bill,
    SplitPersonRecord person,
  ) async {
    HapticFeedback.selectionClick();
    await _service.markParticipantPaid(
      splitBillId: bill.id,
      participantId: person.id,
      paid: !person.isPaid,
    );
    await _load();
  }

  Future<void> _deleteBill(SplitBillRecord bill) async {
    await _service.deleteSplit(bill.id);
    await _load();
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Removed "${bill.billName}"')));
    }
  }

  Future<void> _openAddUdhaarDialog() async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _AddUdhaarDialog(service: _service),
    );
    if (saved == true) {
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final symbol = CurrencyHelper.symbol;
    final people = SplitBillService.summarizeByPerson(_bills);
    final net = _owedToMe - _iOwe;

    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        backgroundColor: canvasBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: textDark),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Splits & Udhaar',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: textDark,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Add split or udhaar',
            icon: const Icon(Icons.add_rounded, color: heroGreen, size: 26),
            onPressed: _openAddUdhaarDialog,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: heroGreen))
          : RefreshIndicator(
              color: heroGreen,
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                children: [
                  // ── Hero Card ──
                  Container(
                    padding: const EdgeInsets.all(20),
                    color: heroGreen,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'OWED TO YOU',
                                    style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '$symbol${_fmt(_owedToMe)}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 26,
                                      fontWeight: FontWeight.w800,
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
                                      color: Colors.white70,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '$symbol${_fmt(_iOwe)}',
                                    style: TextStyle(
                                      color: _iOwe > 0
                                          ? const Color(0xFFFDE68A)
                                          : Colors.white,
                                      fontSize: 26,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          color: const Color(0xFF0D3B20),
                          child: Text(
                            (_owedToMe == 0 && _iOwe == 0)
                                ? 'All settled up'
                                : net.abs() < 0.01
                                ? 'Balanced (${symbol}0 net)'
                                : net > 0
                                ? 'Net +$symbol${_fmt(net)} in your favour'
                                : 'Net -$symbol${_fmt(net.abs())} to pay back',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // ── Switcher ──
                  Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: borderColor),
                    ),
                    child: Row(
                      children: [
                        _tabBtn('People (${people.length})', 0),
                        _tabBtn('Bills (${_bills.length})', 1),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  if (_activeTab == 0) ...[
                    if (people.isEmpty)
                      _emptyCard(
                        title: 'No unsettled balances',
                        subtitle:
                            'Open any expense to split it, or tap + to record udhaar.',
                      )
                    else
                      ...people.map((p) => _buildPersonCard(p, symbol)),
                  ] else ...[
                    if (_bills.isEmpty)
                      _emptyCard(
                        title: 'No split bills yet',
                        subtitle:
                            'Tap Split Expense on any transaction or + above.',
                      )
                    else
                      ..._bills.map((b) => _buildBillCard(b, symbol)),
                  ],
                  const SizedBox(height: 24),
                ],
              ),
            ),
    );
  }

  Widget _tabBtn(String label, int idx) {
    final selected = _activeTab == idx;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _activeTab = idx),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          color: selected ? heroGreen : cardBg,
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : textDark,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _emptyCard({required String title, required String subtitle}) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardBg,
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: textDark,
            ),
          ),
          const SizedBox(height: 6),
          Text(subtitle, style: const TextStyle(color: textMuted, height: 1.4)),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: _openAddUdhaarDialog,
            icon: const Icon(Icons.add, size: 16),
            label: const Text('ADD UDHAAR'),
            style: ElevatedButton.styleFrom(
              backgroundColor: heroGreen,
              foregroundColor: Colors.white,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.zero,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPersonCard(PersonUdhaarBalance person, String symbol) {
    final isSettledNet = person.net.abs() < 0.01;
    final owesMe = person.net > 0.009;
    final amountStr = '$symbol${_fmt(person.net.abs())}';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final maxTrailing =
                  ((constraints.maxWidth - 58).clamp(72.0, 600.0)) * 0.52;
              return Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    color: sageTint,
                    child: Center(
                      child: Text(
                        person.personName.isNotEmpty
                            ? person.personName[0].toUpperCase()
                            : '?',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: heroGreen,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          person.personName,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: textDark,
                          ),
                        ),
                        Text(
                          '${person.unsettledBillCount} ${person.unsettledBillCount == 1 ? 'bill' : 'bills'}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxTrailing),
                    child: Text(
                      isSettledNet
                          ? 'Balanced (${symbol}0 net)'
                          : owesMe
                          ? 'Owes $amountStr'
                          : 'You owe $amountStr',
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: isSettledNet
                            ? textMuted
                            : owesMe
                            ? heroGreen
                            : saffronOrange,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              if (owesMe) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _shareReminder(person),
                    icon: const Icon(Icons.share_outlined, size: 16),
                    label: const Text('REMIND'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: textDark,
                      side: const BorderSide(color: borderColor),
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.zero,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _settlePerson(person),
                  icon: const Icon(Icons.check_rounded, size: 16),
                  label: const Text('MARK SETTLED'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: heroGreen,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.zero,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBillCard(SplitBillRecord bill, String symbol) {
    final dateStr = DateFormat('d MMM').format(bill.billDate);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      bill.billName,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$dateStr · Total $symbol${_fmt(bill.totalAmount)} · Your share $symbol${_fmt(bill.myShare)}',
                      style: const TextStyle(fontSize: 12, color: textMuted),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                color: bill.isSettled ? sageTint : const Color(0xFFFEF3C7),
                child: Text(
                  bill.status.toUpperCase(),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: bill.isSettled ? heroGreen : saffronOrange,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Delete split',
                icon: const Icon(
                  Icons.delete_outline,
                  size: 18,
                  color: textMuted,
                ),
                onPressed: () => _deleteBill(bill),
              ),
            ],
          ),
          if (bill.participants.isNotEmpty) ...[
            const Divider(color: borderColor, height: 18),
            for (final p in bill.participants)
              InkWell(
                onTap: () => _toggleParticipant(bill, p),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Icon(
                        p.isPaid
                            ? Icons.check_box_rounded
                            : Icons.check_box_outline_blank_rounded,
                        size: 20,
                        color: p.isPaid ? heroGreen : textMuted,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          p.personName,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: p.isPaid ? textMuted : textDark,
                            decoration: p.isPaid
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                      ),
                      Text(
                        '$symbol${_fmt(p.shareAmount)}',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: p.isPaid ? textMuted : textDark,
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

class _AddUdhaarDialog extends StatefulWidget {
  final SplitBillService service;

  const _AddUdhaarDialog({required this.service});

  @override
  State<_AddUdhaarDialog> createState() => _AddUdhaarDialogState();
}

class _AddUdhaarDialogState extends State<_AddUdhaarDialog> {
  final _titleCtrl = TextEditingController();
  final _personCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  bool _paidByMe = true;
  bool _saving = false;
  String? _errorText;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _personCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _personCtrl.text.trim();
    final title = _titleCtrl.text.trim();
    final amount = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    if (name.isEmpty) {
      setState(() => _errorText = 'Enter a person name.');
      return;
    }
    if (title.isEmpty) {
      setState(() => _errorText = 'Enter what this is for.');
      return;
    }
    if (amount < 0.01) {
      setState(() {
        _errorText =
            'Enter an amount of at least ${CurrencyHelper.symbol}0.01.';
      });
      return;
    }

    setState(() {
      _saving = true;
      _errorText = null;
    });
    try {
      await widget.service.createStandaloneUdhaar(
        billName: title,
        totalAmount: amount,
        isPaidByMe: _paidByMe,
        participants: [SplitParticipantInput(name: name, shareAmount: amount)],
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _errorText = e.toString().replaceFirst('Invalid argument(s): ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      backgroundColor: _SplitBillsScreenState.cardBg,
      title: const Text(
        'ADD SPLIT / UDHAAR',
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
          color: _SplitBillsScreenState.heroGreen,
        ),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              decoration: BoxDecoration(
                border: Border.all(color: _SplitBillsScreenState.borderColor),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _paidByMe = true),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        color: _paidByMe
                            ? _SplitBillsScreenState.heroGreen
                            : _SplitBillsScreenState.canvasBg,
                        child: Center(
                          child: Text(
                            'Owes me',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: _paidByMe
                                  ? Colors.white
                                  : _SplitBillsScreenState.textDark,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _paidByMe = false),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        color: !_paidByMe
                            ? _SplitBillsScreenState.saffronOrange
                            : _SplitBillsScreenState.canvasBg,
                        child: Center(
                          child: Text(
                            'I owe',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: !_paidByMe
                                  ? Colors.white
                                  : _SplitBillsScreenState.textDark,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _personCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Person name',
                hintText: 'e.g. Rahul',
                border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _titleCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'For what',
                hintText: 'e.g. Lunch, Auto, Chai',
                border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Share amount (${CurrencyHelper.symbol})',
                border: const OutlineInputBorder(
                  borderRadius: BorderRadius.zero,
                ),
                isDense: true,
              ),
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 10),
              Text(
                _errorText!,
                style: const TextStyle(
                  color: Color(0xFFDC2626),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text(
            'CANCEL',
            style: TextStyle(
              color: _SplitBillsScreenState.textMuted,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: _SplitBillsScreenState.heroGreen,
            foregroundColor: Colors.white,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.zero,
            ),
          ),
          onPressed: _saving ? null : _save,
          child: const Text(
            'SAVE',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }
}
