import 'dart:math';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/categories.dart';
import '../models/transaction_model.dart';
import 'database_helper.dart';
import 'notification_service.dart';
import 'smart_ledger_service.dart';

class BudgetCycleConfig {
  final String cycleType; // 'monthly' | 'last_working_day' | 'weekly'
  final int repeatAnchor; // 1..31 for monthly, -1 for last_working_day
  final bool rolloverEnabled;

  const BudgetCycleConfig({
    this.cycleType = 'monthly',
    this.repeatAnchor = 1,
    this.rolloverEnabled = false,
  });
}

class SafeToSpendSnapshot {
  final double liquidTotal;
  final double unpaidCardDues;
  final double upcomingBills;
  final double safeToSpend;
  final bool hasConfiguredAccounts;

  const SafeToSpendSnapshot({
    required this.liquidTotal,
    required this.unpaidCardDues,
    required this.upcomingBills,
    required this.safeToSpend,
    required this.hasConfiguredAccounts,
  });

  bool get isPositive => safeToSpend >= 0;
}

class ChallengeDayCell {
  final DateTime date;
  final bool passed; // true if 0 qualifying spend on this day
  final bool isFuture;
  final double spentAmount;

  const ChallengeDayCell({
    required this.date,
    required this.passed,
    required this.isFuture,
    required this.spentAmount,
  });
}

class ChallengeProgress {
  final int id;
  final String kind; // 'no_spend_days' | 'category_week'
  final String? categoryName;
  final DateTime startDate;
  final int lengthDays;
  final int targetDays;
  final int passedDays;
  final int currentStreak;
  final List<ChallengeDayCell> days;

  const ChallengeProgress({
    required this.id,
    required this.kind,
    this.categoryName,
    required this.startDate,
    required this.lengthDays,
    required this.targetDays,
    required this.passedDays,
    required this.currentStreak,
    required this.days,
  });

  bool get isCompleted => passedDays >= targetDays;
  double get completionRatio =>
      targetDays > 0 ? (passedDays / targetDays).clamp(0.0, 1.0) : 0.0;
}

class BudgetService {
  static const _prefCycleType = 'budget_cycle_type';
  static const _prefRepeatAnchor = 'budget_repeat_anchor';
  static const _prefRollover = 'budget_rollover';

  final dbHelper = DatabaseHelper.instance;

  static Future<BudgetCycleConfig> getCycleConfig() async {
    final prefs = await SharedPreferences.getInstance();
    return BudgetCycleConfig(
      cycleType: prefs.getString(_prefCycleType) ?? 'monthly',
      repeatAnchor: prefs.getInt(_prefRepeatAnchor) ?? 1,
      rolloverEnabled: prefs.getBool(_prefRollover) ?? false,
    );
  }

  static Future<void> saveCycleConfig(BudgetCycleConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefCycleType, config.cycleType);
    await prefs.setInt(_prefRepeatAnchor, config.repeatAnchor);
    await prefs.setBool(_prefRollover, config.rolloverEnabled);
  }

  /// Last weekday (Mon-Fri) of month [year]-[month].
  static DateTime lastWorkingDayOfMonth(int year, int month) {
    final lastDay = DateTime(year, month + 1, 0);
    var d = lastDay;
    while (d.weekday == DateTime.saturday || d.weekday == DateTime.sunday) {
      d = d.subtract(const Duration(days: 1));
    }
    return d;
  }

  /// Resolves inclusive [start, end] cycle dates around [referenceDate].
  static ({DateTime start, DateTime end}) resolveCycleRange({
    required DateTime referenceDate,
    String cycleType = 'monthly',
    int repeatAnchor = 1,
  }) {
    final refDay = DateTime(
      referenceDate.year,
      referenceDate.month,
      referenceDate.day,
    );

    if (cycleType == 'weekly') {
      final start = refDay.subtract(Duration(days: refDay.weekday - 1));
      final end = DateTime(
        start.year,
        start.month,
        start.day + 6,
        23,
        59,
        59,
        999,
      );
      return (start: start, end: end);
    }

    if (cycleType == 'last_working_day' || repeatAnchor == -1) {
      final thisLwd = lastWorkingDayOfMonth(refDay.year, refDay.month);
      if (!refDay.isBefore(thisLwd)) {
        final nextMonth = DateTime(refDay.year, refDay.month + 1, 1);
        final nextLwd = lastWorkingDayOfMonth(nextMonth.year, nextMonth.month);
        return (
          start: thisLwd,
          end: nextLwd.subtract(const Duration(milliseconds: 1)),
        );
      } else {
        final prevMonth = DateTime(refDay.year, refDay.month - 1, 1);
        final prevLwd = lastWorkingDayOfMonth(prevMonth.year, prevMonth.month);
        return (
          start: prevLwd,
          end: thisLwd.subtract(const Duration(milliseconds: 1)),
        );
      }
    }

    final anchor = repeatAnchor.clamp(1, 31);
    DateTime clampedAnchorDate(int year, int month) {
      final maxDay = DateTime(year, month + 1, 0).day;
      return DateTime(year, month, min(anchor, maxDay));
    }

    final thisAnchor = clampedAnchorDate(refDay.year, refDay.month);
    if (!refDay.isBefore(thisAnchor)) {
      final nextAnchor = clampedAnchorDate(
        refDay.month == 12 ? refDay.year + 1 : refDay.year,
        refDay.month == 12 ? 1 : refDay.month + 1,
      );
      return (
        start: thisAnchor,
        end: nextAnchor.subtract(const Duration(milliseconds: 1)),
      );
    } else {
      final prevAnchor = clampedAnchorDate(
        refDay.month == 1 ? refDay.year - 1 : refDay.year,
        refDay.month == 1 ? 12 : refDay.month - 1,
      );
      return (
        start: prevAnchor,
        end: thisAnchor.subtract(const Duration(milliseconds: 1)),
      );
    }
  }

  /// Bounded rollover clamped within [-prevBudget, +prevBudget].
  static double computeBoundedRollover({
    required double prevBudget,
    required double prevSpent,
  }) {
    if (prevBudget <= 0) return 0.0;
    final raw = prevBudget - prevSpent;
    return raw.clamp(-prevBudget, prevBudget).toDouble();
  }

  Future<void> setBudget(
    String rawCategory,
    double amount,
    String month, {
    String? cycleType,
    int? repeatAnchor,
    bool? rolloverEnabled,
  }) async {
    final category = Categories.normalize(rawCategory);
    final db = await dbHelper.database;
    final now = DateTime.now().toIso8601String();
    final cfg = await getCycleConfig();

    final existing = await db.query(
      'budgets',
      where: 'category = ? AND month = ?',
      whereArgs: [category, month],
    );

    if (existing.isNotEmpty) {
      await db.update(
        'budgets',
        {
          'amount': amount,
          'cycle_type': cycleType ?? cfg.cycleType,
          'repeat_anchor': repeatAnchor ?? cfg.repeatAnchor,
          'rollover_enabled': (rolloverEnabled ?? cfg.rolloverEnabled) ? 1 : 0,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [existing.first['id']],
      );
    } else {
      await db.insert('budgets', {
        'category': category,
        'amount': amount,
        'month': month,
        'spent': 0.0,
        'cycle_type': cycleType ?? cfg.cycleType,
        'repeat_anchor': repeatAnchor ?? cfg.repeatAnchor,
        'rollover_enabled': (rolloverEnabled ?? cfg.rolloverEnabled) ? 1 : 0,
        'created_at': now,
        'updated_at': now,
      });
    }
  }

  Future<List<Map<String, dynamic>>> getBudgetsForMonth(String month) async {
    final db = await dbHelper.database;
    final cfg = await getCycleConfig();

    final budgets = await db.query(
      'budgets',
      where: 'month = ?',
      whereArgs: [month],
    );

    final result = <Map<String, dynamic>>[];

    for (final budget in budgets) {
      final category = budget['category'] as String;
      final cycleType =
          (budget['cycle_type'] as String?) ?? cfg.cycleType;
      final anchor =
          (budget['repeat_anchor'] as num?)?.toInt() ?? cfg.repeatAnchor;
      final itemRollover =
          ((budget['rollover_enabled'] as num?)?.toInt() == 1) ||
          cfg.rolloverEnabled;

      final refDate = DateTime.parse('$month-${min(max(anchor, 1), 28).toString().padLeft(2, '0')}');
      final range = resolveCycleRange(
        referenceDate: refDate,
        cycleType: cycleType,
        repeatAnchor: anchor,
      );

      final spending = await _calculateSpendingRange(
        category,
        range.start,
        range.end,
      );
      double budgetAmount = (budget['amount'] as num).toDouble();
      double rolloverAmt = 0.0;

      if (itemRollover) {
        rolloverAmt = await _calculateRollover(
          category,
          month,
          cycleType: cycleType,
          repeatAnchor: anchor,
        );
        budgetAmount = max(0.0, budgetAmount + rolloverAmt);
      }

      final budgetMap = Map<String, dynamic>.from(budget);
      budgetMap['spent'] = spending;
      budgetMap['rollover_amount'] = rolloverAmt;
      budgetMap['effective_amount'] = budgetAmount;
      budgetMap['cycle_start'] = range.start.toIso8601String();
      budgetMap['cycle_end'] = range.end.toIso8601String();
      result.add(budgetMap);
    }

    return result;
  }

  Future<double> _calculateRollover(
    String category,
    String currentMonth, {
    String cycleType = 'monthly',
    int repeatAnchor = 1,
  }) async {
    final db = await dbHelper.database;
    final parts = currentMonth.split('-');
    final year = int.parse(parts[0]);
    final month = int.parse(parts[1]);

    final prevDate = DateTime(year, month - 1, 1);
    final prevMonth = DateFormat('yyyy-MM').format(prevDate);

    final prevBudgets = await db.query(
      'budgets',
      where: 'category = ? AND month = ?',
      whereArgs: [category, prevMonth],
    );

    if (prevBudgets.isEmpty) return 0.0;

    final prevBudgetAmount = (prevBudgets.first['amount'] as num).toDouble();
    final prevAnchor =
        (prevBudgets.first['repeat_anchor'] as num?)?.toInt() ?? repeatAnchor;
    final prevCycle =
        (prevBudgets.first['cycle_type'] as String?) ?? cycleType;
    final prevRef = DateTime(
      prevDate.year,
      prevDate.month,
      min(max(prevAnchor, 1), 28),
    );
    final prevRange = resolveCycleRange(
      referenceDate: prevRef,
      cycleType: prevCycle,
      repeatAnchor: prevAnchor,
    );

    final prevSpent = await _calculateSpendingRange(
      category,
      prevRange.start,
      prevRange.end,
    );

    return computeBoundedRollover(
      prevBudget: prevBudgetAmount,
      prevSpent: prevSpent,
    );
  }

  Future<double> _calculateSpendingRange(
    String category,
    DateTime start,
    DateTime end,
  ) async {
    final db = await dbHelper.database;
    final result = await db.rawQuery(
      '''
      SELECT COALESCE(SUM(amount), 0) as total
      FROM transactions
      WHERE category = ?
        AND type IN ('expense', 'credit')
        AND date BETWEEN ? AND ?
        AND is_deleted = 0
        AND COALESCE(excluded_from_analytics, 0) = 0
        AND transfer_pair_id IS NULL
      ''',
      [category, start.toIso8601String(), end.toIso8601String()],
    );

    return (result.first['total'] as num?)?.toDouble() ?? 0.0;
  }

  Future<Map<String, double>> getTotalBudgetVsSpending(String month) async {
    final budgets = await getBudgetsForMonth(month);
    double totalBudget = 0;
    double totalSpent = 0;

    for (final b in budgets) {
      totalBudget += (b['effective_amount'] ?? b['amount'] as num).toDouble();
      totalSpent += (b['spent'] as num).toDouble();
    }
    return {'budget': totalBudget, 'spent': totalSpent};
  }

  Future<void> deleteBudget(int id) async {
    final db = await dbHelper.database;
    await db.delete('budgets', where: 'id = ?', whereArgs: [id]);
  }

  /// Calculates Safe-to-Spend = Liquid Accounts Balance
  ///   minus Unpaid Credit Card Dues
  ///   minus Unpaid Upcoming Bills (next 7 days / unpaid reminders).
  Future<SafeToSpendSnapshot> calculateSafeToSpend({DateTime? now}) async {
    final refNow = now ?? DateTime.now();
    final db = await dbHelper.database;

    final accounts = await db.query(
      'accounts',
      where: "is_active = 1 AND account_type IN ('Savings', 'Current', 'Cash')",
    );
    double liquidTotal = 0.0;
    bool hasConfigured = false;
    for (final a in accounts) {
      final bal = (a['current_balance'] as num?)?.toDouble();
      if (bal != null) {
        hasConfigured = true;
        liquidTotal += bal;
      }
    }

    final cards = await SmartLedgerService().getCreditCardSummaries(now: refNow);
    final cardDues = cards.fold(0.0, (s, c) => s + c.outstandingDue);

    double upcomingBills = 0.0;
    final recBills = await db.query(
      'recurring_bills',
      where: 'is_active = 1',
    );
    for (final b in recBills) {
      final lastPaidStr = b['last_paid'] as String?;
      final lastPaid = lastPaidStr != null ? DateTime.tryParse(lastPaidStr) : null;
      final paidThisMonth =
          lastPaid != null &&
          lastPaid.year == refNow.year &&
          lastPaid.month == refNow.month;
      if (paidThisMonth) continue;
      final dueDay = (b['day_of_month'] as num?)?.toInt() ?? 1;
      int diff = dueDay - refNow.day;
      if (diff < 0) diff += 30;
      if (diff <= 14) {
        upcomingBills += (b['amount'] as num?)?.toDouble() ?? 0.0;
      }
    }

    final reminders = await db.query(
      'bill_reminders',
      where: "is_active = 1 AND status != 'paid'",
    );
    for (final r in reminders) {
      final dueDate = DateTime.tryParse((r['next_due_date'] ?? '').toString());
      if (dueDate != null &&
          dueDate.difference(refNow).inDays <= 14 &&
          dueDate.difference(refNow).inDays >= -3) {
        upcomingBills += (r['amount'] as num?)?.toDouble() ?? 0.0;
      }
    }

    return SafeToSpendSnapshot(
      liquidTotal: liquidTotal,
      unpaidCardDues: cardDues,
      upcomingBills: upcomingBills,
      safeToSpend: liquidTotal - cardDues - upcomingBills,
      hasConfiguredAccounts: hasConfigured,
    );
  }

  // ── Challenges Evaluation ─────────────────────────────────────────────

  Future<int> createChallenge({
    required String kind, // 'no_spend_days' | 'category_week'
    String? categoryName,
    DateTime? startDate,
    int lengthDays = 7,
    int? targetDays,
  }) async {
    final db = await dbHelper.database;
    final start = startDate ?? DateTime.now();
    final dayStart = DateTime(start.year, start.month, start.day);
    return await db.insert('challenges', {
      'kind': kind,
      'category_name': categoryName,
      'start_date': dayStart.toIso8601String(),
      'length_days': lengthDays,
      'target_days': targetDays ?? lengthDays,
      'status': 'active',
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<void> deleteChallenge(int id) async {
    final db = await dbHelper.database;
    await db.delete('challenges', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<ChallengeProgress>> getChallengesWithProgress({
    DateTime? now,
  }) async {
    final refNow = now ?? DateTime.now();
    final db = await dbHelper.database;
    final rows = await db.query('challenges', orderBy: 'id DESC');
    if (rows.isEmpty) return const [];
    final allTxns = await dbHelper.readAllTransactions();

    return rows
        .map(
          (r) => evaluateChallengeRow(
            row: r,
            transactions: allTxns,
            now: refNow,
          ),
        )
        .toList();
  }

  static ChallengeProgress evaluateChallengeRow({
    required Map<String, dynamic> row,
    required List<Transaction> transactions,
    DateTime? now,
  }) {
    final refNow = now ?? DateTime.now();
    final today = DateTime(refNow.year, refNow.month, refNow.day);
    final id = (row['id'] as num?)?.toInt() ?? 0;
    final kind = (row['kind'] ?? 'no_spend_days').toString();
    final catName = row['category_name'] as String?;
    final parsedStart =
        DateTime.tryParse((row['start_date'] ?? '').toString()) ?? today;
    final start = DateTime(parsedStart.year, parsedStart.month, parsedStart.day);
    final lengthDays = ((row['length_days'] as num?)?.toInt() ?? 7).clamp(1, 90);
    final targetDays =
        ((row['target_days'] as num?)?.toInt() ?? lengthDays).clamp(1, lengthDays);

    final dailySpend = <String, double>{};
    for (final t in transactions) {
      if (!SmartLedgerService.countsInAnalytics(t)) continue;
      if (t.type != TransactionType.expense &&
          t.type != TransactionType.credit) {
        continue;
      }
      if (kind == 'category_week' && catName != null && catName.isNotEmpty) {
        if (Categories.normalize(t.category) != Categories.normalize(catName)) {
          continue;
        }
      }
      final key =
          '${t.date.year}-${t.date.month.toString().padLeft(2, '0')}-${t.date.day.toString().padLeft(2, '0')}';
      dailySpend[key] = (dailySpend[key] ?? 0.0) + t.amount;
    }

    final cells = <ChallengeDayCell>[];
    int passed = 0;
    int streak = 0;
    int maxStreak = 0;

    for (int i = 0; i < lengthDays; i++) {
      final d = start.add(Duration(days: i));
      final key =
          '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      final isFuture = d.isAfter(today);
      final spent = dailySpend[key] ?? 0.0;
      final ok = !isFuture && spent <= 0.0;
      if (ok) {
        passed++;
        streak++;
        if (streak > maxStreak) maxStreak = streak;
      } else if (!isFuture) {
        streak = 0;
      }
      cells.add(
        ChallengeDayCell(
          date: d,
          passed: ok,
          isFuture: isFuture,
          spentAmount: spent,
        ),
      );
    }

    return ChallengeProgress(
      id: id,
      kind: kind,
      categoryName: catName,
      startDate: start,
      lengthDays: lengthDays,
      targetDays: targetDays,
      passedDays: passed,
      currentStreak: maxStreak,
      days: cells,
    );
  }

  /// Alerts when a category passes the warning level and again when it passes
  /// the limit; each once per category per month.
  Future<void> checkBudgetAlerts(String month) async {
    final prefs = await SharedPreferences.getInstance();
    final notificationsEnabled = prefs.getBool('budget_notifications') ?? true;
    if (!notificationsEnabled) return;

    final alertThreshold = prefs.getDouble('budget_alert_threshold') ?? 0.8;
    final budgets = await getBudgetsForMonth(month);

    for (final budget in budgets) {
      final category = budget['category'] as String;
      final spent = (budget['spent'] as num).toDouble();
      final amount = (budget['effective_amount'] ?? budget['amount'] as num)
          .toDouble();
      if (amount <= 0 || spent / amount < alertThreshold) continue;

      final level = spent >= amount ? 'limit' : 'warning';
      final key = 'budget_alert_${category}_${month}_$level';
      if (prefs.getBool(key) == true) continue;

      final sent = await NotificationService().showBudgetAlert(
        category: category,
        spent: spent,
        budget: amount,
        thresholdPercent: alertThreshold * 100,
      );
      if (sent) await prefs.setBool(key, true);
    }
  }
}
