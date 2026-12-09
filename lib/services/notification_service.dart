import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;
import 'notification_content.dart';
import 'actionable_notification_handler.dart';

/// Tap targets carried in notification payloads and routed by the main shell.
class NotificationRoutes {
  static const transactions = 'screen:transactions';
  static const budgets = 'screen:budgets';
  static const reports = 'screen:reports';
  static const recurring = 'screen:recurring';
  static const splits = 'screen:splits';
  static const dailyAudit = 'screen:daily_audit';
  static const voice = 'action:voice';
}

/// -------------------------------------------------------------------
/// NotificationService — singleton for all local + scheduled notifications.
///
/// Delivery policy:
///  * Transactions and budget alerts are real-time, high importance.
///  * Reminders are default importance.
///  * Insights (tips, streaks, bill nudges) are low importance, never sent
///    during quiet hours (22:00-08:00) and capped per day so the app never
///    becomes noise.
///  * Scheduling is inexact: SCHEDULE_EXACT_ALARM is denied by default on
///    Android 14+, and a reminder a few minutes late is fine.
/// -------------------------------------------------------------------
class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  bool _isInitialized = false;

  /// Latest tapped payload; the main shell listens and navigates.
  static final ValueNotifier<String?> tappedPayload = ValueNotifier(null);

  // ── Notification ID ranges ──
  static const int _idTransaction = 1000;
  static const int _idBudgetAlert = 2000;
  static const int _idDailyReminder = 3000;
  static const int _idWeeklySummary = 3001;
  static const int _idStreak = 4000;
  static const int _idSmartTip = 5000;
  static const int _idLargeExpense = 6000;

  // ── Channel ids (importance is immutable once created, hence _v3) ──
  static const String channelTransaction = 'transaction_alerts_v3';
  static const String channelBudget = 'budget_alerts_v3';
  static const String channelReminder = 'daily_reminders_v3';
  static const String channelInsights = 'smart_insights_v3';
  static const List<String> _legacyChannels = [
    'transaction_alerts_v2',
    'budget_alerts_v2',
    'daily_reminders_v2',
    'smart_insights_v2',
    'push_alerts_v2',
  ];

  static const int maxInsightsPerDay = 2;
  static const int quietStartHour = 22;
  static const int quietEndHour = 8;
  static const String prefQuietHours = 'notify_quiet_hours';

  // ────────────────────────────────────────────
  //  INIT
  // ────────────────────────────────────────────

  Future<void> initialize() async {
    if (_isInitialized) return;

    const androidInit = AndroidInitializationSettings('@drawable/ic_stat_notify');
    const iosInit = DarwinInitializationSettings();
    const initSettings = InitializationSettings(
      android: androidInit,
      iOS: iosInit,
    );

    await _notifications.initialize(
      initSettings,
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
      onDidReceiveNotificationResponse: _onForegroundResponse,
    );

    await _createChannels();

    // Cold launch from a notification tap.
    try {
      final launch = await _notifications.getNotificationAppLaunchDetails();
      final response = launch?.notificationResponse;
      if ((launch?.didNotificationLaunchApp ?? false) && response != null) {
        _onForegroundResponse(response);
      }
    } catch (e) {
      debugPrint('Notification launch details error: $e');
    }

    _isInitialized = true;
  }

  static void _onForegroundResponse(NotificationResponse response) {
    if (response.actionId != null && response.actionId!.isNotEmpty) {
      notificationTapBackground(response);
      return;
    }
    final payload = response.payload;
    if (payload != null && payload.isNotEmpty) tappedPayload.value = payload;
  }

  Future<void> _createChannels() async {
    final android = _notifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return;

    const channels = [
      AndroidNotificationChannel(
        channelTransaction,
        'Transactions',
        description: 'Debits and credits detected from SMS and UPI apps',
        importance: Importance.high,
      ),
      AndroidNotificationChannel(
        channelBudget,
        'Budget alerts',
        description: 'Budget thresholds and unusually large expenses',
        importance: Importance.high,
      ),
      AndroidNotificationChannel(
        channelReminder,
        'Reminders',
        description: 'Daily logging reminder and weekly summary',
        importance: Importance.defaultImportance,
      ),
      AndroidNotificationChannel(
        channelInsights,
        'Insights',
        description: 'Spending patterns, upcoming bills and EMIs',
        importance: Importance.low,
        playSound: false,
        enableVibration: false,
      ),
    ];

    for (final channel in channels) {
      await android.createNotificationChannel(channel);
    }
    for (final id in _legacyChannels) {
      try {
        await android.deleteNotificationChannel(id);
      } catch (_) {}
    }
  }

  static AndroidNotificationDetails _details(
    String channel, {
    StyleInformation? style,
    List<AndroidNotificationAction>? actions,
  }) {
    final (name, importance, priority) = switch (channel) {
      channelTransaction => ('Transactions', Importance.high, Priority.high),
      channelBudget => ('Budget alerts', Importance.high, Priority.high),
      channelReminder => (
        'Reminders',
        Importance.defaultImportance,
        Priority.defaultPriority,
      ),
      _ => ('Insights', Importance.low, Priority.low),
    };
    return AndroidNotificationDetails(
      channel,
      name,
      importance: importance,
      priority: priority,
      color: const Color(0xFF14532D),
      // Amounts and payees stay hidden on a secure lock screen.
      visibility: NotificationVisibility.private,
      styleInformation: style,
      actions: actions,
      category: channel == channelTransaction
          ? AndroidNotificationCategory.status
          : AndroidNotificationCategory.reminder,
    );
  }

  static NotificationDetails _platform(AndroidNotificationDetails android) =>
      NotificationDetails(
        android: android,
        iOS: const DarwinNotificationDetails(),
      );

  // ────────────────────────────────────────────
  //  1. TRANSACTION NOTIFICATION
  // ────────────────────────────────────────────
  Future<void> showTransactionNotification({
    required double amount,
    required String merchant,
    required String type, // "expense" | "income" | "transfer"
    required String category,
    String? bankName,
    int? transactionId,
  }) async {
    if (!await _isEnabled('notify_transactions')) return;
    await _ensureInit();

    final label = switch (type) {
      'income' => 'Received',
      'transfer' => 'Transferred',
      _ => 'Spent',
    };
    final title = '$label ${_inr(amount)}';
    final bank = bankName != null && bankName.isNotEmpty ? ' · $bankName' : '';
    final body = '$merchant · $category$bank';

    final actions = transactionId == null
        ? null
        : const [
            AndroidNotificationAction(
              NotificationActionIds.excludeTxn,
              'Exclude',
              showsUserInterface: false,
              cancelNotification: true,
            ),
            AndroidNotificationAction(
              NotificationActionIds.notExpense,
              'Not an Expense',
              showsUserInterface: false,
              cancelNotification: true,
            ),
          ];

    await _notifications.show(
      _idTransaction + DateTime.now().millisecondsSinceEpoch % 999,
      title,
      body,
      _platform(_details(channelTransaction, actions: actions)),
      payload: transactionId != null
          ? 'txn:$transactionId'
          : NotificationRoutes.transactions,
    );
  }

  // ────────────────────────────────────────────
  //  2. BUDGET ALERT (80% / 100%)
  // ────────────────────────────────────────────
  Future<void> showBudgetAlert({
    required String category,
    required double spent,
    required double budget,
    required double thresholdPercent,
  }) async {
    if (!await _isEnabled('notify_budget')) return;
    if (budget <= 0) return;
    await _ensureInit();

    final isOver = spent >= budget;
    final title = isOver
        ? '$category budget exceeded'
        : '$category budget ${((spent / budget) * 100).toStringAsFixed(0)}% used';
    final body = isOver
        ? '${_inr(spent)} spent, ${_inr(spent - budget)} over the ${_inr(budget)} limit.'
        : '${_inr(spent)} of ${_inr(budget)} spent. ${_inr(budget - spent)} left this month.';

    await _notifications.show(
      _idBudgetAlert + category.hashCode.abs() % 999,
      title,
      body,
      _platform(_details(channelBudget)),
      payload: NotificationRoutes.budgets,
    );
  }

  // ────────────────────────────────────────────
  //  3. DAILY REMINDER (scheduled, repeats daily)
  // ────────────────────────────────────────────
  Future<void> scheduleDailyReminder({int hour = 20, int minute = 0}) async {
    if (!await _isEnabled('notify_daily_reminder')) return;
    await _ensureInit();

    final content = NotificationContent.getDailyReminder();
    await _notifications.zonedSchedule(
      _idDailyReminder,
      content['title'],
      content['body'],
      _nextInstanceOfTime(hour, minute),
      _platform(
        _details(
          channelReminder,
          style: BigTextStyleInformation(content['body'] ?? ''),
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: DateTimeComponents.time,
      payload: NotificationRoutes.voice,
    );
  }

  Future<void> cancelDailyReminder() async {
    await _notifications.cancel(_idDailyReminder);
  }

  // ────────────────────────────────────────────
  //  4. WEEKLY SUMMARY (scheduled, Sundays 10:00)
  // ────────────────────────────────────────────
  Future<void> scheduleWeeklySummary() async {
    if (!await _isEnabled('notify_weekly_summary')) return;
    await _ensureInit();

    final content = NotificationContent.getWeeklySummary();
    await _notifications.zonedSchedule(
      _idWeeklySummary,
      content['title'],
      content['body'],
      _nextInstanceOfWeekday(DateTime.sunday, 10, 0),
      _platform(
        _details(
          channelReminder,
          style: BigTextStyleInformation(content['body'] ?? ''),
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      payload: NotificationRoutes.reports,
    );
  }

  Future<void> cancelWeeklySummary() async {
    await _notifications.cancel(_idWeeklySummary);
  }

  // ────────────────────────────────────────────
  //  5. LARGE EXPENSE ALERT
  // ────────────────────────────────────────────
  Future<void> showLargeExpenseAlert({
    required double amount,
    required String merchant,
    required double threshold,
  }) async {
    if (!await _isEnabled('notify_large_expense')) return;
    await _ensureInit();

    await _notifications.show(
      _idLargeExpense + DateTime.now().millisecondsSinceEpoch % 999,
      'Large expense: ${_inr(amount)}',
      '$merchant. Above your ${_inr(threshold)} alert threshold.',
      _platform(_details(channelBudget)),
      payload: NotificationRoutes.transactions,
    );
  }

  // ────────────────────────────────────────────
  //  6. INSIGHT (rate-limited, respects quiet hours)
  // ────────────────────────────────────────────
  Future<bool> showSmartTip({
    required String title,
    required String body,
    String? payload,
  }) async {
    if (!await _isEnabled('notify_smart_tips')) return false;
    if (!await _claimInsightSlot()) return false;
    await _ensureInit();

    await _notifications.show(
      _idSmartTip + DateTime.now().millisecondsSinceEpoch % 999,
      title,
      body,
      _platform(_details(channelInsights, style: BigTextStyleInformation(body))),
      payload: payload,
    );
    return true;
  }

  // ────────────────────────────────────────────
  //  7. STREAK MILESTONE
  // ────────────────────────────────────────────
  Future<bool> showStreakNotification({required int days}) async {
    if (!await _isEnabled('notify_smart_tips')) return false;
    if (!await _claimInsightSlot()) return false;
    await _ensureInit();

    await _notifications.show(
      _idStreak,
      '$days days of tracking',
      'Your ledger has activity on each of the last $days days.',
      _platform(_details(channelInsights)),
      payload: NotificationRoutes.reports,
    );
    return true;
  }

  // ────────────────────────────────────────────
  //  8. GENERAL NOTIFICATION (settings "send test")
  // ────────────────────────────────────────────
  Future<void> showNotification({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    await _ensureInit();
    await _notifications.show(
      id,
      title,
      body,
      _platform(_details(channelReminder)),
      payload: payload,
    );
  }

  Future<void> cancelNotification(int id) async => _notifications.cancel(id);
  Future<void> cancelAllNotifications() async => _notifications.cancelAll();

  // ────────────────────────────────────────────
  //  INACTIVITY NUDGE (3 days after last open)
  // ────────────────────────────────────────────
  Future<void> scheduleInactivityNudge() async {
    if (!await _isEnabled('notify_daily_reminder')) return;
    await _ensureInit();

    var when = tz.TZDateTime.now(tz.local).add(const Duration(days: 3));
    if (isQuietHour(when.hour)) {
      when = tz.TZDateTime(tz.local, when.year, when.month, when.day, 19);
    }
    final content = NotificationContent.getInactivityNudge();

    await _notifications.zonedSchedule(
      _idDailyReminder + 1,
      content['title'],
      content['body'],
      when,
      _platform(
        _details(
          channelReminder,
          style: BigTextStyleInformation(content['body'] ?? ''),
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: NotificationRoutes.voice,
    );
  }

  // ────────────────────────────────────────────
  //  ACTIONABLE REMINDERS (EMI / Bills)
  // ────────────────────────────────────────────
  Future<bool> showActionableReminder({
    required String title,
    required String body,
    required String payload,
  }) async {
    if (!await _isEnabled('notify_smart_tips')) return false;
    if (!await _claimInsightSlot()) return false;
    await _ensureInit();

    await _notifications.show(
      _idSmartTip + DateTime.now().millisecondsSinceEpoch % 999,
      title,
      body,
      _platform(
        _details(
          channelInsights,
          style: BigTextStyleInformation(body),
          actions: const [
            AndroidNotificationAction(
              'action_mark_paid',
              'Mark as paid',
              showsUserInterface: true,
              cancelNotification: true,
            ),
          ],
        ),
      ),
      payload: payload,
    );
    return true;
  }

  // ────────────────────────────────────────────
  //  helpers
  // ────────────────────────────────────────────
  static String _inr(double v) => '₹${v.toStringAsFixed(0)}';

  static bool isQuietHour(int hour) =>
      hour >= quietStartHour || hour < quietEndHour;

  /// Pure gate for insight delivery; exposed for tests.
  static bool canSendInsight({
    required DateTime now,
    required bool quietHoursEnabled,
    required String? lastDay,
    required int sentToday,
  }) {
    if (quietHoursEnabled && isQuietHour(now.hour)) return false;
    final today = _dayString(now);
    final count = lastDay == today ? sentToday : 0;
    return count < maxInsightsPerDay;
  }

  static String _dayString(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<bool> _claimInsightSlot() async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final lastDay = prefs.getString('_insight_day');
    final sent = prefs.getInt('_insight_count') ?? 0;
    if (!canSendInsight(
      now: now,
      quietHoursEnabled: prefs.getBool(prefQuietHours) ?? true,
      lastDay: lastDay,
      sentToday: sent,
    )) {
      return false;
    }
    final today = _dayString(now);
    await prefs.setString('_insight_day', today);
    await prefs.setInt('_insight_count', lastDay == today ? sent + 1 : 1);
    return true;
  }

  tz.TZDateTime _nextInstanceOfTime(int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    if (scheduled.isBefore(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }

  tz.TZDateTime _nextInstanceOfWeekday(int weekday, int hour, int minute) {
    var scheduled = _nextInstanceOfTime(hour, minute);
    while (scheduled.weekday != weekday) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }

  Future<bool> _isEnabled(String key) async {
    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool('notifications_enabled') ?? true)) return false;
    return prefs.getBool(key) ?? true;
  }

  Future<void> _ensureInit() async {
    if (!_isInitialized) await initialize();
  }
}
