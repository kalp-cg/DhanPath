import '../core/categories.dart';
import '../models/transaction_model.dart';
import 'smart_ledger_service.dart';

enum InsightKind { win, habit, forecast, weekday }

class SpendingInsight {
  final InsightKind kind;
  final String title;
  final String body;

  const SpendingInsight(this.kind, this.title, this.body);
}

/// Rule-based, on-device spending insights framed the way people act on
/// money information: a win is shown before a warning, small repeat spends
/// are shown as a yearly figure (a ₹120 habit reads as ₹40,000 a year), and
/// patterns name a specific day or merchant instead of a vague total.
///
/// Every insight needs enough real data behind it; if there is not enough,
/// that insight is left out rather than guessed.
class SpendingInsightsEngine {
  static const _weekdays = [
    'Mondays',
    'Tuesdays',
    'Wednesdays',
    'Thursdays',
    'Fridays',
    'Saturdays',
    'Sundays',
  ];

  /// All insights that the data supports, win first, then habit, forecast,
  /// weekday.
  static List<SpendingInsight> build(
    List<Transaction> transactions, {
    required String symbol,
    DateTime? now,
  }) {
    final current = now ?? DateTime.now();
    final expenses = transactions
        .where(
          (t) =>
              SmartLedgerService.countsInAnalytics(t) &&
              t.type == TransactionType.expense,
        )
        .toList();
    return [
      ?win(expenses, symbol: symbol, now: current),
      ?habit(expenses, symbol: symbol, now: current),
      ?forecast(expenses, symbol: symbol, now: current),
      ?weekday(expenses, symbol: symbol, now: current),
    ];
  }

  /// Category that fell the most compared with the same days of last month.
  static SpendingInsight? win(
    List<Transaction> expenses, {
    required String symbol,
    required DateTime now,
  }) {
    final lastMonthStart = DateTime(now.year, now.month - 1, 1);
    final lastMonthDays = DateTime(now.year, now.month, 0).day;
    final lastMonthCutoff = DateTime(
      lastMonthStart.year,
      lastMonthStart.month,
      now.day > lastMonthDays ? lastMonthDays : now.day,
      23,
      59,
      59,
    );

    final thisMonth = <String, double>{};
    final lastMonth = <String, double>{};
    for (final t in expenses) {
      if (t.date.year == now.year &&
          t.date.month == now.month &&
          !t.date.isAfter(now)) {
        thisMonth[t.category] = (thisMonth[t.category] ?? 0) + t.amount;
      } else if (t.date.year == lastMonthStart.year &&
          t.date.month == lastMonthStart.month &&
          !t.date.isAfter(lastMonthCutoff)) {
        lastMonth[t.category] = (lastMonth[t.category] ?? 0) + t.amount;
      }
    }

    String? best;
    var bestDrop = 0.0;
    lastMonth.forEach((category, before) {
      // A drop in a catch-all bucket is not a habit the user changed.
      final c = Categories.normalize(category);
      if (c == Categories.uncategorized || c == Categories.others) return;
      final drop = before - (thisMonth[category] ?? 0);
      if (drop >= 500 && drop / before >= 0.2 && drop > bestDrop) {
        best = category;
        bestDrop = drop;
      }
    });
    if (best == null) return null;
    final pct = (bestDrop / lastMonth[best]! * 100).round();
    return SpendingInsight(
      InsightKind.win,
      '$best is down $pct%',
      'You spent $symbol${_fmt(bestDrop)} less on $best than in the same '
          'days last month.',
    );
  }

  /// The merchant with the largest total of small, repeated spends in the
  /// last 30 days, shown as a yearly figure.
  static SpendingInsight? habit(
    List<Transaction> expenses, {
    required String symbol,
    required DateTime now,
  }) {
    final from = now.subtract(const Duration(days: 30));
    final totals = <String, double>{};
    final counts = <String, int>{};
    final names = <String, String>{};
    for (final t in expenses) {
      if (t.isRecurring || t.amount >= 1000) continue;
      if (t.date.isBefore(from) || t.date.isAfter(now)) continue;
      final name = t.merchantName.trim();
      final key = name.toLowerCase();
      if (key.isEmpty || key == 'unknown' || key == 'upi') continue;
      totals[key] = (totals[key] ?? 0) + t.amount;
      counts[key] = (counts[key] ?? 0) + 1;
      names[key] = name;
    }

    String? best;
    totals.forEach((key, total) {
      if (counts[key]! >= 4 && (best == null || total > totals[best]!)) {
        best = key;
      }
    });
    if (best == null) return null;
    final total = totals[best]!;
    final yearly = total * 365 / 30;
    return SpendingInsight(
      InsightKind.habit,
      '${names[best]}: ${counts[best]} times in 30 days',
      '$symbol${_fmt(total)} in small payments. At this pace that is about '
          '$symbol${_fmt(yearly)} a year.',
    );
  }

  /// Month-end projection: spending so far plus the daily rate of
  /// non-recurring spends for the days left. Recurring payments are counted
  /// once, not extrapolated.
  static SpendingInsight? forecast(
    List<Transaction> expenses, {
    required String symbol,
    required DateTime now,
  }) {
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    if (now.day < 7 || now.day >= daysInMonth) return null;

    var spent = 0.0;
    var variable = 0.0;
    var count = 0;
    for (final t in expenses) {
      if (t.date.year != now.year ||
          t.date.month != now.month ||
          t.date.isAfter(now)) {
        continue;
      }
      spent += t.amount;
      count++;
      if (!t.isRecurring) variable += t.amount;
    }
    if (count < 5) return null;

    final projected = spent + variable / now.day * (daysInMonth - now.day);
    return SpendingInsight(
      InsightKind.forecast,
      'Month-end estimate: $symbol${_fmt(projected)}',
      '$symbol${_fmt(spent)} spent in ${now.day} days. If the daily pace '
          'holds, the month ends near $symbol${_fmt(projected)}.',
    );
  }

  /// The weekday with clearly higher average spend over the last 8 weeks.
  static SpendingInsight? weekday(
    List<Transaction> expenses, {
    required String symbol,
    required DateTime now,
  }) {
    final today = DateTime(now.year, now.month, now.day);
    final from = today.subtract(const Duration(days: 56));
    final byDay = <DateTime, double>{};
    for (final t in expenses) {
      if (t.isRecurring || t.amount >= 10000) continue;
      final d = DateTime(t.date.year, t.date.month, t.date.day);
      if (d.isBefore(from) || !d.isBefore(today)) continue;
      byDay[d] = (byDay[d] ?? 0) + t.amount;
    }
    // Needs about four weeks of activity before calling a pattern.
    if (byDay.length < 20) return null;

    final sums = List<double>.filled(7, 0);
    for (final e in byDay.entries) {
      sums[e.key.weekday - 1] += e.value;
    }
    // Each weekday occurs 8 times in the 56-day window.
    final averages = sums.map((s) => s / 8).toList();
    var top = 0;
    for (var i = 1; i < 7; i++) {
      if (averages[i] > averages[top]) top = i;
    }
    final others = (sums.reduce((a, b) => a + b) - sums[top]) / (6 * 8);
    if (others <= 0 || averages[top] < others * 1.5) return null;
    return SpendingInsight(
      InsightKind.weekday,
      '${_weekdays[top]} cost you the most',
      'On average $symbol${_fmt(averages[top])} on ${_weekdays[top]} vs '
          '$symbol${_fmt(others)} on other days over the last 8 weeks.',
    );
  }

  static String _fmt(double amount) {
    final digits = amount.round().toString();
    if (digits.length <= 3) return digits;
    // Indian grouping: 1,23,456
    final last3 = digits.substring(digits.length - 3);
    var rest = digits.substring(0, digits.length - 3);
    final parts = <String>[];
    while (rest.length > 2) {
      parts.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) parts.insert(0, rest);
    return '${parts.join(',')},$last3';
  }
}
