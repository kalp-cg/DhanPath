import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/notification_service.dart';
import '../services/smart_notification_engine.dart';
import '../services/upi_push_notification_service.dart';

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
  bool _batteryUnrestricted = true;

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
      _refreshBatteryStatus();
    }
  }

  Future<void> _refreshBatteryStatus() async {
    final ignored = await UpiPushNotificationService()
        .isBatteryOptimizationIgnored();
    if (mounted) {
      setState(() => _batteryUnrestricted = ignored);
    }
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final batteryOk = await UpiPushNotificationService()
        .isBatteryOptimizationIgnored();
    if (!mounted) return;
    setState(() {
      _batteryUnrestricted = batteryOk;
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

    if (key == 'notify_daily_reminder' || key == 'notify_weekly_summary') {
      if (!value) {
        if (key == 'notify_daily_reminder') {
          await NotificationService().cancelDailyReminder();
        } else {
          await NotificationService().cancelWeeklySummary();
        }
      } else {
        await SmartNotificationEngine().scheduleRecurringNotifications();
      }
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

      await NotificationService().cancelDailyReminder();
      await NotificationService().scheduleDailyReminder(
        hour: picked.hour,
        minute: picked.minute,
      );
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
                onChanged: (val) {
                  setState(() => _masterEnabled = val);
                  _save('notifications_enabled', val);
                  if (!val) {
                    NotificationService().cancelAllNotifications();
                  } else {
                    SmartNotificationEngine().scheduleRecurringNotifications();
                  }
                },
              ),
            ],
          ),

          if (_masterEnabled) ...[
            const SizedBox(height: 18),

            // ── Transaction Alerts ──
            _buildSectionLabel('TRANSACTION ALERTS'),
            _buildCard(
              children: [
                _buildToggle(
                  icon: Icons.receipt_long_rounded,
                  title: 'New Transaction',
                  subtitle: 'Alert when SMS transaction is detected',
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
            _buildSectionLabel('REMINDERS & WRAP-UP'),
            _buildCard(
              children: [
                _buildToggle(
                  icon: Icons.edit_calendar_rounded,
                  title: 'Daily Boss Wrap-Up Reminder',
                  subtitle: '9 PM prompt to review cash & voice spends',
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
                  icon: Icons.bar_chart_rounded,
                  title: 'Weekly Summary',
                  subtitle: 'Sunday 10 AM weekly spending audit',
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
            _buildSectionLabel('SMART INSIGHTS'),
            _buildCard(
              children: [
                _buildToggle(
                  icon: Icons.auto_awesome_rounded,
                  title: 'Insights and reminders',
                  subtitle:
                      'Spending spikes, upcoming bills and EMIs. At most ${NotificationService.maxInsightsPerDay} a day',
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

            // ── Background Reliability ──
            _buildSectionLabel('BACKGROUND RELIABILITY'),
            _buildCard(
              children: [
                InkWell(
                  onTap: () =>
                      UpiPushNotificationService().openBatterySettings(),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _batteryUnrestricted
                              ? Icons.battery_charging_full_rounded
                              : Icons.battery_alert_rounded,
                          size: 20,
                          color: _batteryUnrestricted
                              ? heroGreen
                              : const Color(0xFFD97706),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Background battery access',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: textDark,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _batteryUnrestricted
                                    ? 'Unrestricted — alerts work when closed'
                                    : 'Restricted — set Battery to Unrestricted for instant SMS & UPI alerts',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: textMuted,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 24),

            // ── Test button ──
            Center(
              child: OutlinedButton.icon(
                onPressed: () async {
                  await NotificationService().showNotification(
                    id: 99999,
                    title: 'DhanPath Test Alert',
                    body:
                        'Offline notification system is active & functioning.',
                    payload: 'test',
                  );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Test notification sent!')),
                    );
                  }
                },
                icon: const Icon(
                  Icons.send_rounded,
                  size: 16,
                  color: heroGreen,
                ),
                label: const Text(
                  'SEND TEST NOTIFICATION',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                    color: heroGreen,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: borderColor),
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.zero,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 32),
          ],
        ],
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
