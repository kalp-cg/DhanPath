import 'package:intl/intl.dart';

import '../models/recurring_bill.dart';
import 'notification_content.dart';
import 'notification_service.dart';

/// One reminder Android should deliver at [when], whether or not DhanPath is
/// opened before then.
class PlannedReminder {
  final int id;
  final DateTime when;
  final String title;
  final String body;
  final String payload;
  final bool canMarkPaid;

  const PlannedReminder({
    required this.id,
    required this.when,
    required this.title,
    required this.body,
    required this.payload,
    this.canMarkPaid = false,
  });

  String get signature => '$id|${when.toIso8601String()}|$title|$body|$payload';
}

/// Today's recorded spending, for the evening recap.
class DayRecap {
  final double spent;
  final int payments;
  final int uncategorized;

  const DayRecap({
    required this.spent,
    required this.payments,
    required this.uncategorized,
  });
}

/// Decides what to remind about and when. Pure, so the rules are testable.
class ReminderPlanner {
  static const _idDaily = 3010; // + days ahead
  static const _idWeekly = 3030; // + weeks ahead
  static const _idBill = 2000000; // + bill id * 2 + occurrence
  static const _idEmi = 3000000; // + emi id * 2 + occurrence

  /// How far ahead evening reminders are placed. Every app open and every
  /// recorded payment extends this; after that long with neither, they stop.
  static const dailyHorizonDays = 14;
  static const dueHour = 9;
  static const weeklyCount = 4;
  static const weeklyHour = 10;

  /// Evening reminders. Today's carries the real total when something was
  /// recorded; later days cannot know theirs, so they only ask.
  static List<PlannedReminder> daily({
    required DateTime now,
    required int hour,
    required int minute,
    required DayRecap today,
  }) {
    final plan = <PlannedReminder>[];
    for (var ahead = 0; ahead < dailyHorizonDays; ahead++) {
      final when = DateTime(now.year, now.month, now.day + ahead, hour, minute);
      if (!when.isAfter(now)) continue;
      final (title, body) = ahead == 0 && today.payments > 0
          ? _recap(today)
          : _prompt(ahead, when);
      plan.add(
        PlannedReminder(
          id: _idDaily + ahead,
          when: when,
          title: title,
          body: body,
          payload: ahead == 0 && today.payments > 0
              ? NotificationRoutes.transactions
              : NotificationRoutes.voice,
        ),
      );
    }
    return plan;
  }

  static (String, String) _recap(DayRecap d) {
    final count = '${d.payments} ${d.payments == 1 ? 'payment' : 'payments'}';
    final sort = d.uncategorized > 0
        ? ', ${d.uncategorized} without a category'
        : '';
    return (
      '${_inr(d.spent)} spent today',
      '$count$sort. Paid anything in cash? Add it now.',
    );
  }

  static (String, String) _prompt(int ahead, DateTime when) {
    // Reaching the third day means nothing was recorded since.
    final c = ahead == 3
        ? NotificationContent.inactivityNudges.first
        : NotificationContent.dailyReminders[when.day %
              NotificationContent.dailyReminders.length];
    return (c['title']!, c['body']!);
  }

  /// The next Sundays at 10 AM, on the phone's own clock.
  static List<PlannedReminder> weekly(DateTime now) {
    final toSunday = DateTime.sunday - now.weekday;
    final plan = <PlannedReminder>[];
    for (var week = 0; plan.length < weeklyCount; week++) {
      final when = DateTime(
        now.year,
        now.month,
        now.day + toSunday + week * 7,
        weeklyHour,
      );
      if (!when.isAfter(now)) continue;
      final c =
          NotificationContent.weeklySummaries[when.day %
              NotificationContent.weeklySummaries.length];
      plan.add(
        PlannedReminder(
          id: _idWeekly + plan.length,
          when: when,
          title: c['title']!,
          body: c['body']!,
          payload: NotificationRoutes.reports,
        ),
      );
    }
    return plan;
  }

  /// The next two unpaid due dates of each active bill: 9 AM the day before,
  /// or 9 AM on the day if that has passed.
  static List<PlannedReminder> bills(List<RecurringBill> bills, DateTime now) {
    return [
      for (final b in bills)
        if (b.isActive && b.id != null)
          ..._due(
            baseId: _idBill + b.id! * 2,
            name: b.name,
            amount: b.amount,
            day: b.dayOfMonth,
            payload: 'recurring_${b.id}',
            now: now,
            paidMonth: b.lastPaid,
          ),
    ];
  }

  /// Rows of the `emis` table. `start_date` holds the day of the month.
  static List<PlannedReminder> emis(
    List<Map<String, Object?>> rows,
    DateTime now,
  ) {
    final plan = <PlannedReminder>[];
    for (final r in rows) {
      final id = (r['id'] as num?)?.toInt();
      final start = DateTime.tryParse(r['start_date']?.toString() ?? '');
      final left =
          ((r['tenure_months'] as num?)?.toInt() ?? 0) -
          ((r['paid_months'] as num?)?.toInt() ?? 0);
      if (id == null || start == null || left <= 0) continue;
      if ((r['is_active'] as num?)?.toInt() == 0) continue;
      plan.addAll(
        _due(
          baseId: _idEmi + id * 2,
          name: '${r['lender_name']} EMI',
          amount: (r['emi_amount'] as num?)?.toDouble() ?? 0,
          day: start.day,
          payload: 'emi_$id',
          now: now,
          count: left < 2 ? left : 2,
        ),
      );
    }
    return plan;
  }

  static List<PlannedReminder> _due({
    required int baseId,
    required String name,
    required double amount,
    required int day,
    required String payload,
    required DateTime now,
    DateTime? paidMonth,
    int count = 2,
  }) {
    final plan = <PlannedReminder>[];
    for (var m = 0; m <= count && plan.length < count; m++) {
      if (paidMonth != null &&
          paidMonth.year == now.year &&
          paidMonth.month == now.month &&
          m == 0) {
        continue;
      }
      // The 31st falls on the last day of a shorter month.
      final lastDay = DateTime(now.year, now.month + m + 1, 0).day;
      final due = DateTime(
        now.year,
        now.month + m,
        day > lastDay ? lastDay : day,
        dueHour,
      );
      final dayBefore = DateTime(due.year, due.month, due.day - 1, dueHour);
      final early = dayBefore.isAfter(now);
      final when = early ? dayBefore : due;
      if (!when.isAfter(now)) continue;
      plan.add(
        PlannedReminder(
          id: baseId + plan.length,
          when: when,
          title: '$name due ${early ? 'tomorrow' : 'today'}',
          body: '${_inr(amount)}, due ${DateFormat('EEE d MMM').format(due)}.',
          payload: payload,
          canMarkPaid: true,
        ),
      );
    }
    return plan;
  }

  static String _inr(double v) => NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 0,
  ).format(v);
}
