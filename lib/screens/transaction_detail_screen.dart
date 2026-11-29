import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/transaction_model.dart';
import '../providers/transaction_provider.dart';
import '../services/user_preferences_service.dart';
import '../utils/category_icons.dart';
import 'edit_transaction_screen.dart';

class TransactionDetailScreen extends StatelessWidget {
  final Transaction transaction;

  const TransactionDetailScreen({super.key, required this.transaction});

  Future<void> _confirmDelete(BuildContext context) async {
    final amount = transaction.amount.toStringAsFixed(
      transaction.amount == transaction.amount.truncateToDouble() ? 0 : 2,
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: const RoundedRectangleBorder(),
        title: const Text('Delete this transaction?'),
        content: Text('${transaction.merchantName} · ₹$amount\n\nIt is removed from totals, budgets and reports.'),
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
    final ok = await context.read<TransactionProvider>().deleteTransaction(transaction.id!);
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (ok) {
      Navigator.of(context).pop();
      messenger.showSnackBar(const SnackBar(content: Text('Transaction deleted')));
    } else {
      messenger.showSnackBar(const SnackBar(content: Text('Could not delete. Please try again.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    const canvasBg = Color(0xFFF5F2EB);
    const cardBg = Color(0xFFFBFAF6);
    const textDark = Color(0xFF1C1917);
    const textMuted = Color(0xFF66605B);
    const heroGreen = Color(0xFF14532D);
    const borderColor = Color(0xFFD9D3C5);
    const sageTint = Color(0xFFDEE7DF);

    final isIncome =
        transaction.type == TransactionType.income ||
        transaction.type == TransactionType.credit;
    final catIcon = CategoryIcons.getIcon(transaction.category);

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
                  builder: (_) => EditTransactionScreen(
                    transaction: transaction,
                  ),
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
                    '${isIncome ? '+' : '-'} ${CurrencyHelper.symbol}${NumberFormat('#,##,###.##').format(transaction.amount)}',
                    style: TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      color: isIncome ? heroGreen : textDark,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: canvasBg,
                      border: Border.all(color: borderColor, width: 1.0),
                    ),
                    child: Text(
                      DateFormat('EEEE, MMMM d, yyyy · h:mm a').format(transaction.date),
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
            if (transaction.smsBody != null && transaction.smsBody!.isNotEmpty) ...[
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
                    icon: const Icon(Icons.copy_rounded, size: 18, color: textDark),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: transaction.smsBody!));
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
