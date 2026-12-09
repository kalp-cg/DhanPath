import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/transaction_provider.dart';
import '../services/daily_audit_engine.dart';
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
    'Where can I save?',
    'Forecast month end',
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

  Future<void> _initBriefing() async {
    final provider = Provider.of<TransactionProvider>(context, listen: false);
    await provider.ensureLoaded();
    if (provider.monthlyBudget == null) {
      await provider.refreshMonthlyBudget();
    }
    if (!mounted) return;
    final fullGreeting = DailyAuditEngine.buildGreeting(
      transactions: provider.allTransactions,
      dailyBudgetLeft: provider.dailyBudgetLeft,
      symbol: CurrencyHelper.symbol,
    );

    setState(() {
      _chatMessages.add({'sender': 'boss_ai', 'text': fullGreeting});
    });
  }

  void _handleUserQuery(String query) {
    if (query.trim().isEmpty) return;
    HapticFeedback.lightImpact();

    setState(() {
      _chatMessages.add({'sender': 'user', 'text': query});
      _isProcessing = true;
    });
    _queryController.clear();

    Future.delayed(const Duration(milliseconds: 200), () {
      if (!mounted) return;
      final provider = Provider.of<TransactionProvider>(context, listen: false);
      final response = DailyAuditEngine.answerQuery(
        query,
        transactions: provider.allTransactions,
        currentMonthExpenses: provider.currentMonthBreakdown.expenses,
        lastMonthExpenses: provider.lastMonthBreakdown.expenses,
        dailyBudgetLeft: provider.dailyBudgetLeft,
        symbol: CurrencyHelper.symbol,
      );

      setState(() {
        _chatMessages.add({'sender': 'boss_ai', 'text': response});
        _isProcessing = false;
      });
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
            child: _chatMessages.isEmpty
                ? const Center(
                    child: Text(
                      'Checking local records...',
                      style: TextStyle(color: textMuted, fontSize: 13),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    itemCount: _chatMessages.length,
                    itemBuilder: (context, index) {
                      final msg = _chatMessages[index];
                      final isUser = msg['sender'] == 'user';

                      return Align(
                        alignment: isUser
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * 0.85,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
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
                              fontWeight: isUser
                                  ? FontWeight.w600
                                  : FontWeight.w400,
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
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: heroGreen,
                    ),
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
                    style: const TextStyle(
                      color: textDark,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  backgroundColor: cardBg,
                  side: const BorderSide(color: borderColor, width: 1.0),
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.zero,
                  ),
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
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                    onSubmitted: (val) => _handleUserQuery(val),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: () => _handleUserQuery(_queryController.text),
                  icon: const Icon(
                    Icons.send_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                  style: IconButton.styleFrom(
                    backgroundColor: heroGreen,
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.zero,
                    ),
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
