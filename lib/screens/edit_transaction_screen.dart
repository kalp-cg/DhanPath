import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/transaction_model.dart';
import '../providers/transaction_provider.dart';
import '../services/smart_ledger_service.dart';
import '../utils/transaction_edit.dart';
import '../widgets/merchant_rule_prompt.dart';

class EditTransactionScreen extends StatefulWidget {
  final Transaction transaction;

  const EditTransactionScreen({super.key, required this.transaction});

  @override
  State<EditTransactionScreen> createState() => _EditTransactionScreenState();
}

class _EditTransactionScreenState extends State<EditTransactionScreen> {
  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  late final TextEditingController _merchantController;
  late final TextEditingController _categoryController;
  late final TextEditingController _descriptionController;
  late DateTime _date;
  late TransactionType _type;
  String? _reimbursementStatus;
  int? _groupId;
  late bool _excludedFromAnalytics;
  List<TransactionGroup> _groups = [];
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final transaction = widget.transaction;
    _amountController = TextEditingController(
      text: transaction.amount.toString(),
    );
    _merchantController = TextEditingController(text: transaction.merchantName);
    _categoryController = TextEditingController(text: transaction.category);
    _descriptionController = TextEditingController(
      text: transaction.description ?? '',
    );
    _date = transaction.date;
    _type = transaction.type;
    _reimbursementStatus = transaction.reimbursementStatus;
    _groupId = transaction.groupId;
    _excludedFromAnalytics = transaction.excludedFromAnalytics;
    _loadGroups();
  }

  Future<void> _loadGroups() async {
    try {
      final groups = await SmartLedgerService().getTransactionGroups();
      if (mounted) setState(() => _groups = groups);
    } catch (_) {}
  }

  @override
  void dispose() {
    _amountController.dispose();
    _merchantController.dispose();
    _categoryController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _selectDate() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
      builder: (context, child) => Theme(
        data: Theme.of(
          context,
        ).copyWith(colorScheme: const ColorScheme.light(primary: heroGreen)),
        child: child!,
      ),
    );
    if (selected != null && mounted) {
      setState(() {
        _date = DateTime(
          selected.year,
          selected.month,
          selected.day,
          _date.hour,
          _date.minute,
          _date.second,
        );
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    late final Transaction updated;
    try {
      updated =
          applyTransactionEdits(
            original: widget.transaction,
            amountText: _amountController.text,
            merchantName: _merchantController.text,
            category: _categoryController.text,
            type: _type,
            date: _date,
            description: _descriptionController.text,
          ).copyWith(
            reimbursementStatus: _reimbursementStatus,
            clearReimbursementStatus: _reimbursementStatus == null,
            groupId: _groupId,
            clearGroupId: _groupId == null,
            excludedFromAnalytics: _excludedFromAnalytics,
          );
    } on FormatException catch (error) {
      _showMessage(error.message);
      return;
    }

    setState(() => _isSaving = true);
    final provider = context.read<TransactionProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final saved = await provider.updateTransaction(updated);
    if (!mounted) return;

    setState(() => _isSaving = false);
    if (saved) {
      Navigator.of(context).pop(updated);
      if (updated.category != widget.transaction.category) {
        // Messenger lives above this route, so the offer survives the pop.
        await offerMerchantRule(
          messenger: messenger,
          provider: provider,
          merchant: updated.merchantName,
          category: updated.category,
        );
      }
    } else {
      _showMessage(
        context.read<TransactionProvider>().errorMessage ??
            'Could not save this transaction. Try again.',
      );
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      ),
    );
  }

  String _typeLabel(TransactionType type) {
    switch (type) {
      case TransactionType.income:
        return 'Income';
      case TransactionType.expense:
        return 'Expense';
      case TransactionType.credit:
        return 'Credit';
      case TransactionType.transfer:
        return 'Transfer';
      case TransactionType.investment:
        return 'Investment';
      case TransactionType.balance_update:
        return 'Balance update';
    }
  }

  InputDecoration _decoration(String label) => InputDecoration(
    labelText: label,
    filled: true,
    fillColor: cardBg,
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
      borderSide: BorderSide(color: heroGreen, width: 1.5),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        title: const Text(
          'Edit transaction',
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
          tooltip: 'Close edit transaction',
          icon: const Icon(Icons.close_rounded, color: textDark),
          onPressed: _isSaving ? null : () => Navigator.pop(context),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            TextFormField(
              controller: _amountController,
              decoration: _decoration('Amount'),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                TextInputFormatter.withFunction((oldValue, newValue) {
                  final valid = RegExp(
                    r'^\d*\.?\d{0,2}$',
                  ).hasMatch(newValue.text);
                  return valid ? newValue : oldValue;
                }),
              ],
              validator: (value) {
                final amount = double.tryParse((value ?? '').trim());
                if (amount == null || !amount.isFinite || amount <= 0) {
                  return 'Enter an amount greater than zero';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _merchantController,
              decoration: _decoration('Merchant or source'),
              textCapitalization: TextCapitalization.words,
              validator: (value) => (value ?? '').trim().isEmpty
                  ? 'Enter a merchant or source'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _categoryController,
              decoration: _decoration('Category'),
              textCapitalization: TextCapitalization.words,
              validator: (value) =>
                  (value ?? '').trim().isEmpty ? 'Enter a category' : null,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<TransactionType>(
              value: _type,
              decoration: _decoration('Transaction type'),
              items: TransactionType.values
                  .map(
                    (type) => DropdownMenuItem(
                      value: type,
                      child: Text(_typeLabel(type)),
                    ),
                  )
                  .toList(),
              onChanged: _isSaving
                  ? null
                  : (type) {
                      if (type != null) setState(() => _type = type);
                    },
            ),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(border: Border.all(color: borderColor)),
              child: Material(
                color: cardBg,
                child: ListTile(
                  title: const Text('Date'),
                  subtitle: Text(
                    '${_date.day.toString().padLeft(2, '0')}/'
                    '${_date.month.toString().padLeft(2, '0')}/${_date.year}',
                  ),
                  trailing: const Icon(Icons.calendar_today_outlined),
                  onTap: _isSaving ? null : _selectDate,
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _descriptionController,
              decoration: _decoration('Note (optional)'),
              minLines: 2,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: _reimbursementStatus,
              isExpanded: true,
              decoration: _decoration('Reimbursement Status'),
              items: const [
                DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Not reimbursable'),
                ),
                DropdownMenuItem<String?>(
                  value: 'pending',
                  child: Text('Pending claim'),
                ),
                DropdownMenuItem<String?>(
                  value: 'submitted',
                  child: Text('Submitted claim'),
                ),
                DropdownMenuItem<String?>(
                  value: 'reimbursed',
                  child: Text('Reimbursed'),
                ),
              ],
              onChanged: _isSaving
                  ? null
                  : (v) => setState(() => _reimbursementStatus = v),
            ),
            if (_groups.isNotEmpty) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<int?>(
                initialValue: _groups.any((g) => g.id == _groupId)
                    ? _groupId
                    : null,
                isExpanded: true,
                decoration: _decoration('Trip / Event Group'),
                items: [
                  const DropdownMenuItem<int?>(
                    value: null,
                    child: Text('None'),
                  ),
                  ..._groups.map(
                    (g) => DropdownMenuItem<int?>(
                      value: g.id,
                      child: Text(g.name, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ],
                onChanged: _isSaving
                    ? null
                    : (v) => setState(() => _groupId = v),
              ),
            ],
            const SizedBox(height: 12),
            Material(
              color: cardBg,
              shape: const Border.fromBorderSide(
                BorderSide(color: borderColor),
              ),
              child: SwitchListTile(
                value: _excludedFromAnalytics,
                activeThumbColor: heroGreen,
                title: const Text(
                  'Exclude from reports & budgets',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                subtitle: const Text(
                  'Keeps balance history without affecting spending totals',
                  style: TextStyle(fontSize: 11, color: textMuted),
                ),
                onChanged: _isSaving
                    ? null
                    : (v) => setState(() => _excludedFromAnalytics = v),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Original SMS, account, and reference details are kept for your records.',
              style: TextStyle(color: textMuted, fontSize: 12, height: 1.4),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: SizedBox(
          height: 52,
          child: ElevatedButton.icon(
            onPressed: _isSaving ? null : _save,
            icon: _isSaving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.check_rounded),
            label: Text(_isSaving ? 'SAVING' : 'SAVE CHANGES'),
            style: ElevatedButton.styleFrom(
              backgroundColor: heroGreen,
              foregroundColor: Colors.white,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.zero,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
