import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/transaction_model.dart';
import '../services/split_bill_service.dart';
import '../services/user_preferences_service.dart';

class SplitExpenseSheet extends StatefulWidget {
  final Transaction transaction;
  final SplitBillService? service;
  final SplitBillRecord? existingSplit;

  const SplitExpenseSheet({
    super.key,
    required this.transaction,
    this.service,
    this.existingSplit,
  });

  static Future<bool?> show(
    BuildContext context, {
    required Transaction transaction,
    SplitBillService? service,
    SplitBillRecord? existingSplit,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SplitExpenseSheet(
        transaction: transaction,
        service: service,
        existingSplit: existingSplit,
      ),
    );
  }

  @override
  State<SplitExpenseSheet> createState() => _SplitExpenseSheetState();
}

class _SplitExpenseSheetState extends State<SplitExpenseSheet> {
  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);
  static const sageTint = Color(0xFFDEE7DF);

  late final SplitBillService _service;
  final List<_PersonRowState> _rows = [];
  bool _equalSplit = true;
  bool _includeMe = true;
  bool _isSaving = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? SplitBillService();
    final existing = widget.existingSplit;
    if (existing != null && existing.participants.isNotEmpty) {
      for (final p in existing.participants) {
        final row = _PersonRowState();
        row.nameController.text = p.personName;
        row.amountController.text = _fmt(p.shareAmount);
        _rows.add(row);
      }
      if (_matchesEqualSplit(existing.participants, includeMe: true)) {
        _equalSplit = true;
        _includeMe = true;
      } else if (_matchesEqualSplit(existing.participants, includeMe: false)) {
        _equalSplit = true;
        _includeMe = false;
      } else {
        _equalSplit = false;
      }
    } else {
      _addRow();
    }
  }

  bool _matchesEqualSplit(
    List<SplitPersonRecord> participants, {
    required bool includeMe,
  }) {
    final totalPeople = includeMe ? participants.length + 1 : participants.length;
    final expected = SplitBillService.calculateEqualShares(
      totalAmount: widget.transaction.amount,
      totalPeople: totalPeople,
      includeMe: includeMe,
    ).othersShares;
    if (expected.length != participants.length) return false;
    for (var i = 0; i < participants.length; i++) {
      if ((participants[i].shareAmount - expected[i]).abs() >= 0.01) {
        return false;
      }
    }
    return true;
  }

  @override
  void dispose() {
    for (final row in _rows) {
      row.dispose();
    }
    super.dispose();
  }

  void _addRow() {
    setState(() {
      _rows.add(_PersonRowState());
    });
  }

  void _removeRow(int index) {
    if (_rows.length <= 1) return;
    setState(() {
      final removed = _rows.removeAt(index);
      removed.dispose();
    });
  }

  ({List<double> othersShares, double myShare}) _previewShares() {
    if (_equalSplit) {
      final count = _rows.length;
      final totalPeople = _includeMe ? count + 1 : count;
      return SplitBillService.calculateEqualShares(
        totalAmount: widget.transaction.amount,
        totalPeople: totalPeople,
        includeMe: _includeMe,
      );
    }
    final customShares = _rows
        .map((r) => double.tryParse(r.amountController.text.trim()) ?? 0.0)
        .toList();
    final sum = customShares.fold<double>(0.0, (a, b) => a + b);
    final myShare = (widget.transaction.amount - sum).clamp(
      0.0,
      widget.transaction.amount,
    );
    return (othersShares: customShares, myShare: myShare);
  }

  Future<void> _save() async {
    if (_isSaving) return;
    final preview = _previewShares();
    final participants = <SplitParticipantInput>[];
    for (var i = 0; i < _rows.length; i++) {
      final name = _rows[i].nameController.text.trim();
      final share = preview.othersShares[i];
      if (name.isEmpty) {
        _showError('Enter a name for person ${i + 1}.');
        return;
      }
      if (share <= 0) {
        _showError('Enter a valid amount for $name.');
        return;
      }
      participants.add(SplitParticipantInput(name: name, shareAmount: share));
    }

    final totalAssigned = participants.fold<double>(
      0.0,
      (sum, p) => sum + p.shareAmount,
    );
    if (totalAssigned > widget.transaction.amount + 0.01) {
      _showError('Split shares exceed the total expense amount.');
      return;
    }

    setState(() {
      _isSaving = true;
      _errorText = null;
    });
    try {
      await _service.createSplitForTransaction(
        transaction: widget.transaction,
        participants: participants,
      );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _errorText = e.toString().replaceFirst('Invalid argument(s): ', '');
        });
      }
    }
  }

  void _showError(String message) {
    setState(() => _errorText = message);
  }

  String _fmt(double value) => value == value.truncateToDouble()
      ? value.toInt().toString()
      : value.toStringAsFixed(2);

  @override
  Widget build(BuildContext context) {
    final symbol = CurrencyHelper.symbol;
    final preview = _previewShares();
    final total = widget.transaction.amount;
    final owedTotal = preview.othersShares.fold<double>(0.0, (a, b) => a + b);

    return Container(
      color: cardBg,
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 18,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'SPLIT EXPENSE',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                      color: heroGreen,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 20, color: textDark),
                  onPressed: _isSaving ? null : () => Navigator.pop(context),
                ),
              ],
            ),
            Text(
              '${widget.transaction.merchantName} · $symbol${_fmt(total)}',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: textDark,
              ),
            ),
            const SizedBox(height: 12),

            // Mode switcher
            Container(
              decoration: BoxDecoration(border: Border.all(color: borderColor)),
              child: Row(
                children: [
                  _modeButton('Equal split', _equalSplit, () {
                    setState(() => _equalSplit = true);
                  }),
                  _modeButton('Custom', !_equalSplit, () {
                    setState(() => _equalSplit = false);
                  }),
                ],
              ),
            ),

            if (_equalSplit) ...[
              const SizedBox(height: 10),
              InkWell(
                onTap: () => setState(() => _includeMe = !_includeMe),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: canvasBg,
                    border: Border.all(color: borderColor),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _includeMe
                            ? Icons.check_box_rounded
                            : Icons.check_box_outline_blank_rounded,
                        color: heroGreen,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Include my share in equal split',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: textDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],

            const SizedBox(height: 12),

            for (var i = 0; i < _rows.length; i++) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _rows[i].nameController,
                        textCapitalization: TextCapitalization.words,
                        decoration: InputDecoration(
                          labelText: 'Person ${i + 1}',
                          hintText: 'e.g. Rahul',
                          filled: true,
                          fillColor: canvasBg,
                          isDense: true,
                          border: const OutlineInputBorder(
                            borderRadius: BorderRadius.zero,
                            borderSide: BorderSide(color: borderColor),
                          ),
                          enabledBorder: const OutlineInputBorder(
                            borderRadius: BorderRadius.zero,
                            borderSide: BorderSide(color: borderColor),
                          ),
                          focusedBorder: const OutlineInputBorder(
                            borderRadius: BorderRadius.zero,
                            borderSide: BorderSide(color: heroGreen),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (_equalSplit)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: sageTint,
                          border: Border.all(color: borderColor),
                        ),
                        child: Text(
                          '$symbol${_fmt(preview.othersShares[i])}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: heroGreen,
                          ),
                        ),
                      )
                    else
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _rows[i].amountController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: 'Owes ($symbol)',
                            filled: true,
                            fillColor: canvasBg,
                            isDense: true,
                            border: const OutlineInputBorder(
                              borderRadius: BorderRadius.zero,
                              borderSide: BorderSide(color: borderColor),
                            ),
                            enabledBorder: const OutlineInputBorder(
                              borderRadius: BorderRadius.zero,
                              borderSide: BorderSide(color: borderColor),
                            ),
                            focusedBorder: const OutlineInputBorder(
                              borderRadius: BorderRadius.zero,
                              borderSide: BorderSide(color: heroGreen),
                            ),
                          ),
                        ),
                      ),
                    if (_rows.length > 1)
                      IconButton(
                        icon: const Icon(
                          Icons.remove_circle_outline,
                          size: 20,
                          color: textMuted,
                        ),
                        onPressed: () => _removeRow(i),
                      ),
                  ],
                ),
              ),
            ],

            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _addRow,
                icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                label: const Text(
                  'ADD ANOTHER PERSON',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                ),
                style: TextButton.styleFrom(foregroundColor: heroGreen),
              ),
            ),

            const SizedBox(height: 8),

            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: canvasBg,
                border: Border.all(color: borderColor),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      'Your share: $symbol${_fmt(preview.myShare)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: textDark,
                      ),
                    ),
                  ),
                  Flexible(
                    child: Text(
                      'Owed to you: $symbol${_fmt(owedTotal)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: heroGreen,
                      ),
                      textAlign: TextAlign.end,
                    ),
                  ),
                ],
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

            if (widget.existingSplit?.participants.any((p) => p.isPaid) ?? false) ...[
              const SizedBox(height: 8),
              const Text(
                'Paid status stays checked for unchanged name and share amounts.',
                style: TextStyle(fontSize: 11.5, color: textMuted),
              ),
            ],

            const SizedBox(height: 14),

            SizedBox(
              height: 48,
              child: ElevatedButton(
                onPressed: _isSaving ? null : _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: heroGreen,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.zero,
                  ),
                ),
                child: _isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'SAVE SPLIT',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _modeButton(String label, bool selected, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          color: selected ? heroGreen : canvasBg,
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
}

class _PersonRowState {
  final TextEditingController nameController = TextEditingController();
  final TextEditingController amountController = TextEditingController();

  void dispose() {
    nameController.dispose();
    amountController.dispose();
  }
}
