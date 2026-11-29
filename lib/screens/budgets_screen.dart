import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../providers/transaction_provider.dart';
import '../services/budget_service.dart';
import 'monthly_budget_screen.dart';

class BudgetsScreen extends StatefulWidget {
  const BudgetsScreen({super.key});

  @override
  State<BudgetsScreen> createState() => _BudgetsScreenState();
}

class _BudgetsScreenState extends State<BudgetsScreen> {
  final BudgetService _budgetService = BudgetService();
  final String _month = DateFormat('yyyy-MM').format(DateTime.now());
  List<Map<String, dynamic>> _budgets = [];
  double _totalBudget = 0;
  double _totalSpent = 0;
  bool _isLoading = true;

  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const saffronOrange = Color(0xFFD97706);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);

  @override
  void initState() {
    super.initState();
    _loadBudgets();
  }

  Future<void> _loadBudgets() async {
    final budgets = await _budgetService.getBudgetsForMonth(_month);
    final summary = await _budgetService.getTotalBudgetVsSpending(_month);
    if (!mounted) return;

    setState(() {
      _budgets = budgets;
      _totalBudget = summary['budget'] ?? 0;
      _totalSpent = summary['spent'] ?? 0;
      _isLoading = false;
    });
    context.read<TransactionProvider>().setMonthlyBudget(_totalBudget);
  }

  Future<void> _manageLimits() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const MonthlyBudgetScreen()),
    );
    if (mounted) {
      setState(() => _isLoading = true);
      await _loadBudgets();
    }
  }

  String _formatAmount(double amount) =>
      NumberFormat('#,##,###').format(amount.round());

  @override
  Widget build(BuildContext context) {
    final monthLabel = DateFormat('MMMM yyyy').format(DateTime.now());
    final ratio = _totalBudget > 0
        ? (_totalSpent / _totalBudget).clamp(0.0, 1.0)
        : 0.0;

    return Scaffold(
      backgroundColor: canvasBg,
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator(color: heroGreen))
            : RefreshIndicator(
                color: heroGreen,
                onRefresh: _loadBudgets,
                child: ListView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 16,
                  ),
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Budgets',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: textDark,
                          ),
                        ),
                        TextButton(
                          onPressed: _manageLimits,
                          child: const Text(
                            'EDIT LIMITS',
                            style: TextStyle(
                              color: heroGreen,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    if (_totalBudget > 0) ...[
                      Container(
                        padding: const EdgeInsets.all(22),
                        color: heroGreen,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              monthLabel.toUpperCase(),
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.8,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              '₹${_formatAmount(_totalSpent)} / ₹${_formatAmount(_totalBudget)}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 16),
                            LinearProgressIndicator(
                              value: ratio,
                              minHeight: 8,
                              backgroundColor: Colors.white24,
                              color: _totalSpent > _totalBudget
                                  ? saffronOrange
                                  : Colors.white,
                              borderRadius: BorderRadius.zero,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '₹${_formatAmount((_totalBudget - _totalSpent).clamp(0, double.infinity).toDouble())} remaining',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'CATEGORY LIMITS',
                        style: TextStyle(
                          color: textMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ..._budgets.map(_buildCategoryCard),
                    ] else
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: cardBg,
                          border: Border.all(color: borderColor),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'No monthly limits yet',
                              style: TextStyle(
                                color: textDark,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Add category limits to see real spending progress and your daily amount.',
                              style: TextStyle(color: textMuted, height: 1.4),
                            ),
                            const SizedBox(height: 14),
                            ElevatedButton(
                              onPressed: _manageLimits,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: heroGreen,
                                foregroundColor: Colors.white,
                                shape: const RoundedRectangleBorder(
                                  borderRadius: BorderRadius.zero,
                                ),
                              ),
                              child: const Text('SET CATEGORY LIMITS'),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildCategoryCard(Map<String, dynamic> budget) {
    final category = budget['category'] as String;
    final limit = (budget['effective_amount'] as num).toDouble();
    final spent = (budget['spent'] as num).toDouble();
    final ratio = limit > 0 ? (spent / limit).clamp(0.0, 1.0) : 0.0;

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
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  category,
                  style: const TextStyle(
                    color: textDark,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ),
              Text(
                '₹${_formatAmount(spent)} / ₹${_formatAmount(limit)}',
                style: const TextStyle(
                  color: textDark,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: ratio,
            minHeight: 6,
            backgroundColor: const Color(0xFFDEE7DF),
            color: spent > limit ? saffronOrange : heroGreen,
            borderRadius: BorderRadius.zero,
          ),
        ],
      ),
    );
  }
}
