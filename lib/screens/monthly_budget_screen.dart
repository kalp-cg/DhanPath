import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../providers/transaction_provider.dart';
import '../services/budget_service.dart';
import '../services/user_preferences_service.dart';
import '../core/categories.dart';

class MonthlyBudgetScreen extends StatefulWidget {
  const MonthlyBudgetScreen({super.key});

  @override
  State<MonthlyBudgetScreen> createState() => _MonthlyBudgetScreenState();
}

class _MonthlyBudgetScreenState extends State<MonthlyBudgetScreen> {
  final BudgetService _budgetService = BudgetService();
  String _currentMonth = DateFormat('yyyy-MM').format(DateTime.now());
  List<Map<String, dynamic>> _budgets = [];
  bool _isLoading = true;
  Map<String, double> _summary = {'budget': 0.0, 'spent': 0.0};

  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const saffronOrange = Color(0xFFD97706);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);
  static const sageTint = Color(0xFFDEE7DF);

  @override
  void initState() {
    super.initState();
    _loadBudgets();
  }

  Future<void> _loadBudgets() async {
    if (mounted) setState(() => _isLoading = true);
    final budgets = await _budgetService.getBudgetsForMonth(_currentMonth);
    final summary = await _budgetService.getTotalBudgetVsSpending(
      _currentMonth,
    );

    await _budgetService.checkBudgetAlerts(_currentMonth);

    if (!mounted) return;
    setState(() {
      _budgets = budgets;
      _summary = summary;
      _isLoading = false;
    });
    if (_currentMonth == DateFormat('yyyy-MM').format(DateTime.now())) {
      context.read<TransactionProvider>().setMonthlyBudget(summary['budget']);
    }
  }

  void _changeMonth(int months) {
    final date = DateTime.parse('$_currentMonth-01');
    final newDate = DateTime(date.year, date.month + months);
    setState(() {
      _currentMonth = DateFormat('yyyy-MM').format(newDate);
    });
    _loadBudgets();
  }

  Future<void> _showCycleSettingsDialog() async {
    final current = await BudgetService.getCycleConfig();
    if (!mounted) return;
    String cycleType = current.cycleType;
    int anchor = current.repeatAnchor;
    bool rollover = current.rolloverEnabled;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
          backgroundColor: cardBg,
          title: const Text(
            'BUDGET CYCLE & ROLLOVER',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: heroGreen,
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: cycleType,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Cycle Boundary',
                    border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'monthly',
                      child: Text('Fixed Day of Month'),
                    ),
                    DropdownMenuItem(
                      value: 'last_working_day',
                      child: Text('Last Working Day (Payday)'),
                    ),
                    DropdownMenuItem(
                      value: 'weekly',
                      child: Text('Weekly (Mon-Sun)'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setDlgState(() => cycleType = v);
                  },
                ),
                if (cycleType == 'monthly') ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    initialValue: anchor.clamp(1, 31),
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Start Day (1-31)',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.zero,
                      ),
                    ),
                    items: List.generate(31, (i) => i + 1)
                        .map(
                          (d) =>
                              DropdownMenuItem(value: d, child: Text('Day $d')),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDlgState(() => anchor = v);
                    },
                  ),
                ],
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: rollover,
                  activeThumbColor: heroGreen,
                  title: const Text(
                    'Bounded Rollover',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'Carries unspent/overspent within [-100%, +100%] of previous limit',
                    style: TextStyle(fontSize: 11, color: textMuted),
                  ),
                  onChanged: (v) => setDlgState(() => rollover = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('CANCEL'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: heroGreen,
                foregroundColor: Colors.white,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.zero,
                ),
              ),
              onPressed: () async {
                await BudgetService.saveCycleConfig(
                  BudgetCycleConfig(
                    cycleType: cycleType,
                    repeatAnchor: cycleType == 'last_working_day' ? -1 : anchor,
                    rolloverEnabled: rollover,
                  ),
                );
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: const Text('APPLY'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) await _loadBudgets();
  }

  Future<void> _showSetBudgetDialog({
    Map<String, dynamic>? existingBudget,
  }) async {
    final categoryController = TextEditingController(
      text: existingBudget?['category'],
    );
    final amountController = TextEditingController(
      text: existingBudget != null ? existingBudget['amount'].toString() : '',
    );

    const List<String> categories = Categories.expense;

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        backgroundColor: cardBg,
        title: Text(
          existingBudget == null ? 'SET CATEGORY LIMIT' : 'EDIT CATEGORY LIMIT',
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
            color: heroGreen,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (existingBudget == null)
              DropdownButtonFormField<String>(
                value: categories.contains(categoryController.text)
                    ? categoryController.text
                    : null,
                dropdownColor: cardBg,
                hint: const Text(
                  'Select Category',
                  style: TextStyle(color: textMuted),
                ),
                decoration: const InputDecoration(
                  border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.zero,
                    borderSide: BorderSide(color: heroGreen),
                  ),
                ),
                items: categories
                    .map(
                      (c) => DropdownMenuItem(
                        value: c,
                        child: Text(c, style: const TextStyle(color: textDark)),
                      ),
                    )
                    .toList(),
                onChanged: (val) => categoryController.text = val ?? '',
              ),
            if (existingBudget != null)
              TextFormField(
                controller: categoryController,
                style: const TextStyle(color: textDark),
                decoration: const InputDecoration(
                  labelText: 'Category',
                  labelStyle: TextStyle(color: textMuted),
                  border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                ),
                readOnly: true,
                enabled: false,
              ),
            const SizedBox(height: 16),
            TextField(
              controller: amountController,
              style: const TextStyle(color: textDark),
              decoration: InputDecoration(
                labelText: 'Amount (${CurrencyHelper.symbol})',
                labelStyle: const TextStyle(color: textMuted),
                border: const OutlineInputBorder(
                  borderRadius: BorderRadius.zero,
                ),
                focusedBorder: const OutlineInputBorder(
                  borderRadius: BorderRadius.zero,
                  borderSide: BorderSide(color: heroGreen),
                ),
              ),
              keyboardType: TextInputType.number,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'CANCEL',
              style: TextStyle(color: textMuted, fontWeight: FontWeight.w700),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: heroGreen,
              foregroundColor: Colors.white,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.zero,
              ),
            ),
            onPressed: () async {
              if (categoryController.text.isNotEmpty &&
                  amountController.text.isNotEmpty) {
                final amount = double.tryParse(amountController.text) ?? 0.0;
                await _budgetService.setBudget(
                  categoryController.text,
                  amount,
                  _currentMonth,
                );
                if (context.mounted) Navigator.pop(context);
                _loadBudgets();
              }
            },
            child: const Text(
              'SAVE LIMIT',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final date = DateTime.parse('$_currentMonth-01');
    final monthDisplay = DateFormat('MMMM yyyy').format(date);
    double totalBudget = _summary['budget'] ?? 0;
    double totalSpent = _summary['spent'] ?? 0;
    double progress = totalBudget > 0
        ? (totalSpent / totalBudget).clamp(0.0, 1.0)
        : 0.0;

    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        title: const Text(
          'Monthly Budget Limits',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: textDark,
          ),
        ),
        backgroundColor: canvasBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: textDark),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            tooltip: 'Budget cycle & rollover',
            icon: const Icon(Icons.tune_rounded, color: textDark),
            onPressed: _showCycleSettingsDialog,
          ),
          IconButton(
            icon: const Icon(Icons.add_rounded, color: heroGreen, size: 26),
            onPressed: () => _showSetBudgetDialog(),
          ),
        ],
      ),
      body: Column(
        children: [
          // Month Selector
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 20.0,
              vertical: 12.0,
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: cardBg,
                border: Border.all(color: borderColor, width: 1.0),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    icon: const Icon(
                      Icons.chevron_left_rounded,
                      color: textDark,
                    ),
                    onPressed: () => _changeMonth(-1),
                  ),
                  Text(
                    monthDisplay.toUpperCase(),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: textDark,
                      letterSpacing: 0.8,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.chevron_right_rounded,
                      color: textDark,
                    ),
                    onPressed: () => _changeMonth(1),
                  ),
                ],
              ),
            ),
          ),

          // Total Summary Card
          if (!_isLoading)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20.0),
              child: Container(
                padding: const EdgeInsets.all(20.0),
                decoration: BoxDecoration(
                  color: cardBg,
                  border: Border.all(color: borderColor, width: 1.0),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'TOTAL SPENDING VS LIMIT',
                      style: TextStyle(
                        color: textMuted,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          '₹${totalSpent.toStringAsFixed(0)}',
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                            color: textDark,
                          ),
                        ),
                        Text(
                          'Limit ₹${totalBudget.toStringAsFixed(0)}',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: textMuted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    LinearProgressIndicator(
                      value: progress,
                      backgroundColor: sageTint,
                      color: progress > 0.9
                          ? const Color(0xFFDC2626)
                          : heroGreen,
                      minHeight: 8,
                      borderRadius: BorderRadius.zero,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${(progress * 100).toStringAsFixed(1)}% of limit utilized',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: progress > 0.9
                            ? const Color(0xFFDC2626)
                            : textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),

          const SizedBox(height: 16),

          // Budgets List
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: heroGreen),
                  )
                : _budgets.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.account_balance_wallet_outlined,
                          size: 48,
                          color: textMuted,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'No budget limits set for $monthDisplay',
                          style: const TextStyle(
                            color: textMuted,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          onPressed: () => _showSetBudgetDialog(),
                          icon: const Icon(Icons.add, size: 16),
                          label: const Text('ADD CATEGORY LIMIT'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: heroGreen,
                            foregroundColor: Colors.white,
                            shape: const RoundedRectangleBorder(
                              borderRadius: BorderRadius.zero,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 4,
                    ),
                    itemCount: _budgets.length,
                    itemBuilder: (context, index) {
                      final item = _budgets[index];
                      final amount =
                          ((item['effective_amount'] ?? item['amount']) as num)
                              .toDouble();
                      final spent = (item['spent'] as num).toDouble();
                      final rollover = ((item['rollover'] ?? 0.0) as num)
                          .toDouble();
                      final category = item['category'] as String;
                      final itemProgress = amount > 0
                          ? (spent / amount).clamp(0.0, 1.0)
                          : 0.0;
                      final isOver = spent > amount;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: cardBg,
                          border: Border.all(color: borderColor, width: 1.0),
                        ),
                        child: InkWell(
                          onTap: () =>
                              _showSetBudgetDialog(existingBudget: item),
                          child: Padding(
                            padding: const EdgeInsets.all(16.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        category,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w800,
                                          color: textDark,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '₹${spent.toStringAsFixed(0)} / ₹${amount.toStringAsFixed(0)}${rollover.abs() >= 1 ? ' (${rollover > 0 ? '+' : ''}₹${rollover.toStringAsFixed(0)})' : ''}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                        color: isOver
                                            ? const Color(0xFFDC2626)
                                            : textDark,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                LinearProgressIndicator(
                                  value: itemProgress,
                                  backgroundColor: sageTint,
                                  color: isOver
                                      ? const Color(0xFFDC2626)
                                      : (itemProgress > 0.8
                                            ? saffronOrange
                                            : heroGreen),
                                  minHeight: 6,
                                  borderRadius: BorderRadius.zero,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
