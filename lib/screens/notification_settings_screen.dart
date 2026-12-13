import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:permission_handler/permission_handler.dart';
import '../services/delivery_status.dart';
import '../services/notification_service.dart';
import '../services/smart_notification_engine.dart';
import '../services/upi_push_notification_service.dart';
import '../widgets/delivery_check_card.dart';

/// Full-featured notification settings screen.
/// Paper theme: #F5F2EB Canvas, #FBFAF6 Card, #14532D Forest Green, 0px sharp corners.
class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends State<NotificationSettingsScreen>
    with WidgetsBindingObserver {
  bool _masterEnabled = true;
  bool _transactions = true;
  bool _budgetAlerts = true;
  bool _dailyReminder = true;
  bool _weeklySummary = true;
  bool _largeExpense = true;
  bool _smartTips = true;
  bool _quietHours = true;
  bool _bills = true;
  DeliveryStatus? _delivery;

  int _reminderHour = 20;
  int _reminderMinute = 0;
  double _largeExpenseThreshold = 5000;

  bool _isLoading = true;

  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);
  static const sageTint = Color(0xFFDEE7DF);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadPrefs();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshDelivery();
    }
  }

  Future<void> _refreshDelivery() async {
    final status = await UpiPushNotificationService().deliveryStatus();
    if (mounted) setState(() => _delivery = status);
  }

  /// Asks in the app while Android still allows it, else opens its settings.
  Future<void> _fixPermission(
    Permission permission,
    Future<void> Function() openSettings,
  ) async {
    final result = await permission.request();
    if (!result.isGranted) await openSettings();
    await _refreshDelivery();
  }

  Future<void> _sendTest() async {
    await _refreshDelivery();
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (_delivery?.alertsBlocked ?? false) {
      messenger.showSnackBar(
        SnackBar(
          content: const Text('Android is blocking DhanPath notifications.'),
          action: SnackBarAction(
            label: 'FIX',
            onPressed: UpiPushNotificationService().openNotificationSettings,
          ),
        ),
      );
      return;
    }
    await NotificationService().showNotification(
      id: 99999,
      title: 'DhanPath test alert',
      body: 'Notifications can reach you on this phone.',
      payload: 'test',
    );
    messenger.showSnackBar(
      const SnackBar(content: Text('Sent. Check your notification shade.')),
    );
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final delivery = await UpiPushNotificationService().deliveryStatus();
    if (!mounted) return;
    setState(() {
      _delivery = delivery;
      _bills = prefs.getBool('notify_bills') ?? true;
      _masterEnabled = prefs.getBool('notifications_enabled') ?? true;
      _transactions = prefs.getBool('notify_transactions') ?? true;
      _budgetAlerts = prefs.getBool('notify_budget') ?? true;
      _dailyReminder = prefs.getBool('notify_daily_reminder') ?? true;
      _weeklySummary = prefs.getBool('notify_weekly_summary') ?? true;
      _largeExpense = prefs.getBool('notify_large_expense') ?? true;
      _smartTips = prefs.getBool('notify_smart_tips') ?? true;
      _quietHours = prefs.getBool(NotificationService.prefQuietHours) ?? true;
      _reminderHour = prefs.getInt('daily_reminder_hour') ?? 20;
      _reminderMinute = prefs.getInt('daily_reminder_minute') ?? 0;
      _largeExpenseThreshold =
          prefs.getDouble('large_expense_threshold') ?? 5000;
      _isLoading = false;
    });
  }

  Future<void> _save(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);

    if (key == 'notify_daily_reminder' ||
        key == 'notify_bills' ||
        key == 'notify_weekly_summary') {
      await SmartNotificationEngine().syncScheduledReminders();
    }
  }

  Future<void> _saveDouble(String key, double value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(key, value);
  }

  Future<void> _pickReminderTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _reminderHour, minute: _reminderMinute),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: heroGreen,
              onPrimary: Colors.white,
              surface: cardBg,
              onSurface: textDark,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _reminderHour = picked.hour;
        _reminderMinute = picked.minute;
      });

      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('daily_reminder_hour', picked.hour);
      await prefs.setInt('daily_reminder_minute', picked.minute);

      await SmartNotificationEngine().syncScheduledReminders();
    }
  }

  String _formatTime(int hour, int minute) {
    final period = hour >= 12 ? 'PM' : 'AM';
    final displayHour = hour > 12 ? hour - 12 : (hour == 0 ? 12 : hour);
    return '$displayHour:${minute.toString().padLeft(2, '0')} $period';
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: canvasBg,
        body: Center(child: CircularProgressIndicator(color: heroGreen)),
      );
    }

    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        title: const Text(
          'Notifications',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: textDark,
          ),
        ),
        backgroundColor: canvasBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: textDark),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        children: [
          // ── Master toggle ──
          _buildCard(
            children: [
              _buildToggle(
                icon: Icons.notifications_rounded,
                title: 'All Notifications',
                subtitle: 'Master switch for notifications',
                value: _masterEnabled,
                onChanged: (val) async {
                  setState(() => _masterEnabled = val);
                  await _save('notifications_enabled', val);
                  val
                      ? await SmartNotificationEngine()
                            .syncScheduledReminders(force: true)
                      : await NotificationService().cancelAllNotifications();
                },
              ),
            ],
          ),

          if (_masterEnabled) ...[
            const SizedBox(height: 18),

            if (_delivery case final delivery?) ...[
              _buildSectionLabel('DELIVERY CHECK'),
              DeliveryCheckCard(
                status: delivery,
                onFixNotifications: () => _fixPermission(
                  Permission.notification,
                  UpiPushNotificationService().openNotificationSettings,
                ),
                onFixSms: () =>
                    _fixPermission(Permission.sms, openAppSettings),
                onFixListener: UpiPushNotificationService().requestPermission,
                onFixBattery: UpiPushNotificationService().openBatterySettings,
                onOpenAutostart:
                    UpiPushNotificationService().openAutostartSettings,
              ),
              const SizedBox(height: 12),
              _buildTestButton(),
              const SizedBox(height: 18),
            ],

            // ── Transaction Alerts ──
            _buildSectionLabel('TRANSACTION ALERTS'),
            _buildCard(
              children: [
                _buildToggle(
                  icon: Icons.receipt_long_rounded,
                  title: 'New Transaction',
                  subtitle: 'When a bank SMS or UPI payment is recorded',
                  value: _transactions,
                  onChanged: (val) {
                    setState(() => _transactions = val);
                    _save('notify_transactions', val);
                  },
                ),
                const _Divider(),
                _buildToggle(
                  icon: Icons.warning_amber_rounded,
                  title: 'Large Expense Alert',
                  subtitle:
                      'Warn when expense exceeds ₹${_largeExpenseThreshold.toStringAsFixed(0)}',
                  value: _largeExpense,
                  onChanged: (val) {
                    setState(() => _largeExpense = val);
                    _save('notify_large_expense', val);
                  },
                ),
                if (_largeExpense) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(54, 0, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Threshold: ₹${_largeExpenseThreshold.toStringAsFixed(0)}',
                          style: const TextStyle(
                            color: heroGreen,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Slider(
                          value: _largeExpenseThreshold,
                          min: 500,
                          max: 50000,
                          divisions: 99,
                          activeColor: heroGreen,
                          inactiveColor: borderColor,
                          label:
                              '₹${_largeExpenseThreshold.toStringAsFixed(0)}',
                          onChanged: (val) {
                            setState(() => _largeExpenseThreshold = val);
                          },
                          onChangeEnd: (val) {
                            _saveDouble('large_expense_threshold', val);
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),

            const SizedBox(height: 18),

            // ── Budget Alerts ──
            _buildSectionLabel('BUDGET ALERTS'),
            _buildCard(
              children: [
                _buildToggle(
                  icon: Icons.account_balance_wallet_rounded,
                  title: 'Budget Warnings',
                  subtitle: 'Alert at 80% and 100% of budget limit',
                  value: _budgetAlerts,
                  onChanged: (val) {
                    setState(() => _budgetAlerts = val);
                    _save('notify_budget', val);
                  },
                ),
              ],
            ),

            const SizedBox(height: 18),

            // ── Reminders ──
            _buildSectionLabel('REMINDERS'),
            _buildCard(
              children: [
                _buildToggle(
                  icon: Icons.edit_calendar_rounded,
                  title: 'Daily recap',
                  subtitle: 'What you spent today, and a nudge to add cash',
                  value: _dailyReminder,
                  onChanged: (val) {
                    setState(() => _dailyReminder = val);
                    _save('notify_daily_reminder', val);
                  },
                ),
                if (_dailyReminder) ...[
                  InkWell(
                    onTap: _pickReminderTime,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(54, 0, 16, 12),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.access_time_rounded,
                            size: 16,
                            color: heroGreen,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Reminder at ${_formatTime(_reminderHour, _reminderMinute)}',
                            style: const TextStyle(
                              color: heroGreen,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          const Spacer(),
                          const Text(
                            'CHANGE',
                            style: TextStyle(
                              color: heroGreen,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const _Divider(),
                _buildToggle(
                  icon: Icons.event_outlined,
                  title: 'Bills and EMIs',
                  subtitle: '9 AM the day before each one is due',
                  value: _bills,
                  onChanged: (val) {
                    setState(() => _bills = val);
                    _save('notify_bills', val);
                  },
                ),
                const _Divider(),
                _buildToggle(
                  icon: Icons.bar_chart_rounded,
                  title: 'Weekly summary',
                  subtitle: 'Sunday at 10 AM',
                  value: _weeklySummary,
                  onChanged: (val) {
                    setState(() => _weeklySummary = val);
                    _save('notify_weekly_summary', val);
                  },
                ),
              ],
            ),

            const SizedBox(height: 18),

            // ── Smart Insights ──
            _buildSectionLabel('INSIGHTS'),
            _buildCard(
              children: [
                _buildToggle(
                  icon: Icons.insights_rounded,
                  title: 'Spending insights',
                  subtitle:
                      'Unusual spending and subscription price rises. At most ${NotificationService.maxInsightsPerDay} a day',
                  value: _smartTips,
                  onChanged: (val) {
                    setState(() => _smartTips = val);
                    _save('notify_smart_tips', val);
                  },
                ),
                _buildToggle(
                  icon: Icons.bedtime_outlined,
                  title: 'Quiet hours',
                  subtitle:
                      'No insights between ${NotificationService.quietStartHour}:00 and ${NotificationService.quietEndHour.toString().padLeft(2, '0')}:00. Transaction alerts still arrive',
                  value: _quietHours,
                  onChanged: (val) {
                    setState(() => _quietHours = val);
                    _save(NotificationService.prefQuietHours, val);
                  },
                ),
              ],
            ),

            const SizedBox(height: 18),

            const SizedBox(height: 32),
          ],
        ],
      ),
    );
  }

  Widget _buildTestButton() {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: _sendTest,
        icon: const Icon(Icons.send_rounded, size: 16),
        label: const Text(
          'SEND A TEST ALERT',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: heroGreen,
          side: const BorderSide(color: heroGreen),
          shape: const RoundedRectangleBorder(),
          padding: const EdgeInsets.symmetric(vertical: 14),
        ),
      ),
    );
  }

  Widget _buildSectionLabel(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 8, top: 4),
      child: Text(
        title,
        style: const TextStyle(
          color: textMuted,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
        ),
      ),
    );
  }

  Widget _buildCard({required List<Widget> children}) {
    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        border: Border.all(color: borderColor, width: 1.0),
      ),
      child: Column(children: children),
    );
  }

  Widget _buildToggle({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            color: sageTint,
            child: Icon(icon, color: heroGreen, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: textDark,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(color: textMuted, fontSize: 12),
                ),
              ],
            ),
          ),
          Switch(value: value, activeColor: heroGreen, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();
  @override
  Widget build(BuildContext context) =>
      const Divider(height: 1, color: Color(0xFFD9D3C5));
}
