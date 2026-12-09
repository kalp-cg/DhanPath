import '../core/categories.dart';
import '../models/transaction_model.dart';
import 'budget_service.dart';
import 'smart_ledger_service.dart';
import 'spending_insights_engine.dart';

/// Pure calculation & query engine for the 9 PM Daily Audit screen.
/// Reads only live (`!isDeleted`) transactions and reports exact figures.
class DailyAuditEngine {
  static String buildGreeting({
    required List<Transaction> transactions,
    required double? dailyBudgetLeft,
    required String symbol,
    DateTime? now,
  }) {
    final current = now ?? DateTime.now();
    final todayTxns = _expensesOnDay(transactions, current);
    final todaySpent = todayTxns.fold<double>(0.0, (s, t) => s + t.amount);

    final catMap = <String, double>{};
    for (final t in todayTxns) {
      catMap[t.category] = (catMap[t.category] ?? 0.0) + t.amount;
    }

    var topCategory = 'Expenses';
    var topCategoryAmount = 0.0;
    catMap.forEach((k, v) {
      if (v > topCategoryAmount) {
        topCategoryAmount = v;
        topCategory = k;
      }
    });

    final pct = todaySpent > 0
        ? ((topCategoryAmount / todaySpent) * 100).round()
        : 0;

    final bullet1 =
        'You logged ${todayTxns.length} ${todayTxns.length == 1 ? 'expense' : 'expenses'} today totaling $symbol${_fmt(todaySpent)}.';
    final bullet2 = todaySpent > 0
        ? '$topCategory accounted for $pct% ($symbol${_fmt(topCategoryAmount)}) of today\'s total.'
        : 'No expenses recorded today.';
    final bullet3 = dailyBudgetLeft == null
        ? 'Set monthly category limits to get a daily spending target.'
        : dailyBudgetLeft > 0
        ? 'You can spend about $symbol${_fmt(dailyBudgetLeft)} more today and stay on pace.'
        : 'You have reached today\'s spending pace. Review your limits before spending more.';

    final greeting = current.hour < 12
        ? 'Good morning'
        : current.hour < 17
        ? 'Good afternoon'
        : 'Good evening';
    return '$greeting. Here is your day so far:\n\n'
        '• $bullet1\n'
        '• $bullet2\n'
        '• $bullet3\n\n'
        'Ask anything about your spending or tap a prompt below.';
  }

  static String answerAdvisorQuery(
    String query, {
    required List<Transaction> transactions,
    required double currentMonthExpenses,
    required double lastMonthExpenses,
    required double? dailyBudgetLeft,
    required String symbol,
    SafeToSpendSnapshot? safeToSpend,
    List<LoanRecord> loans = const [],
    List<CreditCardSummary> creditCards = const [],
    DateTime? now,
  }) {
    final q = query.trim().toLowerCase();

    if (q.contains('safe to spend') ||
        q.contains('safe') ||
        q.contains('surakshit')) {
      if (safeToSpend == null || !safeToSpend.hasConfiguredAccounts) {
        return 'Add current balances to your Savings, Current, or Cash accounts to calculate Safe-to-Spend.';
      }
      final safeAmt = safeToSpend.safeToSpend < 0
          ? '-$symbol${_fmt(safeToSpend.safeToSpend.abs())}'
          : '$symbol${_fmt(safeToSpend.safeToSpend)}';
      return 'Your Safe-to-Spend is $safeAmt ($symbol${_fmt(safeToSpend.liquidTotal)} liquid minus $symbol${_fmt(safeToSpend.unpaidCardDues)} card dues and $symbol${_fmt(safeToSpend.upcomingBills)} upcoming bills).';
    }

    if (q.contains('loan') ||
        q.contains('udhaar') ||
        q.contains('udhar') ||
        q.contains('lent') ||
        q.contains('borrowed')) {
      final active = loans.where((l) => !l.isSettled).toList();
      if (active.isEmpty) {
        return 'You have zero active loans or udhaar entries pending.';
      }
      final lent = active
          .where((l) => l.direction == 'LENT')
          .fold<double>(0.0, (s, l) => s + l.remainingAmount);
      final borrowed = active
          .where((l) => l.direction == 'BORROWED')
          .fold<double>(0.0, (s, l) => s + l.remainingAmount);
      return 'Across ${active.length} active entries: $symbol${_fmt(lent)} receivable (lent) and $symbol${_fmt(borrowed)} payable (borrowed).';
    }

    if (q.contains('card bill') ||
        q.contains('credit card') ||
        q.contains('card due')) {
      if (creditCards.isEmpty) {
        return 'No active credit cards found on this device.';
      }
      final totalDue = creditCards.fold<double>(
        0.0,
        (s, c) => s + c.outstandingDue,
      );
      if (totalDue <= 0) {
        return 'All ${creditCards.length} tracked credit cards currently have $symbol${_fmt(0)} unpaid statement dues.';
      }
      return 'Total unpaid credit card dues: $symbol${_fmt(totalDue)} across ${creditCards.length} active cards.';
    }

    return answerQuery(
      query,
      transactions: transactions,
      currentMonthExpenses: currentMonthExpenses,
      lastMonthExpenses: lastMonthExpenses,
      dailyBudgetLeft: dailyBudgetLeft,
      symbol: symbol,
      now: now,
    );
  }

  static String answerQuery(
    String query, {
    required List<Transaction> transactions,
    required double currentMonthExpenses,
    required double lastMonthExpenses,
    required double? dailyBudgetLeft,
    required String symbol,
    DateTime? now,
  }) {
    final current = now ?? DateTime.now();
    final q = query.trim().toLowerCase();
    final monthExpenses = _expensesInMonth(transactions, current);
    final todayExpenses = _expensesOnDay(transactions, current);
    final wantsToday = q.contains('today');

    if (q.contains('food') ||
        q.contains('chai') ||
        q.contains('dinner') ||
        q.contains('lunch') ||
        q.contains('swiggy') ||
        q.contains('zomato')) {
      final source = wantsToday ? todayExpenses : monthExpenses;
      final matches = source
          .where(
            (t) =>
                Categories.normalize(t.category) == 'Food & Dining' ||
                t.merchantName.toLowerCase().contains('swiggy') ||
                t.merchantName.toLowerCase().contains('zomato') ||
                t.merchantName.toLowerCase().contains('chai'),
          )
          .toList();
      final total = matches.fold<double>(0.0, (s, t) => s + t.amount);
      final periodLabel = wantsToday ? 'today' : 'this month';
      return 'You have spent $symbol${_fmt(total)} on Food & Dining $periodLabel (${matches.length} ${matches.length == 1 ? 'entry' : 'entries'}).';
    }

    if (q.contains('cash')) {
      final source = wantsToday ? todayExpenses : monthExpenses;
      final cashTxns = source.where((t) {
        final bank = (t.bankName ?? '').toLowerCase();
        final from = (t.fromAccount ?? '').toLowerCase();
        final desc = (t.description ?? '').toLowerCase();
        return bank.contains('cash') ||
            from.contains('cash') ||
            desc.contains('cash');
      }).toList();
      final total = cashTxns.fold<double>(0.0, (s, t) => s + t.amount);
      final periodLabel = wantsToday ? 'today' : 'this month';
      return 'You have logged ${cashTxns.length} cash ${cashTxns.length == 1 ? 'expense' : 'expenses'} totaling $symbol${_fmt(total)} $periodLabel.';
    }

    if (q.contains('forecast') ||
        q.contains('month end') ||
        q.contains('month-end') ||
        q.contains('end of month')) {
      final expenses = transactions
          .where(
            (t) =>
                SmartLedgerService.countsInAnalytics(t) &&
                t.type == TransactionType.expense,
          )
          .toList();
      final f = SpendingInsightsEngine.forecast(
        expenses,
        symbol: symbol,
        now: current,
      );
      return f?.body ??
          'A month-end estimate needs at least a week of this month and five recorded expenses.';
    }

    if (q.contains('save') ||
        q.contains('saving') ||
        q.contains('insight') ||
        q.contains('habit') ||
        q.contains('pattern') ||
        q.contains('which day') ||
        q.contains('weekday')) {
      final insights = SpendingInsightsEngine.build(
        transactions,
        symbol: symbol,
        now: current,
      ).where((i) => i.kind != InsightKind.forecast).toList();
      if (insights.isEmpty) {
        return 'Not enough history yet to spot a pattern. Keep tracking for a few weeks and ask again.';
      }
      return insights.map((i) => '• ${i.title}. ${i.body}').join('\n');
    }

    if (q.contains('compare') || q.contains('last month')) {
      if (lastMonthExpenses <= 0) {
        return 'This month you spent $symbol${_fmt(currentMonthExpenses)}. No expenses were recorded for the same period last month.';
      }
      final diff = currentMonthExpenses - lastMonthExpenses;
      final pct = ((diff.abs() / lastMonthExpenses) * 100).round();
      if (diff > 0) {
        return 'This month you spent $symbol${_fmt(currentMonthExpenses)}, which is $symbol${_fmt(diff)} ($pct%) more than the same period last month ($symbol${_fmt(lastMonthExpenses)}).';
      }
      if (diff < 0) {
        return 'This month you spent $symbol${_fmt(currentMonthExpenses)}, which is $symbol${_fmt(diff.abs())} ($pct%) less than the same period last month ($symbol${_fmt(lastMonthExpenses)}).';
      }
      return 'This month you spent $symbol${_fmt(currentMonthExpenses)}, matching the same period last month.';
    }

    if (q.contains('budget') ||
        q.contains('limit') ||
        q.contains('within') ||
        q.contains('left')) {
      if (dailyBudgetLeft == null) {
        return 'Set monthly category limits first and I can calculate today\'s spending pace.';
      }
      if (dailyBudgetLeft > 0) {
        return 'You can spend about $symbol${_fmt(dailyBudgetLeft)} more today and stay on pace.';
      }
      return 'You have reached today\'s spending pace. Review your limits before spending more.';
    }

    if (wantsToday) {
      final todayTotal = todayExpenses.fold<double>(0.0, (s, t) => s + t.amount);
      return 'Today you logged ${todayExpenses.length} ${todayExpenses.length == 1 ? 'expense' : 'expenses'} totaling $symbol${_fmt(todayTotal)}.';
    }

    final matchedCategory = _matchCategory(q);
    if (matchedCategory != null) {
      final catTxns = monthExpenses
          .where((t) => Categories.normalize(t.category) == matchedCategory)
          .toList();
      final total = catTxns.fold<double>(0.0, (s, t) => s + t.amount);
      return 'You have spent $symbol${_fmt(total)} on $matchedCategory this month (${catTxns.length} ${catTxns.length == 1 ? 'entry' : 'entries'}).';
    }

    return 'This month you spent $symbol${_fmt(currentMonthExpenses)} across ${monthExpenses.length} tracked ${monthExpenses.length == 1 ? 'expense' : 'expenses'}.';
  }

  static List<Transaction> _expensesOnDay(
    List<Transaction> txns,
    DateTime day,
  ) {
    return txns
        .where(
          (t) =>
              SmartLedgerService.countsInAnalytics(t) &&
              t.type == TransactionType.expense &&
              t.date.year == day.year &&
              t.date.month == day.month &&
              t.date.day == day.day,
        )
        .toList();
  }

  static List<Transaction> _expensesInMonth(
    List<Transaction> txns,
    DateTime monthDate,
  ) {
    return txns
        .where(
          (t) =>
              SmartLedgerService.countsInAnalytics(t) &&
              t.type == TransactionType.expense &&
              t.date.year == monthDate.year &&
              t.date.month == monthDate.month,
        )
        .toList();
  }

  static String? _matchCategory(String q) {
    const keywords = <String, String>{
      'grocer': 'Groceries',
      'kirana': 'Groceries',
      'transport': 'Transportation',
      'cab': 'Transportation',
      'auto': 'Transportation',
      'petrol': 'Transportation',
      'fuel': 'Transportation',
      'shop': 'Shopping',
      'bill': 'Bills & Utilities',
      'utilit': 'Bills & Utilities',
      'recharge': 'Bills & Utilities',
      'movie': 'Entertainment',
      'entertain': 'Entertainment',
      'health': 'Healthcare',
      'medic': 'Healthcare',
      'doctor': 'Healthcare',
      'educat': 'Education',
      'travel': 'Travel',
      'rent': 'Rent & Housing',
    };
    for (final entry in keywords.entries) {
      if (q.contains(entry.key)) return entry.value;
    }
    return null;
  }

  static String _fmt(double amount) => amount.toStringAsFixed(0);
}
