import 'package:flutter_test/flutter_test.dart';
import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/services/achievements_service.dart';

Transaction _t(
  double amount,
  DateTime date, {
  TransactionType type = TransactionType.expense,
  bool deleted = false,
}) => Transaction(
  amount: amount,
  merchantName: 'Shop',
  category: 'Shopping',
  type: type,
  date: date,
  isDeleted: deleted,
);

Achievement _get(List<Achievement> all, String id) =>
    all.firstWhere((a) => a.id == id);

void main() {
  final now = DateTime(2026, 12, 9);

  test('nothing recorded unlocks nothing', () {
    final all = AchievementsService.compute([], now: now);
    expect(all.where((a) => a.unlocked), isEmpty);
    expect(_get(all, 'streak7').progress, 0);
  });

  test('a 7-day streak unlocks the week badge, not the month one', () {
    final txns = [
      for (var i = 0; i < 7; i++) _t(100, DateTime(2026, 12, 1 + i, 10)),
    ];
    final all = AchievementsService.compute(txns, now: now);
    expect(_get(all, 'first').unlocked, isTrue);
    expect(_get(all, 'streak7').unlocked, isTrue);
    expect(_get(all, 'streak30').unlocked, isFalse);
    expect(_get(all, 'streak30').progress, closeTo(7 / 30, 0.001));
  });

  test('no-spend day needs a recorded day without expenses', () {
    final txns = [
      _t(50000, DateTime(2026, 12, 1), type: TransactionType.income),
      _t(100, DateTime(2026, 12, 2)),
    ];
    final all = AchievementsService.compute(txns, now: now);
    expect(_get(all, 'nospend').unlocked, isTrue);
  });

  test('spent less counts completed months only', () {
    final txns = [
      _t(9000, DateTime(2026, 10, 5)),
      _t(7000, DateTime(2026, 11, 5)), // Nov < Oct: counts
      _t(100, DateTime(2026, 12, 5)), // current month: not counted
    ];
    final all = AchievementsService.compute(txns, now: now);
    expect(_get(all, 'lower1').unlocked, isTrue);
    expect(_get(all, 'lower3').progress, closeTo(1 / 3, 0.001));
  });

  test('deleted records are ignored', () {
    final txns = [_t(100, DateTime(2026, 12, 1), deleted: true)];
    final all = AchievementsService.compute(txns, now: now);
    expect(_get(all, 'first').unlocked, isFalse);
  });
}
