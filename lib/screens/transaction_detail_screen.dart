import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/transaction_model.dart';
import '../providers/transaction_provider.dart';
import '../services/database_helper.dart';
import '../services/receipt_service.dart';
import '../services/smart_ledger_service.dart';
import '../services/split_bill_service.dart';
import '../services/user_preferences_service.dart';
import '../utils/category_icons.dart';
import '../widgets/split_expense_sheet.dart';
import 'edit_transaction_screen.dart';
import 'split_bills_screen.dart';

class TransactionDetailScreen extends StatefulWidget {
  final Transaction transaction;

  const TransactionDetailScreen({super.key, required this.transaction});

  @override
  State<TransactionDetailScreen> createState() =>
      _TransactionDetailScreenState();
}

class _TransactionDetailScreenState extends State<TransactionDetailScreen> {
  SplitBillRecord? _split;
  bool _loadingSplit = false;
  List<Map<String, dynamic>> _attachedTags = [];
  late Transaction _transaction;
  final _ledger = SmartLedgerService();
  List<TransactionGroup> _groups = [];

  @override
  void initState() {
    super.initState();
    _transaction = widget.transaction;
    _loadSplit();
    _loadTags();
    _loadGroups();
  }

  Future<void> _loadGroups() async {
    try {
      final groups = await _ledger.getTransactionGroups();
      if (mounted) setState(() => _groups = groups);
    } catch (_) {}
  }

  Future<void> _persistLedgerUpdate(Transaction updated) async {
    if (updated.id == null) return;
    TransactionProvider? txnProvider;
    try {
      txnProvider = context.read<TransactionProvider>();
    } catch (_) {}
    await DatabaseHelper.instance.update(updated);
    if (!mounted) return;
    setState(() => _transaction = updated);
    if (txnProvider != null) {
      await txnProvider.loadTransactions();
    }
  }

  Future<void> _loadTags() async {
    final txn = widget.transaction;
    if (txn.id == null) return;
    try {
      final tags = await DatabaseHelper.instance.getTransactionTags(txn.id!);
      if (mounted) {
        setState(() => _attachedTags = tags);
      }
    } catch (_) {}
  }

  Future<void> _openTagsSheet() async {
    final txnId = widget.transaction.id;
    if (txnId == null) return;
    final allTags = await DatabaseHelper.instance.getAllExpenseTags();
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFFFBFAF6),
      shape: const RoundedRectangleBorder(),
      builder: (ctx) => _TagsManagerSheet(
        transactionId: txnId,
        allTags: allTags,
        initialAttachedTags: _attachedTags,
        onTagsUpdated: _loadTags,
      ),
    );
  }

  Future<void> _loadSplit() async {
    final txn = widget.transaction;
    if (txn.id == null || txn.type != TransactionType.expense) return;
    setState(() => _loadingSplit = true);
    try {
      final record = await SplitBillService().getSplitForTransaction(txn.id!);
      if (mounted) {
        setState(() {
          _split = record;
          _loadingSplit = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingSplit = false);
    }
  }

  Future<void> _openSplitSheet() async {
    final saved = await SplitExpenseSheet.show(
      context,
      transaction: widget.transaction,
      existingSplit: _split,
    );
    if (saved == true) {
      await _loadSplit();
    }
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final transaction = widget.transaction;
    final amount = transaction.amount.toStringAsFixed(
      transaction.amount == transaction.amount.truncateToDouble() ? 0 : 2,
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: const RoundedRectangleBorder(),
        title: const Text('Delete this transaction?'),
        content: Text(
          '${transaction.merchantName} · ₹$amount\n\nIt is removed from totals, budgets and reports.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('CANCEL'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('DELETE'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    HapticFeedback.mediumImpact();
    final ok = await context.read<TransactionProvider>().deleteTransaction(
      transaction.id!,
    );
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (ok) {
      Navigator.of(context).pop();
      messenger.showSnackBar(
        const SnackBar(content: Text('Transaction deleted')),
      );
    } else {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not delete. Please try again.')),
      );
    }
  }

  String _fmt(double value) => value == value.truncateToDouble()
      ? value.toInt().toString()
      : value.toStringAsFixed(2);

  @override
  Widget build(BuildContext context) {
    const canvasBg = Color(0xFFF5F2EB);
    const cardBg = Color(0xFFFBFAF6);
    const textDark = Color(0xFF1C1917);
    const textMuted = Color(0xFF66605B);
    const heroGreen = Color(0xFF14532D);
    const borderColor = Color(0xFFD9D3C5);
    const sageTint = Color(0xFFDEE7DF);

    final transaction = _transaction;
    final isIncome =
        transaction.type == TransactionType.income ||
        transaction.type == TransactionType.credit;
    final catIcon = CategoryIcons.getIcon(transaction.category);
    final symbol = CurrencyHelper.symbol;

    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        title: const Text(
          'Transaction',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: textDark,
          ),
        ),
        backgroundColor: canvasBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: textDark),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          IconButton(
            tooltip: 'Edit transaction',
            icon: const Icon(Icons.edit_outlined, color: heroGreen),
            onPressed: () async {
              final updated = await Navigator.of(context).push<Transaction>(
                MaterialPageRoute(
                  builder: (_) =>
                      EditTransactionScreen(transaction: transaction),
                ),
              );
              if (updated != null && context.mounted) {
                Navigator.of(context).pop(updated);
              }
            },
          ),
          // A wrong SMS parse, a duplicate or a mistaken voice entry must be
          // removable. Soft delete: excluded everywhere, kept in backups.
          if (transaction.id != null)
            IconButton(
              tooltip: 'Delete transaction',
              icon: const Icon(Icons.delete_outline, color: textDark),
              onPressed: () => _confirmDelete(context),
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Hero Amount Card ──
            Container(
              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
              decoration: BoxDecoration(
                color: cardBg,
                border: Border.all(color: borderColor, width: 1.0),
              ),
              child: Column(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    color: sageTint,
                    child: Icon(
                      isIncome ? Icons.arrow_downward_rounded : catIcon,
                      color: heroGreen,
                      size: 26,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    transaction.merchantName.isNotEmpty
                        ? transaction.merchantName
                        : transaction.category,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: textDark,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${isIncome ? '+' : '-'} $symbol${NumberFormat('#,##,###.##').format(transaction.amount)}',
                    style: TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      color: isIncome ? heroGreen : textDark,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: canvasBg,
                      border: Border.all(color: borderColor, width: 1.0),
                    ),
                    child: Text(
                      DateFormat(
                        'EEEE, MMMM d, yyyy · h:mm a',
                      ).format(transaction.date),
                      style: const TextStyle(
                        fontSize: 12,
                        color: textMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            if (transaction.id != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cardBg,
                  border: Border.all(color: borderColor, width: 1.0),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'TAGS',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: textMuted,
                          ),
                        ),
                        InkWell(
                          onTap: _openTagsSheet,
                          child: const Text(
                            '+ MANAGE',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: heroGreen,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (_attachedTags.isEmpty)
                      const Text(
                        'No tags attached yet.',
                        style: TextStyle(fontSize: 12, color: textMuted),
                      )
                    else
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: _attachedTags
                            .map(
                              (t) => Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: sageTint,
                                  border: Border.all(
                                    color: heroGreen.withValues(alpha: 0.3),
                                  ),
                                ),
                                child: Text(
                                  (t['name'] ?? '').toString(),
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: heroGreen,
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                      ),
                  ],
                ),
              ),
            ],

            if (transaction.type == TransactionType.expense &&
                transaction.id != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardBg,
                  border: Border.all(color: borderColor, width: 1.0),
                ),
                child: _loadingSplit
                    ? const Text(
                        'Checking split status...',
                        style: TextStyle(fontSize: 12, color: textMuted),
                      )
                    : _split != null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'SPLIT SUMMARY',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.8,
                                  color: heroGreen,
                                ),
                              ),
                              Text(
                                _split!.status.toUpperCase(),
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: textMuted,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Your share: $symbol${_fmt(_split!.myShare)} · Unpaid owed: $symbol${_fmt(_split!.unpaidTotal)}',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: textDark,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: _openSplitSheet,
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: textDark,
                                    side: const BorderSide(color: borderColor),
                                    shape: const RoundedRectangleBorder(
                                      borderRadius: BorderRadius.zero,
                                    ),
                                  ),
                                  child: const Text('EDIT SPLIT'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: ElevatedButton(
                                  onPressed: () async {
                                    await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            const SplitBillsScreen(),
                                      ),
                                    );
                                    await _loadSplit();
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: heroGreen,
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    shape: const RoundedRectangleBorder(
                                      borderRadius: BorderRadius.zero,
                                    ),
                                  ),
                                  child: const Text('VIEW SPLITS'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      )
                    : Row(
                        children: [
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Shared this expense?',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: textDark,
                                  ),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  'Split with friends to track who owes you',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          OutlinedButton(
                            onPressed: _openSplitSheet,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: heroGreen,
                              side: const BorderSide(color: heroGreen),
                              shape: const RoundedRectangleBorder(
                                borderRadius: BorderRadius.zero,
                              ),
                            ),
                            child: const Text(
                              'SPLIT',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
              ),
            ],

            if (transaction.id != null) ...[
              const SizedBox(height: 16),
              Material(
                color: cardBg,
                shape: const Border.fromBorderSide(
                  BorderSide(color: borderColor, width: 1.0),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'LEDGER & CONTROLS',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                          color: textMuted,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: transaction.excludedFromAnalytics,
                        activeThumbColor: heroGreen,
                        title: const Text(
                          'Exclude from reports & budgets',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: textDark,
                          ),
                        ),
                        onChanged: (val) => _persistLedgerUpdate(
                          transaction.copyWith(excludedFromAnalytics: val),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: borderColor),
                              shape: const RoundedRectangleBorder(
                                borderRadius: BorderRadius.zero,
                              ),
                            ),
                            onPressed: () {
                              final next =
                                  switch (transaction.reimbursementStatus) {
                                    null => 'pending',
                                    'pending' => 'submitted',
                                    'submitted' => 'reimbursed',
                                    _ => null,
                                  };
                              _persistLedgerUpdate(
                                transaction.copyWith(
                                  reimbursementStatus: next,
                                  clearReimbursementStatus: next == null,
                                ),
                              );
                            },
                            child: Text(
                              transaction.reimbursementStatus == null
                                  ? 'MARK REIMBURSABLE'
                                  : 'CLAIM: ${transaction.reimbursementStatus!.toUpperCase()}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: heroGreen,
                              ),
                            ),
                          ),
                          if (SmartLedgerService.isAtmWithdrawalCandidate(
                            transaction,
                          ))
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(
                                  color: Color(0xFFD97706),
                                ),
                                shape: const RoundedRectangleBorder(
                                  borderRadius: BorderRadius.zero,
                                ),
                              ),
                              onPressed: () async {
                                TransactionProvider? txnProvider;
                                try {
                                  txnProvider = context
                                      .read<TransactionProvider>();
                                } catch (_) {}
                                final pairId = await _ledger
                                    .routeAtmWithdrawalToCash(transaction.id!);
                                if (!mounted) return;
                                if (pairId != null) {
                                  final fresh = await DatabaseHelper.instance
                                      .readAllTransactions();
                                  final updated = fresh
                                      .where((t) => t.id == transaction.id)
                                      .firstOrNull;
                                  if (!mounted) return;
                                  if (updated != null) {
                                    setState(() => _transaction = updated);
                                  }
                                  if (txnProvider != null) {
                                    await txnProvider.loadTransactions();
                                  }
                                }
                              },
                              child: const Text(
                                'ROUTE ATM → CASH WALLET',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFFD97706),
                                ),
                              ),
                            ),
                          if (transaction.transferPairId != null)
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(
                                  color: Color(0xFFDC2626),
                                ),
                                shape: const RoundedRectangleBorder(
                                  borderRadius: BorderRadius.zero,
                                ),
                              ),
                              onPressed: () async {
                                TransactionProvider? txnProvider;
                                try {
                                  txnProvider = context
                                      .read<TransactionProvider>();
                                } catch (_) {}
                                await _ledger.unlinkTransferPair(
                                  transaction.transferPairId!,
                                );
                                final fresh = await DatabaseHelper.instance
                                    .readAllTransactions();
                                final updated = fresh
                                    .where((t) => t.id == transaction.id)
                                    .firstOrNull;
                                if (!mounted) return;
                                if (updated != null) {
                                  setState(() => _transaction = updated);
                                }
                                if (txnProvider != null) {
                                  await txnProvider.loadTransactions();
                                }
                              },
                              child: Text(
                                'UNLINK TRANSFER #${transaction.transferPairId}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFFDC2626),
                                ),
                              ),
                            ),
                          if (_groups.isNotEmpty)
                            DropdownButton<int?>(
                              value:
                                  _groups.any(
                                    (g) => g.id == transaction.groupId,
                                  )
                                  ? transaction.groupId
                                  : null,
                              hint: const Text(
                                'ASSIGN TRIP',
                                style: TextStyle(fontSize: 11),
                              ),
                              underline: const SizedBox.shrink(),
                              items: [
                                const DropdownMenuItem<int?>(
                                  value: null,
                                  child: Text('No Trip'),
                                ),
                                ..._groups.map(
                                  (g) => DropdownMenuItem<int?>(
                                    value: g.id,
                                    child: Text(g.name),
                                  ),
                                ),
                              ],
                              onChanged: (gid) => _persistLedgerUpdate(
                                transaction.copyWith(
                                  groupId: gid,
                                  clearGroupId: gid == null,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],

            const SizedBox(height: 20),

            // ── Details Section ──
            const Text(
              'DETAILS',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
                color: textMuted,
              ),
            ),
            const SizedBox(height: 8),

            Container(
              decoration: BoxDecoration(
                color: cardBg,
                border: Border.all(color: borderColor, width: 1.0),
              ),
              child: Column(
                children: [
                  _buildDetailRow(
                    label: 'Category',
                    value: transaction.category,
                    icon: Icons.category_rounded,
                  ),
                  const Divider(height: 1, color: borderColor),
                  _buildDetailRow(
                    label: 'Type',
                    value: _getTypeLabel(transaction.type),
                    icon: Icons.swap_vert_rounded,
                    isType: true,
                    isIncome: isIncome,
                  ),
                  if (transaction.bankName != null) ...[
                    const Divider(height: 1, color: borderColor),
                    _buildDetailRow(
                      label: 'Account / Bank',
                      value: transaction.bankName!,
                      icon: Icons.account_balance_rounded,
                    ),
                  ],
                  if (transaction.accountNumber != null) ...[
                    const Divider(height: 1, color: borderColor),
                    _buildDetailRow(
                      label: 'Account No.',
                      value: transaction.accountNumber!,
                      icon: Icons.credit_card_rounded,
                    ),
                  ],
                  if (transaction.description != null &&
                      transaction.description!.isNotEmpty) ...[
                    const Divider(height: 1, color: borderColor),
                    _buildDetailRow(
                      label: 'Note',
                      value: transaction.description!,
                      icon: Icons.notes_rounded,
                    ),
                  ],
                ],
              ),
            ),

            // ── Original SMS Section ──
            if (transaction.smsBody != null &&
                transaction.smsBody!.isNotEmpty) ...[
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'ORIGINAL SMS',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: textMuted,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.copy_rounded,
                      size: 18,
                      color: textDark,
                    ),
                    onPressed: () {
                      Clipboard.setData(
                        ClipboardData(text: transaction.smsBody!),
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('SMS copied to clipboard'),
                          duration: Duration(seconds: 1),
                        ),
                      );
                    },
                    tooltip: 'Copy SMS',
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardBg,
                  border: Border.all(color: borderColor, width: 1.0),
                ),
                child: SelectableText(
                  transaction.smsBody!,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12.5,
                    height: 1.5,
                    color: textDark,
                  ),
                ),
              ),
            ],

            if (transaction.id != null) ...[
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cardBg,
                  border: Border.all(color: borderColor, width: 1.0),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'RECEIPT PHOTO',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: textMuted,
                          ),
                        ),
                        if (transaction.receiptPath != null &&
                            transaction.receiptPath!.isNotEmpty)
                          InkWell(
                            onTap: () async {
                              await ReceiptService().removeReceipt(
                                transaction.id!,
                              );
                              await _persistLedgerUpdate(
                                transaction.copyWith(clearReceiptPath: true),
                              );
                            },
                            child: const Text(
                              'REMOVE',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFFDC2626),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (transaction.receiptPath != null &&
                        transaction.receiptPath!.isNotEmpty &&
                        File(transaction.receiptPath!).existsSync()) ...[
                      GestureDetector(
                        onTap: () {
                          showDialog<void>(
                            context: context,
                            builder: (ctx) => Dialog(
                              backgroundColor: Colors.black,
                              insetPadding: const EdgeInsets.all(12),
                              child: Stack(
                                children: [
                                  InteractiveViewer(
                                    child: Image.file(
                                      File(transaction.receiptPath!),
                                    ),
                                  ),
                                  Positioned(
                                    top: 8,
                                    right: 8,
                                    child: IconButton(
                                      icon: const Icon(
                                        Icons.close,
                                        color: Colors.white,
                                      ),
                                      onPressed: () => Navigator.pop(ctx),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                        child: Image.file(
                          File(transaction.receiptPath!),
                          height: 160,
                          width: double.infinity,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: heroGreen),
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.zero,
                        ),
                      ),
                      icon: const Icon(
                        Icons.add_a_photo_outlined,
                        size: 16,
                        color: heroGreen,
                      ),
                      label: Text(
                        transaction.receiptPath != null &&
                                transaction.receiptPath!.isNotEmpty
                            ? 'REPLACE RECEIPT'
                            : 'ATTACH RECEIPT PHOTO',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: heroGreen,
                        ),
                      ),
                      onPressed: () async {
                        final res = await FilePicker.platform.pickFiles(
                          type: FileType.image,
                        );
                        final src = res?.files.single.path;
                        if (src == null) return;
                        final savedPath = await ReceiptService().attachReceipt(
                          transactionId: transaction.id!,
                          sourcePath: src,
                        );
                        await _persistLedgerUpdate(
                          transaction.copyWith(receiptPath: savedPath),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow({
    required String label,
    required String value,
    required IconData icon,
    bool isType = false,
    bool isIncome = false,
  }) {
    const textDark = Color(0xFF1C1917);
    const textMuted = Color(0xFF66605B);
    const heroGreen = Color(0xFF14532D);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Icon(icon, size: 18, color: heroGreen),
          const SizedBox(width: 12),
          Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              color: textMuted,
              fontWeight: FontWeight.w500,
            ),
          ),
          const Spacer(),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: isType ? (isIncome ? heroGreen : textDark) : textDark,
            ),
          ),
        ],
      ),
    );
  }

  String _getTypeLabel(TransactionType type) {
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
      default:
        return 'Unknown';
    }
  }
}

class _TagsManagerSheet extends StatefulWidget {
  final int transactionId;
  final List<Map<String, dynamic>> allTags;
  final List<Map<String, dynamic>> initialAttachedTags;
  final Future<void> Function() onTagsUpdated;

  const _TagsManagerSheet({
    required this.transactionId,
    required this.allTags,
    required this.initialAttachedTags,
    required this.onTagsUpdated,
  });

  @override
  State<_TagsManagerSheet> createState() => _TagsManagerSheetState();
}

class _TagsManagerSheetState extends State<_TagsManagerSheet> {
  final _newTagController = TextEditingController();
  late List<Map<String, dynamic>> _attachedTags;

  @override
  void initState() {
    super.initState();
    _attachedTags = List<Map<String, dynamic>>.from(widget.initialAttachedTags);
  }

  @override
  void dispose() {
    _newTagController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeNames = _attachedTags
        .map((t) => (t['name'] ?? '').toString().toLowerCase())
        .toSet();
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          20 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'MANAGE TAGS',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                color: Color(0xFF14532D),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: widget.allTags.map((tag) {
                final name = (tag['name'] ?? '').toString();
                final isOn = activeNames.contains(name.toLowerCase());
                return InkWell(
                  onTap: () async {
                    await DatabaseHelper.instance.ensureAndApplyTagChanges(
                      widget.transactionId,
                      add: isOn ? const [] : [name],
                      remove: isOn ? [name] : const [],
                    );
                    final fresh = await DatabaseHelper.instance
                        .getTransactionTags(widget.transactionId);
                    await widget.onTagsUpdated();
                    if (mounted) {
                      setState(() => _attachedTags = fresh);
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: isOn
                          ? const Color(0xFF14532D)
                          : const Color(0xFFF5F2EB),
                      border: Border.all(
                        color: isOn
                            ? const Color(0xFF14532D)
                            : const Color(0xFFD9D3C5),
                      ),
                    ),
                    child: Text(
                      name,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: isOn ? Colors.white : const Color(0xFF1C1917),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _newTagController,
                    decoration: const InputDecoration(
                      hintText: 'Add new tag...',
                      filled: true,
                      fillColor: Color(0xFFF5F2EB),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.zero,
                        borderSide: BorderSide(color: Color(0xFFD9D3C5)),
                      ),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () async {
                    final name = _newTagController.text.trim();
                    if (name.isEmpty) return;
                    final navigator = Navigator.of(context);
                    await DatabaseHelper.instance.ensureAndApplyTagChanges(
                      widget.transactionId,
                      add: [name],
                    );
                    await widget.onTagsUpdated();
                    if (mounted) navigator.pop();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF14532D),
                    foregroundColor: Colors.white,
                    shape: const RoundedRectangleBorder(),
                  ),
                  child: const Text('ADD'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
