import 'package:flutter/material.dart';
import '../models/credit_card_model.dart';
import '../repositories/credit_card_repository.dart';
import 'add_credit_card_screen.dart';

class CreditCardDetailsScreen extends StatefulWidget {
  final CreditCard card;

  const CreditCardDetailsScreen({super.key, required this.card});

  @override
  State<CreditCardDetailsScreen> createState() =>
      _CreditCardDetailsScreenState();
}

class _CreditCardDetailsScreenState extends State<CreditCardDetailsScreen> {
  final CreditCardRepository _repository = CreditCardRepository();
  late CreditCard _card;

  @override
  void initState() {
    super.initState();
    _card = widget.card;
  }

  @override
  Widget build(BuildContext context) {
    final cardColor = _getCardColor(_card.cardType);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Card Details'),
        backgroundColor: cardColor,
        actions: [
          IconButton(
            icon: const Icon(Icons.edit),
            onPressed: () async {
              final result = await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => AddCreditCardScreen(card: _card),
                ),
              );
              if (result == true) {
                Navigator.pop(context, true);
              }
            },
          ),
          PopupMenuButton<String>(
            onSelected: (value) async {
              if (value == 'delete') {
                _showDeleteConfirmation();
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'delete',
                child: Row(
                  children: [
                    Icon(Icons.delete, color: Colors.red),
                    SizedBox(width: 8),
                    Text('Delete Card', style: TextStyle(color: Colors.red)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            _buildCardDisplay(cardColor),
            _buildInfoSection(),
            _buildActionsSection(),
          ],
        ),
      ),
    );
  }

  Widget _buildCardDisplay(Color cardColor) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          colors: [cardColor, cardColor.withOpacity(0.7)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: cardColor.withOpacity(0.3),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _card.cardName,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _card.cardType,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _card.bankName,
            style: const TextStyle(color: Colors.white70, fontSize: 16),
          ),
          const SizedBox(height: 32),
          Text(
            '**** **** **** ${_card.last4Digits}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.w500,
              letterSpacing: 3,
            ),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: _buildCardInfo(
                  'Balance',
                  '₹${_card.currentBalance.toStringAsFixed(0)}',
                ),
              ),
              Expanded(
                child: _buildCardInfo(
                  'Available',
                  '₹${_card.availableCredit.toStringAsFixed(0)}',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCardInfo(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 12),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _buildInfoSection() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Card Information',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          _buildInfoRow(
            'Credit Limit',
            '₹${_card.creditLimit.toStringAsFixed(0)}',
          ),
          _buildInfoRow(
            'Current Balance',
            '₹${_card.currentBalance.toStringAsFixed(0)}',
          ),
          _buildInfoRow(
            'Credit Utilization',
            '${_card.creditUtilization.toStringAsFixed(1)}%',
            valueColor: _card.creditUtilization > 80
                ? Colors.red
                : _card.creditUtilization > 50
                ? Colors.orange
                : Colors.green,
          ),
          if (_card.statementDate != null)
            _buildInfoRow(
              'Statement Date',
              '${_card.statementDate!.day}/${_card.statementDate!.month}/${_card.statementDate!.year}',
            ),
          if (_card.dueDate != null)
            _buildInfoRow(
              'Payment Due Date',
              '${_card.dueDate!.day}/${_card.dueDate!.month}/${_card.dueDate!.year}',
              valueColor: _card.isDueSoon || _card.isOverdue
                  ? Colors.red
                  : null,
            ),
          if (_card.daysUntilDue != null)
            _buildInfoRow(
              'Days Until Due',
              '${_card.daysUntilDue} days',
              valueColor: _card.isDueSoon || _card.isOverdue
                  ? Colors.red
                  : Colors.green,
            ),
          if (_card.rewardPoints != null && _card.rewardPoints! > 0)
            _buildInfoRow(
              'Reward Points',
              _card.rewardPoints!.toStringAsFixed(0),
              icon: Icons.stars,
            ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(
    String label,
    String value, {
    Color? valueColor,
    IconData? icon,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: Colors.grey[600]),
                const SizedBox(width: 8),
              ],
              Text(
                label,
                style: TextStyle(color: Colors.grey[600], fontSize: 14),
              ),
            ],
          ),
          Text(
            value,
            style: TextStyle(
              color: valueColor ?? Colors.black87,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionsSection() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          if (_card.dueDate != null)
            ElevatedButton.icon(
              onPressed: () {
                // TODO: Implement payment tracking
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Payment tracking coming soon!'),
                  ),
                );
              },
              icon: const Icon(Icons.payment),
              label: const Text('Record Payment'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                minimumSize: const Size(double.infinity, 50),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _showDeleteConfirmation() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Card'),
        content: Text('Are you sure you want to delete ${_card.cardName}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              final result = await _repository.deleteCreditCard(_card.id!);
              result.fold(
                (failure) {
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text(failure.message)));
                },
                (_) {
                  Navigator.pop(context, true);
                },
              );
            },
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  Color _getCardColor(String cardType) {
    switch (cardType.toLowerCase()) {
      case 'visa':
        return const Color(0xFF1A1F71);
      case 'mastercard':
        return const Color(0xFFEB001B);
      case 'amex':
        return const Color(0xFF006FCF);
      case 'rupay':
        return const Color(0xFF097939);
      default:
        return const Color(0xFF2196F3);
    }
  }
}
