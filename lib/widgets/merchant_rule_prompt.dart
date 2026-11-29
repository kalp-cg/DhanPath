import 'package:flutter/material.dart';

import '../models/transaction_model.dart';
import '../providers/transaction_provider.dart';
import '../services/rule_service.dart';

/// Placeholder merchants produced by the parsers when no real payee is known.
/// Learning a rule for these would recategorise unrelated payments.
const _genericMerchants = {
  'upi payment',
  'upi credit',
  'unknown upi',
  'unknown',
  'sbi transfer',
  'cash',
  'bank transfer',
};

bool canLearnMerchant(String merchant, String category) {
  final m = merchant.trim().toLowerCase();
  final c = category.trim().toLowerCase();
  if (m.isEmpty || c.isEmpty) return false;
  if (_genericMerchants.contains(m)) return false;
  return !(c.contains('uncategorized') || c.contains('unknown'));
}

/// After the user recategorises one transaction, offer to apply the category
/// to the merchant's other transactions and to future ones.
Future<void> offerMerchantRule({
  required ScaffoldMessengerState messenger,
  required TransactionProvider provider,
  required String merchant,
  required String category,
}) async {
  if (!canLearnMerchant(merchant, category)) return;
  final name = merchant.trim();
  final service = RuleService();

  final others = await service.countRecategorisable(name, category);
  if (others == 0) {
    // Already covered for the future? Then there is nothing to offer.
    final probe = Transaction(
      amount: 0,
      merchantName: name,
      category: '',
      type: TransactionType.expense,
      date: DateTime.now(),
    );
    final rules = await service.getRules();
    if (RuleService.applyRulesTo(rules, probe).category == category) return;
  }

  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      duration: const Duration(seconds: 6),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      content: Text(
        others > 0
            ? 'Set $others other $name ${others == 1 ? 'transaction' : 'transactions'} and future ones to $category?'
            : 'Always categorise $name as $category?',
      ),
      action: SnackBarAction(
        label: 'APPLY',
        onPressed: () async {
          final changed = await service.learnMerchantCategory(name, category);
          await provider.loadTransactions();
          messenger.showSnackBar(
            SnackBar(
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.zero,
              ),
              content: Text(
                changed > 0
                    ? 'Updated $changed. Future $name transactions will be $category.'
                    : 'Future $name transactions will be $category.',
              ),
            ),
          );
        },
      ),
    ),
  );
}
