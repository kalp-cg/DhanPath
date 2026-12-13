import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;
import 'actionable_notification_handler.dart';
import 'reminder_planner.dart';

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
///  * Reminders are default importance and scheduled with Android ahead of
///    time, so they arrive without the app being opened.
///  * Insights (tips, streaks) are low importance, never sent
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
  static const int _idStreak = 4000;
  static const int _idSmartTip = 5000;
  static const int _idLargeExpense = 6000;
  static const int _idSavedTransaction = 1000000; // + transaction id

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
      transactionId != null
          ? _idSavedTransaction + transactionId
          : _idTransaction + DateTime.now().millisecondsSinceEpoch % 999,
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
  Future<bool> showBudgetAlert({
    required String category,
    required double spent,
    required double budget,
    required double thresholdPercent,
  }) async {
    if (!await _isEnabled('notify_budget')) return false;
    if (budget <= 0) return false;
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
    return true;
  }

  // ────────────────────────────────────────────
  //  3. REMINDERS (daily recap, weekly summary, bills, EMIs)
  // ────────────────────────────────────────────

  static const _prefReminderIds = '_scheduled_reminder_ids';
  static const _prefReminderPlan = '_scheduled_reminder_plan';

  /// Makes Android's alarms match [plan]: adds and updates every entry and
  /// cancels what is no longer in it. Does nothing if [plan] is already
  /// scheduled, unless [force] is set (app start: a force-stop or an update
  /// clears alarms without telling the app).
  Future<void> syncReminders(
    List<PlannedReminder> plan, {
    bool force = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final signature = plan.map((r) => r.signature).join('\n');
    if (!force && prefs.getString(_prefReminderPlan) == signature) return;
    await _ensureInit();

    final wanted = {for (final r in plan) r.id};
    final known = (prefs.getStringList(_prefReminderIds) ?? const [])
        .map(int.parse)
        .followedBy(const [3000, 3001]); // repeating alarms of versions before 2.1
    for (final id in known) {
      if (!wanted.contains(id)) await _notifications.cancel(id);
    }
    // Saved before scheduling, so an interrupted run is still cleaned up.
    await prefs.setStringList(_prefReminderIds, [
      for (final id in wanted) '$id',
    ]);

    for (final r in plan) {
      await _notifications.zonedSchedule(
        r.id,
        r.title,
        r.body,
        // An instant, so the phone's own time zone decided the hour already.
        tz.TZDateTime.from(r.when, tz.UTC),
        _platform(
          _details(
            channelReminder,
            style: BigTextStyleInformation(r.body),
            actions: r.canMarkPaid
                ? const [
                    AndroidNotificationAction(
                      NotificationActionIds.markPaid,
                      'Mark as paid',
                      showsUserInterface: true,
                      cancelNotification: true,
                    ),
                  ]
                : null,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: r.payload,
      );
    }
    await prefs.setString(_prefReminderPlan, signature);
  }

  // ────────────────────────────────────────────
  //  4. LARGE EXPENSE ALERT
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
  //  5. INSIGHT (rate-limited, respects quiet hours)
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
  //  6. STREAK MILESTONE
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
  //  7. GENERAL NOTIFICATION (settings "send test")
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
  Future<void> cancelAllNotifications() async {
    await _notifications.cancelAll();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefReminderPlan);
    await prefs.remove(_prefReminderIds);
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

  Future<bool> _isEnabled(String key) async {
    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool('notifications_enabled') ?? true)) return false;
    return prefs.getBool(key) ?? true;
  }

  Future<void> _ensureInit() async {
    if (!_isInitialized) await initialize();
  }
}
