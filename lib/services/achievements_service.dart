import '../models/transaction_model.dart';
import 'smart_ledger_service.dart';

class Achievement {
  final String id;
  final String title;
  final String description;
  final bool unlocked;

  /// 0..1 towards unlocking; 1 when unlocked.
  final double progress;

  const Achievement({
    required this.id,
    required this.title,
    required this.description,
    required this.unlocked,
    required this.progress,
  });
}

/// Milestones earned from the user's own records. Each one is computed from
/// real transactions every time, so it can never claim something that did
/// not happen.
class AchievementsService {
  static List<Achievement> compute(
    List<Transaction> transactions, {
    DateTime? now,
  }) {
    final current = now ?? DateTime.now();
    final live = transactions.where((t) => !t.isDeleted).toList();
    final expenses = live
        .where(
          (t) =>
              SmartLedgerService.countsInAnalytics(t) &&
              t.type == TransactionType.expense,
        )
        .toList();

    final activeDays = {for (final t in live) _day(t.date)};
    final expenseDays = {for (final t in expenses) _day(t.date)};
    final streak = _longestStreak(activeDays);
    final noSpend = _noSpendDays(activeDays, expenseDays);
    final lowerMonths = _monthsBelowPrevious(expenses, current);

    Achievement goal(
      String id,
      String title,
      String description,
      int value,
      int target,
    ) => Achievement(
      id: id,
      title: title,
      description: description,
      unlocked: value >= target,
      progress: (value / target).clamp(0.0, 1.0),
    );

    return [
      goal(
        'first',
        'First entry',
        'Record your first transaction',
        live.length,
        1,
      ),
      goal(
        'streak7',
        'One-week streak',
        'Record something 7 days in a row',
        streak,
        7,
      ),
      goal(
        'streak30',
        'Habit formed',
        'Record something 30 days in a row',
        streak,
        30,
      ),
      goal('txn100', '100 tracked', 'Track 100 transactions', live.length, 100),
      goal(
        'nospend',
        'No-spend day',
        'A tracked day with zero expenses',
        noSpend,
        1,
      ),
      goal(
        'nospend10',
        'Ten quiet days',
        '10 tracked days with zero expenses',
        noSpend,
        10,
      ),
      goal(
        'lower1',
        'Spent less',
        'Finish a month below the month before',
        lowerMonths,
        1,
      ),
      goal(
        'lower3',
        'Three better months',
        'Three months below the month before',
        lowerMonths,
        3,
      ),
    ];
  }

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  static int _longestStreak(Set<DateTime> days) {
    var best = 0;
    for (final d in days) {
      if (days.contains(d.subtract(const Duration(days: 1)))) continue;
      var length = 1;
      var next = DateTime(d.year, d.month, d.day + 1);
      while (days.contains(next)) {
        length++;
        next = DateTime(next.year, next.month, next.day + 1);
      }
      if (length > best) best = length;
    }
    return best;
  }

  /// Days with some record (an income, a transfer, a balance check) but no
  /// expense. A day with nothing recorded is not counted: it may just be
  /// untracked.
  static int _noSpendDays(Set<DateTime> active, Set<DateTime> expenseDays) =>
      active.difference(expenseDays).length;

  /// Completed months whose expenses were lower than the month before, with
  /// both months having expenses recorded.
  static int _monthsBelowPrevious(List<Transaction> expenses, DateTime now) {
    final totals = <int, double>{};
    for (final t in expenses) {
      final key = t.date.year * 12 + t.date.month - 1;
      totals[key] = (totals[key] ?? 0) + t.amount;
    }
    final thisMonth = now.year * 12 + now.month - 1;
    var count = 0;
    for (final e in totals.entries) {
      if (e.key >= thisMonth) continue;
      final before = totals[e.key - 1];
      if (before != null && e.value < before) count++;
    }
    return count;
  }
}
