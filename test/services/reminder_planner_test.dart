import 'package:dhanpath/models/recurring_bill.dart';
import 'package:dhanpath/services/reminder_planner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const nothing = DayRecap(spent: 0, payments: 0, uncategorized: 0);

  RecurringBill bill(int day, {DateTime? lastPaid, bool active = true}) =>
      RecurringBill(
        id: 7,
        name: 'Netflix',
        amount: 64900,
        category: 'Entertainment',
        dayOfMonth: day,
        lastPaid: lastPaid,
        isActive: active,
      );

  group('daily', () {
    List<PlannedReminder> plan(DateTime now, [DayRecap today = nothing]) =>
        ReminderPlanner.daily(now: now, hour: 20, minute: 0, today: today);

    test("today's recap states what was recorded", () {
      final r = plan(
        DateTime(2026, 12, 13, 18),
        const DayRecap(spent: 1640, payments: 3, uncategorized: 1),
      ).first;
      expect(r.when, DateTime(2026, 12, 13, 20));
      expect(r.title, '₹1,640 spent today');
      expect(r.body, startsWith('3 payments, 1 without a category.'));
    });

    test('a day with nothing recorded claims no figure', () {
      for (final r in plan(DateTime(2026, 12, 13, 18))) {
        expect('${r.title} ${r.body}', isNot(contains('₹')));
      }
    });

    test('after 8 PM the first one is tomorrow, without today\'s total', () {
      final r = plan(
        DateTime(2026, 12, 13, 21),
        const DayRecap(spent: 500, payments: 1, uncategorized: 0),
      );
      expect(r.first.when, DateTime(2026, 12, 14, 20));
      expect(r.any((x) => x.title.contains('₹')), isFalse);
    });

    test('one per evening with distinct ids', () {
      final r = plan(DateTime(2026, 12, 13, 18));
      expect(r, hasLength(ReminderPlanner.dailyHorizonDays));
      expect(r.map((x) => x.id).toSet(), hasLength(r.length));
    });
  });

  group('weekly', () {
    test('the next four Sundays at 10 AM', () {
      // 14 Dec 2026 is a Monday.
      final r = ReminderPlanner.weekly(DateTime(2026, 12, 14, 18));
      expect(r.map((x) => x.when), [
        DateTime(2026, 12, 20, 10),
        DateTime(2026, 12, 27, 10),
        DateTime(2027, 1, 3, 10),
        DateTime(2027, 1, 10, 10),
      ]);
      expect(r.map((x) => x.id).toSet(), hasLength(4));
    });

    test('on Sunday: today before 10 AM, otherwise next week', () {
      final early = ReminderPlanner.weekly(DateTime(2026, 12, 20, 9));
      final late = ReminderPlanner.weekly(DateTime(2026, 12, 20, 11));
      expect(early.first.when, DateTime(2026, 12, 20, 10));
      expect(late.first.when, DateTime(2026, 12, 27, 10));
    });
  });

  group('bills', () {
    List<PlannedReminder> plan(RecurringBill b, DateTime now) =>
        ReminderPlanner.bills([b], now);

    test('9 AM the day before, this month and next', () {
      final r = plan(bill(20), DateTime(2026, 12, 13, 18));
      expect(r.map((x) => x.when), [
        DateTime(2026, 12, 19, 9),
        DateTime(2027, 1, 19, 9),
      ]);
      expect(r.first.title, 'Netflix due tomorrow');
      expect(r.first.body, '₹64,900, due Sun 20 Dec.');
    });

    test('on the day itself if the day before has passed', () {
      final r = plan(bill(14), DateTime(2026, 12, 13, 18)).first;
      expect(r.when, DateTime(2026, 12, 14, 9));
      expect(r.title, 'Netflix due today');
    });

    test('paid this month skips to the next', () {
      final r = plan(
        bill(20, lastPaid: DateTime(2026, 12, 2)),
        DateTime(2026, 12, 13, 18),
      );
      expect(r.first.when, DateTime(2027, 1, 19, 9));
    });

    test('the 31st falls on the last day of a shorter month', () {
      final r = plan(bill(31), DateTime(2027, 2, 10));
      expect(r.first.when, DateTime(2027, 2, 27, 9));
      expect(r.first.body, contains('28 Feb'));
    });

    test('due on the 1st is announced on the last day of the month', () {
      expect(
        plan(bill(1), DateTime(2026, 12, 13)).first.when,
        DateTime(2026, 12, 31, 9),
      );
    });

    test('an inactive bill is silent', () {
      expect(plan(bill(20, active: false), DateTime(2026, 12, 13)), isEmpty);
    });
  });

  test('a loan with one EMI left is announced once, a finished one never', () {
    Map<String, Object?> emi(int id, int paid) => {
      'id': id,
      'lender_name': 'HDFC',
      'emi_amount': 2500.0,
      'start_date': '2026-01-20T00:00:00.000',
      'tenure_months': 12,
      'paid_months': paid,
      'is_active': 1,
    };
    final r = ReminderPlanner.emis([
      emi(1, 11),
      emi(2, 12),
    ], DateTime(2026, 12, 13));
    expect(r.single.payload, 'emi_1');
    expect(r.single.when, DateTime(2026, 12, 19, 9));
  });
}
