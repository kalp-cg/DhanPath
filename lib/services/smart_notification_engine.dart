import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
import '../core/categories.dart';
import '../models/recurring_bill.dart';
import 'budget_service.dart';
import 'notification_service.dart';
import 'reminder_planner.dart';
import 'database_helper.dart';
import 'subscription_spotter_service.dart';

/// -------------------------------------------------------------------
/// SmartNotificationEngine
///
/// Runs a set of heuristic checks against the user's transaction data
/// and fires contextual, useful notifications.  Should be called once
/// per app-open (and after each new transaction is added).
///
/// ── TRIGGER ALGORITHM ──
///
///  1. NEW TRANSACTION ALERT
///     → Immediately after an SMS is parsed into a transaction.
///     → Shows: amount, merchant, category, bank.
///
///  2. LARGE EXPENSE ALERT
///     → If a single expense > user-configured threshold (default ₹5000).
///
///  3. BUDGET THRESHOLD ALERT
///     → After an expense takes a category past 80 % or 100 % of its budget.
///     → Each level is announced once per category per month.
///
///  4. DAILY RECAP (scheduled, 8 PM by default)
///     → Today's recorded total, or a prompt to add cash spends.
///
///  5. WEEKLY SUMMARY (scheduled)
///     → Every Sunday 10 AM.
///
///  6. SPENDING STREAK
///     → 3 / 7 / 14 / 30 consecutive days of logging → congratulations.
///
///  7. UNUSUAL SPENDING (spike detection)
///     → If today's total is > 2× daily average of last 30 days.
///
///  8. RECURRING PAYMENT REMINDER
///     → If a known recurring merchant is due in the next 2 days.
///     → Bills and EMIs the user added are scheduled: 9 AM the day before.
///
///  9. NO-SPEND DAY CELEBRATION
///     → If the user had zero expenses yesterday → positive reinforcement.
///
/// Each trigger has its own SharedPreferences guard to avoid spam.
/// -------------------------------------------------------------------
class SmartNotificationEngine {
  final _notif = NotificationService();
  final _db = DatabaseHelper.instance;

  /// Run all smart checks.  Call from main.dart on app start
  /// and after every new transaction.
  Future<void> runAllChecks() async {
    try {
      // Sequential, most important first: insights share a small daily cap,
      // and parallel checks would race on it.
      await _checkUnusualSpending();
      await _checkRecurringReminder();
      await _checkSubscriptionPriceHikes();
      await _checkUnsettledSplitBills();
      await _checkStreak();
      await _checkNoSpendDay();
    } catch (e) {
      debugPrint('SmartNotificationEngine error: $e');
    }
  }

  // ── 1. New transaction alert (called explicitly by SMS handler) ──
  Future<void> onNewTransaction({
    required double amount,
    required String merchant,
    required String type,
    required String category,
    String? bankName,
    int? transactionId,
  }) async {
    // Show immediate notification
    await _notif.showTransactionNotification(
      amount: amount,
      merchant: merchant,
      type: type,
      category: category,
      bankName: bankName,
      transactionId: transactionId,
    );

    // Check if this is a large expense
    final prefs = await SharedPreferences.getInstance();
    final threshold = prefs.getDouble('large_expense_threshold') ?? 5000.0;
    if (type == 'expense' && amount >= threshold) {
      await _notif.showLargeExpenseAlert(
        amount: amount,
        merchant: merchant,
        threshold: threshold,
      );
    }

    if (type == 'expense') {
      try {
        await BudgetService().checkBudgetAlerts(
          DateFormat('yyyy-MM').format(DateTime.now()),
        );
      } catch (e) {
        debugPrint('Budget check error: $e');
      }
    }

    // Re-run smart checks after each new transaction
    await runAllChecks();
    try {
      await syncScheduledReminders();
    } catch (e) {
      debugPrint('Reminder scheduling error: $e');
    }
  }

  // ── 7. UNUSUAL SPENDING (spike detection) ──
  Future<void> _checkUnusualSpending() async {
    final prefs = await SharedPreferences.getInstance();
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());

    // Only check once per day
    if (prefs.getString('_spike_check_date') == today) return;

    final db = await _db.database;

    // Get today's total spending
    final todayResult = await db.rawQuery('''
      SELECT COALESCE(SUM(amount), 0) as total FROM transactions
      WHERE type = 'expense' AND is_deleted = 0
        AND date(date) = date('now', 'localtime')
    ''');
    final todayTotal = (todayResult.first['total'] as num?)?.toDouble() ?? 0;

    if (todayTotal == 0) return;

    // Get average daily spending for last 30 days
    final avgResult = await db.rawQuery('''
      SELECT COALESCE(AVG(daily_total), 0) as avg_daily FROM (
        SELECT SUM(amount) as daily_total FROM transactions
        WHERE type = 'expense' AND is_deleted = 0
          AND date >= date('now', 'localtime', '-30 days')
          AND date < date('now', 'localtime')
        GROUP BY date(date)
      )
    ''');
    final avgDaily = (avgResult.first['avg_daily'] as num?)?.toDouble() ?? 0;

    // If today > 2× average → spike alert
    if (avgDaily > 0 && todayTotal > avgDaily * 2) {
      final sent = await _notif.showSmartTip(
        title: 'Spending is high today',
        body:
            '₹${todayTotal.toStringAsFixed(0)} spent today, ${(todayTotal / avgDaily).toStringAsFixed(1)}x your 30-day daily average of ₹${avgDaily.toStringAsFixed(0)}.',
        payload: NotificationRoutes.transactions,
      );
      if (sent) await prefs.setString('_spike_check_date', today);
    }
  }

  // ── 6. STREAK ──
  Future<void> _checkStreak() async {
    final prefs = await SharedPreferences.getInstance();
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    if (prefs.getString('_streak_check_date') == today) return;

    final db = await _db.database;

    // Single query: get all distinct days with transactions in last 365 days
    final result = await db.rawQuery('''
      SELECT DISTINCT date(date) as txn_date FROM transactions
      WHERE is_deleted = 0 AND date >= date('now', 'localtime', '-365 days')
      ORDER BY txn_date DESC
    ''');

    final activeDays = result
        .map((r) => r['txn_date'] as String?)
        .where((d) => d != null)
        .toSet();

    // Count consecutive days backwards from today
    int streak = 0;
    var checkDate = DateTime.now();
    for (int i = 0; i < 365; i++) {
      final dateStr = DateFormat('yyyy-MM-dd').format(checkDate);
      if (activeDays.contains(dateStr)) {
        streak++;
        checkDate = checkDate.subtract(const Duration(days: 1));
      } else {
        break;
      }
    }

    // Notify on milestone streaks
    const milestones = [3, 7, 14, 30, 60, 100, 365];
    if (milestones.contains(streak)) {
      final lastNotifiedStreak = prefs.getInt('_last_streak_notified') ?? 0;
      if (streak > lastNotifiedStreak) {
        if (await _notif.showStreakNotification(days: streak)) {
          await prefs.setInt('_last_streak_notified', streak);
        }
      }
    }

    await prefs.setString('_streak_check_date', today);
  }

  // ── 9. NO-SPEND DAY CELEBRATION ──
  Future<void> _checkNoSpendDay() async {
    final prefs = await SharedPreferences.getInstance();
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    if (prefs.getString('_nospend_check_date') == today) return;

    final db = await _db.database;

    // Check if yesterday had zero expenses
    final result = await db.rawQuery('''
      SELECT COUNT(*) as cnt FROM transactions
      WHERE type = 'expense' AND is_deleted = 0
        AND date(date) = date('now', 'localtime', '-1 day')
    ''');
    final count = (result.first['cnt'] as num?)?.toInt() ?? 0;

    if (count == 0) {
      // Only claim "no expenses" for someone who records expenses most days;
      // otherwise an empty yesterday just means nothing was captured.
      final active = await db.rawQuery('''
        SELECT COUNT(DISTINCT date(date)) as days FROM transactions
        WHERE type = 'expense' AND is_deleted = 0
          AND date(date) BETWEEN date('now', 'localtime', '-8 days')
                             AND date('now', 'localtime', '-2 days')
      ''');
      final activeDays = (active.first['days'] as num?)?.toInt() ?? 0;

      if (activeDays >= 5) {
        final sent = await _notif.showSmartTip(
          title: 'No expenses recorded yesterday',
          body:
              'Nothing was spent yesterday as per your ledger. If you paid in cash, add it now.',
          payload: NotificationRoutes.voice,
        );
        if (!sent) return;
      }
    }

    await prefs.setString('_nospend_check_date', today);
  }

  // ── 8. RECURRING PAYMENT REMINDER ──
  Future<void> _checkRecurringReminder() async {
    final prefs = await SharedPreferences.getInstance();
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    if (prefs.getString('_recurring_check_date') == today) return;

    final db = await _db.database;

    // Find merchants that appear in the same day-of-month range (±2 days)
    // across at least 2 months
    final now = DateTime.now();
    final dayOfMonth = now.day;
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    // Window of the next 3 days, wrapping into next month (e.g. 30, 31, 1).
    final days = [
      for (var i = 0; i <= 2; i++) (dayOfMonth - 1 + i) % daysInMonth + 1,
    ];

    final result = await db.rawQuery('''
      SELECT merchant_name, AVG(amount) as avg_amount, COUNT(*) as cnt
      FROM transactions
      WHERE type = 'expense' AND is_deleted = 0 AND is_recurring = 1
        AND CAST(strftime('%d', date) AS INTEGER) IN (?, ?, ?)
      GROUP BY merchant_name
      HAVING cnt >= 2
    ''', days);

    for (var row in result) {
      final merchant = row['merchant_name'] as String;
      final avgAmount = (row['avg_amount'] as num).toDouble();

      // Check if we already notified for this merchant this month
      final key =
          '_recurring_${merchant}_${DateFormat('yyyy-MM').format(DateTime.now())}';
      if (prefs.getBool(key) == true) continue;

      final sent = await _notif.showSmartTip(
        title: 'Upcoming payment: $merchant',
        body:
            'You usually pay about ₹${avgAmount.toStringAsFixed(0)} to $merchant around this date.',
        payload: NotificationRoutes.recurring,
      );
      if (!sent) return;

      await prefs.setBool(key, true);
    }

    await prefs.setString('_recurring_check_date', today);
  }

  // ── 13. SUBSCRIPTION PRICE HIKE ──
  /// A repeat charge that just went up. Each merchant and new price is
  /// announced once, within a week of the charge.
  Future<void> _checkSubscriptionPriceHikes() async {
    final prefs = await SharedPreferences.getInstance();
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    if (prefs.getString('_price_hike_check_date') == today) return;

    final subs = await SubscriptionSpotterService().spotSubscriptions();
    final recent = DateTime.now().subtract(const Duration(days: 7));
    for (final sub in subs) {
      if (!sub.hasPriceHike || sub.lastChargedDate.isBefore(recent)) continue;
      final key =
          '_price_hike_${SubscriptionSpotterService.normalizeMerchantKey(sub.merchantName)}_${sub.latestAmount.toStringAsFixed(0)}';
      if (prefs.getBool(key) == true) continue;

      final sent = await _notif.showSmartTip(
        title: '${sub.merchantName} now costs more',
        body:
            '₹${sub.previousAmount!.toStringAsFixed(0)} → ₹${sub.latestAmount.toStringAsFixed(0)} '
            '(${sub.cadenceLabel.toLowerCase()}). That is ₹${(sub.priceDelta! * _chargesPerYear(sub.cadence)).toStringAsFixed(0)} more a year.',
        payload: NotificationRoutes.recurring,
      );
      if (!sent) return;
      await prefs.setBool(key, true);
    }
    await prefs.setString('_price_hike_check_date', today);
  }

  static int _chargesPerYear(SubscriptionCadence c) => switch (c) {
    SubscriptionCadence.weekly => 52,
    SubscriptionCadence.monthly => 12,
    SubscriptionCadence.quarterly => 4,
    SubscriptionCadence.annual => 1,
  };

  // ── 12. UNSETTLED SPLIT BILLS ──
  Future<void> _checkUnsettledSplitBills() async {
    final prefs = await SharedPreferences.getInstance();
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());

    // Only remind once a week for split bills to avoid nagging
    if (prefs.getString('_split_bills_check_date') == today) return;
    if (DateTime.now().weekday != DateTime.friday) return;

    final db = await _db.database;
    final result = await db.rawQuery('''
      SELECT COUNT(*) as cnt, SUM(sb.total_amount) as total
      FROM split_bills sb
      WHERE sb.status != 'settled'
        AND (sb.transaction_id IS NULL OR EXISTS (
          SELECT 1 FROM transactions t
          WHERE t.id = sb.transaction_id AND t.is_deleted = 0
        ))
    ''');

    final count = (result.first['cnt'] as num?)?.toInt() ?? 0;
    if (count > 0) {
      final total = (result.first['total'] as num?)?.toDouble() ?? 0.0;
      final sent = await _notif.showSmartTip(
        title: '$count split ${count == 1 ? 'bill' : 'bills'} unsettled',
        body: '₹${total.toStringAsFixed(0)} across unsettled split bills.',
        payload: NotificationRoutes.splits,
      );
      if (!sent) return;
    }
    await prefs.setString('_split_bills_check_date', today);
  }

  // ── Scheduled reminders ──

  /// Brings Android's alarms in line with the ledger and the settings. Called
  /// on app start, after each recorded payment and when the app is left.
  Future<void> syncScheduledReminders({bool force = false}) async {
    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool('notifications_enabled') ?? true)) return;
    final now = DateTime.now();

    final plan = <PlannedReminder>[
      if (prefs.getBool('notify_daily_reminder') ?? true)
        ...ReminderPlanner.daily(
          now: now,
          hour: prefs.getInt('daily_reminder_hour') ?? 20,
          minute: prefs.getInt('daily_reminder_minute') ?? 0,
          today: await _todayRecap(),
        ),
      if (prefs.getBool('notify_weekly_summary') ?? true)
        ...ReminderPlanner.weekly(now),
    ];
    if (prefs.getBool('notify_bills') ?? true) {
      final bills = await _db.getAllRecurringBills();
      plan.addAll(
        ReminderPlanner.bills(bills.map(RecurringBill.fromMap).toList(), now),
      );
      final db = await _db.database;
      plan.addAll(ReminderPlanner.emis(await db.query('emis'), now));
    }
    await _notif.syncReminders(plan, force: force);
  }

  Future<DayRecap> _todayRecap() async {
    final db = await _db.database;
    // Same rows as "today" on Home (SmartLedgerService.countsInAnalytics).
    final row = (await db.rawQuery(
      """
      SELECT COALESCE(SUM(amount), 0) AS spent, COUNT(*) AS payments,
        COALESCE(SUM(CASE WHEN category = ? THEN 1 ELSE 0 END), 0) AS unsorted
      FROM transactions
      WHERE type = 'expense' AND is_deleted = 0
        AND COALESCE(excluded_from_analytics, 0) = 0
        AND transfer_pair_id IS NULL
        AND date(date) = date('now', 'localtime')
      """,
      [Categories.uncategorized],
    )).first;
    return DayRecap(
      spent: (row['spent'] as num).toDouble(),
      payments: (row['payments'] as num).toInt(),
      uncategorized: (row['unsorted'] as num).toInt(),
    );
  }
}
