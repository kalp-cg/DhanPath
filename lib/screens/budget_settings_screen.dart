import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/app_theme.dart';

class BudgetSettingsScreen extends StatefulWidget {
  const BudgetSettingsScreen({super.key});

  @override
  State<BudgetSettingsScreen> createState() => _BudgetSettingsScreenState();
}

class _BudgetSettingsScreenState extends State<BudgetSettingsScreen> {
  bool _rolloverEnabled = false;
  double _alertThreshold = 0.8;
  bool _notificationsEnabled = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _rolloverEnabled = prefs.getBool('budget_rollover') ?? false;
      _alertThreshold = prefs.getDouble('budget_alert_threshold') ?? 0.8;
      _notificationsEnabled = prefs.getBool('budget_notifications') ?? true;
    });
  }

  Future<void> _saveSetting(String key, dynamic value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value is bool) {
      await prefs.setBool(key, value);
    } else if (value is double) {
      await prefs.setDouble(key, value);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Budget Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildSectionHeader('General'),
          SwitchListTile(
            title: const Text('Budget Rollover'),
            subtitle: const Text(
              'Carry forward remaining budget to next month',
            ),
            value: _rolloverEnabled,
            activeColor: AppTheme.primaryColor,
            onChanged: (val) {
              setState(() => _rolloverEnabled = val);
              _saveSetting('budget_rollover', val);
            },
          ),

          const Divider(),
          _buildSectionHeader('Notifications'),

          SwitchListTile(
            title: const Text('Budget Alerts'),
            subtitle: const Text('Get notified when approaching budget limit'),
            value: _notificationsEnabled,
            activeColor: AppTheme.primaryColor,
            onChanged: (val) {
              setState(() => _notificationsEnabled = val);
              _saveSetting('budget_notifications', val);
            },
          ),

          if (_notificationsEnabled) ...[
            const SizedBox(height: 16),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'Alert Threshold',
                style: TextStyle(fontWeight: FontWeight.w500),
              ),
            ),
            Slider(
              value: _alertThreshold,
              min: 0.5,
              max: 1.0,
              divisions: 5,
              label: '${(_alertThreshold * 100).toInt()}%',
              activeColor: AppTheme.primaryColor,
              onChanged: (val) {
                setState(() => _alertThreshold = val);
                _saveSetting('budget_alert_threshold', val);
              },
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'Notify when spending reaches ${(_alertThreshold * 100).toInt()}% of budget',
                style: TextStyle(color: Colors.grey[600], fontSize: 13),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Text(
        title,
        style: TextStyle(
          color: AppTheme.primaryColor,
          fontWeight: FontWeight.bold,
          fontSize: 14,
        ),
      ),
    );
  }
}
