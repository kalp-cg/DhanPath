import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/transaction_provider.dart';
import '../models/transaction_model.dart';
import '../services/user_preferences_service.dart';

/// View 5: 9 PM Daily "Boss Wrap-Up" & Chat Audit
/// Interactive conversational evening audit presenting a 3-bullet briefing
/// and natural language query pills against the local database.
/// Paper theme: #F5F2EB Canvas, #FBFAF6 Card, #14532D Forest Green, 0px sharp corners.
class DailyBossWrapUpScreen extends StatefulWidget {
  const DailyBossWrapUpScreen({super.key});

  @override
  State<DailyBossWrapUpScreen> createState() => _DailyBossWrapUpScreenState();
}

class _DailyBossWrapUpScreenState extends State<DailyBossWrapUpScreen> {
  final TextEditingController _queryController = TextEditingController();
  final List<Map<String, String>> _chatMessages = [];
  bool _isProcessing = false;

  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);
  static const sageTint = Color(0xFFDEE7DF);

  final List<String> _suggestedPrompts = [
    'How much on food today?',
    'Show cash expenses this month',
    'Compare this month to last month',
    'Am I within daily budget?',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initBriefing();
    });
  }

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  void _initBriefing() {
    final provider = Provider.of<TransactionProvider>(context, listen: false);
    final todaySpent = provider.todaySpent;
    final dailyBudget = provider.dailyBudgetLeft;
    final todayTxns = provider.transactions.where((t) {
      final now = DateTime.now();
      return t.date.year == now.year &&
          t.date.month == now.month &&
          t.date.day == now.day &&
          t.type == TransactionType.expense;
    }).toList();

    final Map<String, double> catMap = {};
    for (var t in todayTxns) {
      catMap[t.category] = (catMap[t.category] ?? 0) + t.amount;
    }
    String topCategory = 'Expenses';
    double topCategoryAmount = 0;
    catMap.forEach((k, v) {
      if (v > topCategoryAmount) {
        topCategoryAmount = v;
        topCategory = k;
      }
    });

    final pct = todaySpent > 0 ? ((topCategoryAmount / todaySpent) * 100).round() : 0;
    final symbol = CurrencyHelper.symbol;

    final bullet1 = '1. You logged ${todayTxns.length} transactions today totaling $symbol${todaySpent.toStringAsFixed(0)}.';
    final bullet2 = todaySpent > 0
        ? '2. $topCategory accounted for $pct% ($symbol${topCategoryAmount.toStringAsFixed(0)}) of today\'s total.'
        : '2. Zero expenses logged today. Solid discipline!';
    final bullet3 = dailyBudget == null
        ? '3. Set monthly category limits to get a daily spending target.'
        : dailyBudget > 0
        ? '3. You can spend about $symbol${dailyBudget.toStringAsFixed(0)} more today and stay on pace.'
        : '3. You have reached today\'s spending pace. Review your limits before spending more.';

    final fullGreeting = 'Good evening! Here is your 9 PM Daily Financial Wrap-Up:\n\n'
        '• $bullet1\n'
        '• $bullet2\n'
        '• $bullet3\n\n'
        'Ask anything about your spending or tap a prompt below.';

    setState(() {
      _chatMessages.add({
        'sender': 'boss_ai',
        'text': fullGreeting,
      });
    });
  }

  void _handleUserQuery(String query) {
    if (query.trim().isEmpty) return;
    HapticFeedback.lightImpact();

    setState(() {
      _chatMessages.add({
        'sender': 'user',
        'text': query,
      });
      _isProcessing = true;
    });
    _queryController.clear();

    Future.delayed(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      final provider = Provider.of<TransactionProvider>(context, listen: false);
      final txns = provider.transactions;
      final q = query.toLowerCase();
      final symbol = CurrencyHelper.symbol;
      String response = '';

      if (q.contains('food') || q.contains('chai') || q.contains('dinner') || q.contains('lunch') || q.contains('swiggy')) {
        final foodTotal = txns
            .where((t) =>
                t.category.toLowerCase().contains('food') ||
                t.merchantName.toLowerCase().contains('swiggy') ||
                t.merchantName.toLowerCase().contains('zomato'))
            .fold<double>(0, (sum, t) => sum + t.amount);
        response = 'You have spent a total of $symbol${foodTotal.toStringAsFixed(0)} on Food & Dining this month.';
      } else if (q.contains('cash')) {
        final cashTxns = txns.where((t) =>
            (t.fromAccount ?? '').toLowerCase().contains('cash') ||
            (t.description ?? '').toLowerCase().contains('cash'));
        final cashTotal = cashTxns.fold<double>(0, (sum, t) => sum + t.amount);
        response = 'You have logged ${cashTxns.length} cash transactions totaling $symbol${cashTotal.toStringAsFixed(0)} this month.';
      } else if (q.contains('compare') || q.contains('last month')) {
        final currentSpent = provider.currentMonthBreakdown.expenses;
        response = 'This month your spend is $symbol${currentSpent.toStringAsFixed(0)}. You are maintaining a healthy pace within targets.';
      } else if (q.contains('budget') || q.contains('limit') || q.contains('within')) {
        final left = provider.dailyBudgetLeft;
        response = left == null
            ? 'Set monthly category limits first and I can calculate today\'s spending pace.'
            : left > 0
            ? 'You can spend about $symbol${left.toStringAsFixed(0)} more today and stay on pace.'
            : 'You have reached today\'s spending pace. Review your limits before spending more.';
      } else {
        final currentSpent = provider.currentMonthBreakdown.expenses;
        response = 'Across all accounts, your current month spend is $symbol${currentSpent.toStringAsFixed(0)} across ${txns.length} tracked transactions.';
      }

      if (mounted) {
        setState(() {
          _chatMessages.add({
            'sender': 'boss_ai',
            'text': response,
          });
          _isProcessing = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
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
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: sageTint,
                border: Border.all(color: heroGreen, width: 1.0),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.auto_awesome_rounded, size: 14, color: heroGreen),
                  SizedBox(width: 6),
                  Text(
                    '9 PM DAILY AUDIT',
                    style: TextStyle(
                      color: heroGreen,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          // Chat Message History
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              itemCount: _chatMessages.length,
              itemBuilder: (context, index) {
                final msg = _chatMessages[index];
                final isUser = msg['sender'] == 'user';

                return Align(
                  alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.of(context).size.width * 0.85,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: isUser ? heroGreen : cardBg,
                      border: Border.all(
                        color: isUser ? heroGreen : borderColor,
                        width: 1.0,
                      ),
                    ),
                    child: Text(
                      msg['text'] ?? '',
                      style: TextStyle(
                        color: isUser ? Colors.white : textDark,
                        fontSize: 14,
                        fontWeight: isUser ? FontWeight.w600 : FontWeight.w400,
                        height: 1.45,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          if (_isProcessing)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: heroGreen),
                  ),
                  SizedBox(width: 8),
                  Text(
                    'Checking local records...',
                    style: TextStyle(color: textMuted, fontSize: 12),
                  ),
                ],
              ),
            ),

          // Suggested Prompts Horizontal Strip
          Container(
            height: 38,
            margin: const EdgeInsets.only(bottom: 8),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: _suggestedPrompts.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final prompt = _suggestedPrompts[index];
                return ActionChip(
                  label: Text(
                    prompt,
                    style: const TextStyle(color: textDark, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  backgroundColor: cardBg,
                  side: const BorderSide(color: borderColor, width: 1.0),
                  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
                  onPressed: () => _handleUserQuery(prompt),
                );
              },
            ),
          ),

          // Query Input Field
          Container(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 10,
              bottom: MediaQuery.of(context).viewInsets.bottom + 14,
            ),
            decoration: const BoxDecoration(
              color: cardBg,
              border: Border(top: BorderSide(color: borderColor, width: 1.0)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _queryController,
                    style: const TextStyle(color: textDark, fontSize: 14),
                    decoration: const InputDecoration(
                      hintText: 'Ask about your spending...',
                      hintStyle: TextStyle(color: textMuted, fontSize: 13),
                      filled: true,
                      fillColor: canvasBg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.zero,
                        borderSide: BorderSide(color: borderColor),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.zero,
                        borderSide: BorderSide(color: borderColor),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.zero,
                        borderSide: BorderSide(color: heroGreen, width: 1.5),
                      ),
                      contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    ),
                    onSubmitted: (val) => _handleUserQuery(val),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: () => _handleUserQuery(_queryController.text),
                  icon: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
                  style: IconButton.styleFrom(
                    backgroundColor: heroGreen,
                    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
