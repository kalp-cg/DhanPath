import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/transaction_model.dart';

class TransactionCard extends StatelessWidget {
  final Transaction transaction;
  final VoidCallback? onTap;

  const TransactionCard({super.key, required this.transaction, this.onTap});

  Color _getBankColor() {
    switch (transaction.bankName?.toLowerCase()) {
      case 'hdfc bank':
        return const Color(0xFF004B8D);
      case 'icici bank':
        return const Color(0xFFFF6B35);
      case 'axis bank':
        return const Color(0xFF8B1538);
      case 'state bank of india':
        return const Color(0xFF00695C);
      case 'kotak bank':
        return const Color(0xFF00739D);
      default:
        return const Color(0xFF1976D2);
    }
  }

  String _getTransactionTypeIcon() {
    switch (transaction.type) {
      case TransactionType.income:
        return '↓';
      case TransactionType.expense:
        return '↑';
      case TransactionType.credit:
        return '↔';
      case TransactionType.transfer:
        return '⇄';
      case TransactionType.investment:
        return '📈';
      case TransactionType.balance_update:
        return '⚖';
      default:
        return '●';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Only income type should show as positive (green with +)
    // Credit, expense, and other types are outflows (red with -)
    final isIncome = transaction.type == TransactionType.income;
    final amountColor = isIncome
        ? const Color(0xFF4CAF50)
        : const Color(0xFFF44336);
    final amountPrefix = isIncome ? '+' : '-';

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      elevation: isDark ? 0 : 1,
      color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: isDark
            ? BorderSide(color: Colors.white.withOpacity(0.05))
            : BorderSide.none,
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              // Bank Icon with type indicator
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: _getBankColor().withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _getBankColor().withOpacity(0.3),
                    width: 1,
                  ),
                ),
                child: transaction.isFromCard
                    ? Icon(Icons.credit_card, color: _getBankColor(), size: 24)
                    : Icon(
                        Icons.account_balance_wallet_outlined,
                        color: _getBankColor(),
                        size: 24,
                      ),
              ),
              const SizedBox(width: 12),

              // Transaction Details
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      transaction.merchantName.isNotEmpty
                          ? transaction.merchantName
                          : (transaction.bankName ?? 'Unknown Merchant'),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: theme.textTheme.bodyLarge?.color,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: _getBankColor().withOpacity(0.1),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            transaction.category,
                            style: TextStyle(
                              fontSize: 10,
                              color: _getBankColor(),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (transaction.bankName != null) ...[
                          const SizedBox(width: 6),
                          Text(
                            '• ${transaction.bankName!}',
                            style: TextStyle(
                              fontSize: 10,
                              color: theme.textTheme.bodySmall?.color,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      DateFormat('MMM d, h:mm a').format(transaction.date),
                      style: TextStyle(
                        fontSize: 10,
                        color: theme.textTheme.bodySmall?.color?.withOpacity(
                          0.7,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Amount
              Text(
                '$amountPrefix₹${transaction.amount.toStringAsFixed(2)}',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: amountColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
