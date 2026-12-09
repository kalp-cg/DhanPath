import 'package:flutter_test/flutter_test.dart';
import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/services/daily_audit_engine.dart';
import 'package:dhanpath/services/spending_insights_engine.dart';

Transaction _exp(
  double amount,
  DateTime date, {
  String merchant = 'Shop',
  String category = 'Shopping',
  bool recurring = false,
  bool deleted = false,
}) => Transaction(
  amount: amount,
  merchantName: merchant,
  category: category,
  type: TransactionType.expense,
  date: date,
  isRecurring: recurring,
  isDeleted: deleted,
);

void main() {
  final now = DateTime(2026, 12, 15, 20);

  test('no data gives no insights', () {
    expect(SpendingInsightsEngine.build([], symbol: '₹', now: now), isEmpty);
  });

  test('win: category down vs same days last month', () {
    final txns = [
      _exp(3000, DateTime(2026, 11, 5)),
      _exp(1000, DateTime(2026, 11, 28)), // after the cutoff day: ignored
      _exp(800, DateTime(2026, 12, 4)),
    ];
    final w = SpendingInsightsEngine.win(txns, symbol: '₹', now: now)!;
    expect(w.title, 'Shopping is down 73%');
    expect(w.body, contains('₹2,200 less'));
  });

  test('win: catch-all categories are never a win', () {
    final txns = [
      _exp(3000, DateTime(2026, 11, 5), category: 'Uncategorized'),
      _exp(3000, DateTime(2026, 11, 5), category: 'Others'),
    ];
    expect(SpendingInsightsEngine.win(txns, symbol: '₹', now: now), isNull);
  });

  test('win: small drops are not reported', () {
    final txns = [
      _exp(1000, DateTime(2026, 11, 5)),
      _exp(700, DateTime(2026, 12, 4)),
    ];
    expect(SpendingInsightsEngine.win(txns, symbol: '₹', now: now), isNull);
  });

  test('habit: frequent small spends shown as a yearly figure', () {
    final txns = [
      for (var i = 0; i < 6; i++)
        _exp(250, DateTime(2026, 12, 1 + i * 2), merchant: 'Swiggy'),
      _exp(120, DateTime(2026, 12, 2), merchant: 'Chai'),
    ];
    final h = SpendingInsightsEngine.habit(txns, symbol: '₹', now: now)!;
    expect(h.title, 'Swiggy: 6 times in 30 days');
    expect(h.body, contains('₹1,500'));
    expect(h.body, contains('₹18,250 a year'));
  });

  test('habit: recurring and fewer than 4 payments are ignored', () {
    final txns = [
      for (var i = 0; i < 5; i++)
        _exp(
          199,
          DateTime(2026, 12, 1 + i),
          merchant: 'Netflix',
          recurring: true,
        ),
      for (var i = 0; i < 3; i++)
        _exp(100, DateTime(2026, 12, 1 + i), merchant: 'Chai'),
    ];
    expect(SpendingInsightsEngine.habit(txns, symbol: '₹', now: now), isNull);
  });

  test('forecast: extrapolates variable spend, counts recurring once', () {
    final txns = [
      for (var d = 1; d <= 15; d += 3) _exp(300, DateTime(2026, 12, d)),
      _exp(10000, DateTime(2026, 12, 1), category: 'Rent', recurring: true),
    ];
    // spent 11500, variable 1500 -> 100/day * 16 days left = 1600
    final f = SpendingInsightsEngine.forecast(txns, symbol: '₹', now: now)!;
    expect(f.title, 'Month-end estimate: ₹13,100');
  });

  test('forecast: too early in the month is skipped', () {
    final early = DateTime(2026, 12, 3);
    final txns = [for (var i = 0; i < 6; i++) _exp(100, DateTime(2026, 12, 1))];
    expect(
      SpendingInsightsEngine.forecast(txns, symbol: '₹', now: early),
      isNull,
    );
  });

  test('weekday: a clearly heavier day is named', () {
    final today = DateTime(2026, 12, 15); // Tuesday
    final txns = <Transaction>[];
    for (var i = 1; i <= 56; i++) {
      final d = today.subtract(Duration(days: i));
      txns.add(_exp(d.weekday == DateTime.saturday ? 1200 : 300, d));
    }
    final w = SpendingInsightsEngine.weekday(txns, symbol: '₹', now: now)!;
    expect(w.title, 'Saturdays cost you the most');
  });

  test('deleted transactions never count', () {
    final txns = [
      for (var i = 0; i < 6; i++)
        _exp(250, DateTime(2026, 12, 1 + i), merchant: 'Swiggy', deleted: true),
    ];
    expect(SpendingInsightsEngine.build(txns, symbol: '₹', now: now), isEmpty);
  });

  test('advisor answers save and forecast questions', () {
    final txns = [
      for (var i = 0; i < 6; i++)
        _exp(250, DateTime(2026, 12, 1 + i * 2), merchant: 'Swiggy'),
    ];
    String ask(String q) => DailyAuditEngine.answerQuery(
      q,
      transactions: txns,
      currentMonthExpenses: 1500,
      lastMonthExpenses: 0,
      dailyBudgetLeft: null,
      symbol: '₹',
      now: now,
    );
    expect(ask('Where can I save?'), contains('Swiggy: 6 times'));
    expect(ask('Forecast month end'), contains('month ends near'));
    expect(
      DailyAuditEngine.answerQuery(
        'any habits?',
        transactions: const [],
        currentMonthExpenses: 0,
        lastMonthExpenses: 0,
        dailyBudgetLeft: null,
        symbol: '₹',
        now: now,
      ),
      startsWith('Not enough history'),
    );
  });
}
