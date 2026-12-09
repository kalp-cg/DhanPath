import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../providers/theme_provider.dart';
import '../providers/transaction_provider.dart';
import '../services/privacy_service.dart';
import '../services/secure_storage_service.dart';
import '../services/sms_service.dart';
import '../services/general_voice_service.dart';
import '../services/upi_push_notification_service.dart';
import '../services/user_preferences_service.dart';
import '../theme/app_theme.dart';
import 'manage_categories_screen.dart';
import 'manage_accounts_screen.dart';
import 'rules_screen.dart';
import 'unrecognized_sms_screen.dart';
import 'app_lock_screen.dart';
import 'help_faq_screen.dart';
import 'privacy_policy_screen.dart';
import 'notification_settings_screen.dart';
import 'monthly_budget_screen.dart';
import 'backup_settings_screen.dart';
import 'daily_boss_wrap_up_screen.dart';
import 'tax_export_screen.dart';
import 'savings_goals_screen.dart';
import 'recurring_bills_screen.dart';
import 'split_bills_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const _playStoreUrl =
      'https://play.google.com/store/apps/details?id=com.dhanpath.tracker';

  bool _appLockEnabled = false;
  bool _biometricEnabled = false;
  bool _biometricAvailable = false;
  bool _simpleModeEnabled = false;
  bool _generalVoiceEnabled = false;
  bool _notifAccessGranted = false;
  String _assistantWakeName = 'General';
  bool _audioGreetingEnabled = true;
  final _secureStorage = SecureStorageService();

  Future<void> _shareDhanPath() async {
    try {
      await Share.share(
        'DhanPath is an offline-first expense tracker for India. Track spending, '
        'set budgets, and keep your financial records on your device.\n'
        '$_playStoreUrl',
      );
    } catch (error) {
      debugPrint('Could not share the DhanPath link: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open the share sheet.'),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
          ),
        );
      }
    }
  }

  Future<void> _openPlayListing() async {
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse(_playStoreUrl),
        mode: LaunchMode.externalApplication,
      );
    } catch (error) {
      debugPrint('Could not open the DhanPath Play listing: $error');
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open the Google Play listing.'),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        ),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _loadAppLockState();
  }

  Future<void> _loadAppLockState() async {
    final enabled = await _secureStorage.isAppLockEnabled();
    final biometricEnabled = await _secureStorage.isBiometricEnabled();
    final voiceRunning = await GeneralVoiceService().isRunning();
    final notifGranted = await UpiPushNotificationService()
        .isPermissionGranted();
    final assistantName = await GeneralVoiceService().getAssistantName();
    final greetingEnabled = await GeneralVoiceService()
        .isGreetingAudioEnabled();

    bool bioAvailable = false;
    try {
      final localAuth = LocalAuthentication();
      bioAvailable =
          await localAuth.canCheckBiometrics ||
          await localAuth.isDeviceSupported();
    } catch (_) {}

    final simpleMode = await UserPreferencesService().isSimpleMode();

    if (mounted) {
      setState(() {
        _appLockEnabled = enabled;
        _biometricEnabled = biometricEnabled;
        _biometricAvailable = bioAvailable;
        _simpleModeEnabled = simpleMode;
        _generalVoiceEnabled = voiceRunning;
        _notifAccessGranted = notifGranted;
        _assistantWakeName = assistantName;
        _audioGreetingEnabled = greetingEnabled;
      });
    }
  }

  Future<void> _handleAppLockToggle(bool enable) async {
    if (enable) {
      final result = await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => const AppLockScreen(isSettingUp: true),
        ),
      );
      if (result == true) {
        await _secureStorage.setAppLockEnabled(true);
        setState(() => _appLockEnabled = true);
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('App Lock enabled')));
        }
      }
    } else {
      final verified = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => const AppLockScreen(isSettingUp: false),
        ),
      );
      if (verified == true) {
        await _secureStorage.setAppLockEnabled(false);
        await _secureStorage.deletePin();
        setState(() => _appLockEnabled = false);
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('App Lock disabled')));
        }
      }
    }
  }

  Future<void> _handleBiometricToggle(bool enable) async {
    await _secureStorage.setBiometricEnabled(enable);
    setState(() => _biometricEnabled = enable);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Biometric unlock ${enable ? 'enabled' : 'disabled'}'),
        ),
      );
    }
  }

  void _showEraseEverythingDialog() {
    final confirm = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
          backgroundColor: AppTheme.brandCard,
          title: const Text(
            'ERASE ALL DATA',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: Color(0xFFDC2626),
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'This permanently deletes everything DhanPath has stored on this phone: '
                'transactions, accounts, budgets, rules, goals, saved messages, your PIN '
                'and all settings. It cannot be undone. Export a backup first if you '
                'want to keep anything.\n\nType ERASE to confirm.',
                style: TextStyle(color: AppTheme.brandDark, fontSize: 14),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: confirm,
                autofocus: true,
                textCapitalization: TextCapitalization.characters,
                onChanged: (_) => setDialogState(() {}),
                decoration: const InputDecoration(
                  border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                  isDense: true,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text(
                'CANCEL',
                style: TextStyle(
                  color: AppTheme.brandMuted,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.zero,
                ),
              ),
              onPressed: confirm.text.trim().toUpperCase() != 'ERASE'
                  ? null
                  : () async {
                      Navigator.pop(ctx);
                      await PrivacyService.eraseAllData();
                      // Every in-memory cache now points at deleted data;
                      // closing gives the next launch a clean first run.
                      await SystemNavigator.pop();
                    },
              child: const Text(
                'ERASE',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showClearDataDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        backgroundColor: AppTheme.brandCard,
        title: const Text(
          'CLEAR ALL TRANSACTIONS',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
            color: Color(0xFFDC2626),
          ),
        ),
        content: const Text(
          'Are you sure you want to permanently delete all transactions? You can rescan your inbox anytime.',
          style: TextStyle(color: AppTheme.brandDark, fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'CANCEL',
              style: TextStyle(
                color: AppTheme.brandMuted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.zero,
              ),
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              await Provider.of<TransactionProvider>(
                context,
                listen: false,
              ).clearAllTransactions();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('All transactions deleted')),
                );
              }
            },
            child: const Text(
              'DELETE ALL',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const canvasBg = Color(0xFFF5F2EB);
    const cardBg = Color(0xFFFBFAF6);
    const textDark = Color(0xFF1C1917);
    const textMuted = Color(0xFF66605B);
    const heroGreen = Color(0xFF14532D);

    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        title: const Text(
          'Settings',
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
          // ── Preferences ──
          _buildSectionHeader('PREFERENCES'),
          _buildSettingsCard([
            _buildSettingsTile(
              icon: Icons.tune_rounded,
              title: 'Simple Mode',
              subtitle: 'Hide advanced charts & metrics',
              trailing: Switch(
                value: _simpleModeEnabled,
                activeColor: heroGreen,
                onChanged: (val) async {
                  await UserPreferencesService().setSimpleMode(val);
                  setState(() => _simpleModeEnabled = val);
                },
              ),
            ),
            const _CardDivider(),
            _buildThemeSelector(),
          ]),

          const SizedBox(height: 18),

          // ── Voice entry shortcuts ──
          _buildSectionHeader('VOICE ENTRY SETTINGS'),
          _buildSettingsCard([
            _buildSettingsTile(
              icon: Icons.mic_rounded,
              title: 'Quick voice-entry notification',
              subtitle:
                  'Keep a one-tap “Speak Expense” notification. It does not listen for a wake word.',
              trailing: Switch(
                value: _generalVoiceEnabled,
                activeColor: heroGreen,
                onChanged: (val) async {
                  if (val) {
                    final notificationStatus = await Permission.notification
                        .request();
                    if (!notificationStatus.isGranted) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Allow notifications to add the voice-entry shortcut.',
                            ),
                          ),
                        );
                      }
                      return;
                    }
                    final started = await GeneralVoiceService().startService();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            started
                                ? 'Voice-entry shortcut added to notifications'
                                : 'Could not add the notification shortcut.',
                          ),
                          duration: const Duration(seconds: 3),
                        ),
                      );
                      setState(() => _generalVoiceEnabled = started);
                    }
                  } else {
                    await GeneralVoiceService().stopService();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Voice-entry shortcut removed from notifications',
                          ),
                        ),
                      );
                      setState(() => _generalVoiceEnabled = false);
                    }
                  }
                },
              ),
            ),
            const _CardDivider(),
            _buildSettingsTile(
              icon: Icons.badge_outlined,
              title: 'Optional voice prefix',
              subtitle:
                  'Removes “$_assistantWakeName” from a voice command when spoken. This is not a wake word.',
              trailing: const Icon(
                Icons.edit_outlined,
                size: 18,
                color: textMuted,
              ),
              onTap: () {
                final controller = TextEditingController(
                  text: _assistantWakeName,
                );
                showDialog(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    backgroundColor: cardBg,
                    shape: const RoundedRectangleBorder(),
                    title: const Text(
                      'Customize Assistant Name',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: textDark,
                      ),
                    ),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'You can call your assistant by your preferred name (e.g. General, Gentle, Jinder, Boss, or DhanPath).',
                          style: TextStyle(fontSize: 13, color: textMuted),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: controller,
                          autofocus: true,
                          decoration: const InputDecoration(
                            labelText: 'Assistant Name',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.zero,
                            ),
                          ),
                        ),
                      ],
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text(
                          'Cancel',
                          style: TextStyle(color: textMuted),
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          final newName = controller.text.trim();
                          if (newName.isNotEmpty) {
                            await GeneralVoiceService().setAssistantName(
                              newName,
                            );
                            if (context.mounted) {
                              setState(() => _assistantWakeName = newName);
                            }
                          }
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                        child: const Text(
                          'Save',
                          style: TextStyle(
                            color: heroGreen,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            const _CardDivider(),
            _buildSettingsTile(
              icon: Icons.record_voice_over_outlined,
              title: 'Voice Audio Greeting',
              subtitle: 'Speaks "What did you spend?" when voice entry opens',
              trailing: Switch(
                value: _audioGreetingEnabled,
                activeColor: heroGreen,
                onChanged: (val) async {
                  await GeneralVoiceService().setGreetingAudioEnabled(val);
                  setState(() => _audioGreetingEnabled = val);
                },
              ),
            ),
            const _CardDivider(),
            _buildSettingsTile(
              icon: Icons.play_arrow_rounded,
              title: 'Test Voice Assistant HUD',
              subtitle:
                  'Simulate assistant prompt & test compound expense logging',
              onTap: () {
                GeneralVoiceService().testTrigger();
              },
            ),
          ]),

          const SizedBox(height: 18),

          // ── UPI Push Interceptor (SBI & Micro-Spends) ──
          _buildSectionHeader('UPI NOTIFICATION INTERCEPTOR'),
          _buildSettingsCard([
            _buildSettingsTile(
              icon: Icons.notifications_active_outlined,
              title: 'Notification Center Sync',
              subtitle: _notifAccessGranted
                  ? 'Active: Intercepting Google Pay, PhonePe, Paytm & SBI push notifications'
                  : 'Tap to grant Notification Access (Required for small SBI & UPI spends without SMS)',
              trailing: Switch(
                value: _notifAccessGranted,
                activeColor: heroGreen,
                onChanged: (val) async {
                  await UpiPushNotificationService().requestPermission();
                  final granted = await UpiPushNotificationService()
                      .isPermissionGranted();
                  if (mounted) setState(() => _notifAccessGranted = granted);
                },
              ),
            ),
            if (_notifAccessGranted) ...[
              const _CardDivider(),
              _buildSettingsTile(
                icon: Icons.sync_rounded,
                title: 'Sync Notification Center Now',
                subtitle:
                    'Pull all active UPI & SBI transactions currently sitting in shade',
                onTap: () async {
                  final count = await UpiPushNotificationService()
                      .syncActiveNotifications();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          count > 0
                              ? 'Synced $count new transactions from Notification Center!'
                              : 'All active notifications in shade are already logged',
                        ),
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  }
                },
              ),
              const _CardDivider(),
              _buildSettingsTile(
                icon: Icons.fact_check_outlined,
                title: 'Notification Interceptor Logs & Test',
                subtitle:
                    'View live intercepted notifications & test Navi / FamPay',
                onTap: () async {
                  final logs = await UpiPushNotificationService()
                      .getDiagnosticLogs();
                  if (!context.mounted) return;
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: cardBg,
                    shape: const RoundedRectangleBorder(),
                    builder: (ctx) => Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'INTERCEPTOR DIAGNOSTICS',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                  color: textDark,
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close, size: 20),
                                onPressed: () => Navigator.pop(ctx),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Notification Access: ${_notifAccessGranted ? "Active" : "Disabled (tap the switch above to enable)"}',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: _notifAccessGranted
                                  ? heroGreen
                                  : Colors.red,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 12),
                          // Simulate Navi Button
                          GestureDetector(
                            onTap: () async {
                              Navigator.pop(ctx);
                              final parsed =
                                  UpiPushNotificationService.parseNotification(
                                    pkg: 'com.navi.navi_upi',
                                    title: 'Payment Successful',
                                    text:
                                        'Paid ₹100 using SBI A/c XX1234 to FamPay',
                                    timestamp:
                                        DateTime.now().millisecondsSinceEpoch,
                                  );
                              if (parsed != null) {
                                await Provider.of<TransactionProvider>(
                                  context,
                                  listen: false,
                                ).addTransaction(parsed);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Test notification ingested: ₹100 to FamPay',
                                      ),
                                      backgroundColor: heroGreen,
                                    ),
                                  );
                                }
                              }
                            },
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              color: heroGreen,
                              child: const Center(
                                child: Text(
                                  'SIMULATE NAVI ₹100 TEST PAYMENT',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'RECENT INTERCEPTED NOTIFICATIONS:',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: textMuted,
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (logs.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 20),
                              child: Center(
                                child: Text(
                                  'No notifications intercepted yet.\nMake sure Notification Access is Granted in phone settings.',
                                  style: TextStyle(
                                    color: textMuted,
                                    fontSize: 12,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            )
                          else
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 250),
                              child: ListView.separated(
                                shrinkWrap: true,
                                itemCount: logs.length,
                                separatorBuilder: (_, _) => const Divider(
                                  color: Color(0xFFD9D3C5),
                                  height: 1,
                                ),
                                itemBuilder: (_, i) {
                                  final log = logs[logs.length - 1 - i];
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${log["package"]}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 11,
                                            color: heroGreen,
                                          ),
                                        ),
                                        Text(
                                          'Title: ${log["title"]}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 12,
                                            color: textDark,
                                          ),
                                        ),
                                        Text(
                                          'Text: ${log["text"]}',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ]),

          const SizedBox(height: 18),

          // ── Budget & Automation ──
          _buildSectionHeader('BUDGET & RULES'),
          _buildSettingsCard([
            _buildSettingsTile(
              icon: Icons.account_balance_wallet_outlined,
              title: 'Monthly Budget Limits',
              subtitle: 'Configure category limits',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const MonthlyBudgetScreen()),
              ),
            ),
            const _CardDivider(),
            _buildSettingsTile(
              icon: Icons.call_split_rounded,
              title: 'Splits & Udhaar',
              subtitle: 'Track shared bills, who owes you & settlements',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SplitBillsScreen()),
              ),
            ),
            const _CardDivider(),
            _buildSettingsTile(
              icon: Icons.savings_outlined,
              title: 'Savings Goals',
              subtitle: 'Track vacation, emergency fund & target purchases',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SavingsGoalsScreen()),
              ),
            ),
            const _CardDivider(),
            _buildSettingsTile(
              icon: Icons.receipt_long_outlined,
              title: 'Recurring Bills & Subscriptions',
              subtitle: 'Manage rent, electricity, recharge & OTT plans',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const RecurringBillsScreen()),
              ),
            ),
            const _CardDivider(),
            _buildSettingsTile(
              icon: Icons.category_outlined,
              title: 'Categories',
              subtitle: 'Manage expense & income categories',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const ManageCategoriesScreen(),
                ),
              ),
            ),
            const _CardDivider(),
            _buildSettingsTile(
              icon: Icons.rule_folder_outlined,
              title: 'Automation Rules',
              subtitle: 'Auto-categorize transactions by keyword',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const RulesScreen()),
              ),
            ),
            const _CardDivider(),
            _buildSettingsTile(
              icon: Icons.account_balance_outlined,
              title: 'Manage Accounts',
              subtitle: 'Add and manage bank accounts',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ManageAccountsScreen()),
              ),
            ),
          ]),

          const SizedBox(height: 18),

          // ── Security ──
          _buildSectionHeader('SECURITY'),
          _buildSettingsCard([
            _buildSettingsTile(
              icon: Icons.lock_outline_rounded,
              title: 'App Lock',
              subtitle: 'Protect DhanPath with a 4-digit PIN',
              trailing: Switch(
                value: _appLockEnabled,
                activeColor: heroGreen,
                onChanged: _handleAppLockToggle,
              ),
            ),
            if (_appLockEnabled && _biometricAvailable) ...[
              const _CardDivider(),
              _buildSettingsTile(
                icon: Icons.fingerprint_rounded,
                title: 'Biometric Unlock',
                subtitle: 'Unlock with fingerprint or face ID',
                trailing: Switch(
                  value: _biometricEnabled,
                  activeColor: heroGreen,
                  onChanged: _handleBiometricToggle,
                ),
              ),
            ],
          ]),

          const SizedBox(height: 18),

          // ── Notifications ──
          _buildSectionHeader('NOTIFICATIONS'),
          _buildSettingsCard([
            _buildSettingsTile(
              icon: Icons.notifications_none_rounded,
              title: 'Notification Settings',
              subtitle: 'Daily budget alerts & 9 PM wrap-up',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const NotificationSettingsScreen(),
                ),
              ),
            ),
            const _CardDivider(),
            _buildSettingsTile(
              icon: Icons.chat_bubble_outline_rounded,
              title: '9 PM Daily Boss Wrap-Up & Audit',
              subtitle:
                  'Interactive conversational evening audit & financial queries',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const DailyBossWrapUpScreen(),
                ),
              ),
            ),
          ]),

          const SizedBox(height: 18),

          // ── Data Management ──
          _buildSectionHeader('DATA & STORAGE'),
          _buildSettingsCard([
            _buildSettingsTile(
              icon: Icons.sync_rounded,
              title: 'Scan & Sync All SMS',
              subtitle: 'Scan inbox for bank & transaction SMS',
              onTap: () async {
                final smsService = SmsService();
                final hasPerm = await smsService.requestPermissions();
                if (!hasPerm) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'SMS permission required to scan messages',
                        ),
                      ),
                    );
                  }
                  return;
                }
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Scanning all SMS in inbox...'),
                    ),
                  );
                }
                await smsService.scanInbox();
                if (context.mounted) {
                  await Provider.of<TransactionProvider>(
                    context,
                    listen: false,
                  ).loadTransactions();
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('All SMS scanned and synced successfully!'),
                    ),
                  );
                }
              },
            ),
            const _CardDivider(),
            _buildSettingsTile(
              icon: Icons.backup_outlined,
              title: 'Backup & Restore',
              subtitle: 'Export or import offline SQLite database',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const BackupSettingsScreen()),
              ),
            ),
            const _CardDivider(),
            _buildSettingsTile(
              icon: Icons.receipt_long_outlined,
              title: 'Financial Year Export',
              subtitle:
                  'Export recorded income and expenses for a financial year',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const TaxExportScreen()),
              ),
            ),
            const _CardDivider(),
            _buildSettingsTile(
              icon: Icons.sms_failed_outlined,
              title: 'Unrecognized SMS Queue',
              subtitle: 'View raw messages that failed parsing',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const UnrecognizedSmsScreen(),
                ),
              ),
            ),
            const _CardDivider(),
            _buildSettingsTile(
              icon: Icons.delete_outline_rounded,
              title: 'Clear All Transactions',
              subtitle: 'Wipe all transaction history',
              isDestructive: true,
              onTap: _showClearDataDialog,
            ),
            const _CardDivider(),
            _buildSettingsTile(
              icon: Icons.delete_forever_outlined,
              title: 'Erase All DhanPath Data',
              subtitle: 'Transactions, rules, budgets, PIN and settings',
              isDestructive: true,
              onTap: _showEraseEverythingDialog,
            ),
          ]),

          const SizedBox(height: 18),

          // ── About & Privacy ──
          _buildSectionHeader('ABOUT'),
          _buildSettingsCard([
            _buildSettingsTile(
              icon: Icons.help_outline_rounded,
              title: 'Help & FAQ',
              subtitle: 'Local data, permissions, and store purchases',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const HelpFaqScreen()),
              ),
            ),
            const _CardDivider(),
            _buildSettingsTile(
              icon: Icons.privacy_tip_outlined,
              title: 'Privacy Policy',
              subtitle: 'How local data, permissions, and backups work',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const PrivacyPolicyScreen()),
              ),
            ),
            const _CardDivider(),
            _buildSettingsTile(
              icon: Icons.ios_share_rounded,
              title: 'Share DhanPath',
              subtitle: 'Send the Google Play link to someone',
              onTap: _shareDhanPath,
            ),
            const _CardDivider(),
            _buildSettingsTile(
              icon: Icons.star_outline_rounded,
              title: 'Rate DhanPath',
              subtitle: 'Open DhanPath on Google Play',
              onTap: _openPlayListing,
            ),
          ]),

          const SizedBox(height: 36),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
          color: Color(0xFF66605B),
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
        ),
      ),
    );
  }

  Widget _buildSettingsCard(List<Widget> children) {
    const cardBg = Color(0xFFFBFAF6);
    const borderColor = Color(0xFFD9D3C5);

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        border: Border.all(color: borderColor, width: 1.0),
      ),
      child: Column(children: children),
    );
  }

  Widget _buildSettingsTile({
    required IconData icon,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
    Widget? trailing,
    bool isDestructive = false,
  }) {
    const heroGreen = Color(0xFF14532D);
    const textDark = Color(0xFF1C1917);
    const textMuted = Color(0xFF66605B);
    const sageTint = Color(0xFFDEE7DF);

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              color: isDestructive ? const Color(0xFFFEE2E2) : sageTint,
              child: Center(
                child: Icon(
                  icon,
                  size: 20,
                  color: isDestructive ? const Color(0xFFDC2626) : heroGreen,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: isDestructive ? const Color(0xFFDC2626) : textDark,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 12, color: textMuted),
                  ),
                ],
              ),
            ),
            if (trailing != null)
              trailing
            else if (onTap != null)
              const Icon(
                Icons.chevron_right_rounded,
                color: textMuted,
                size: 20,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildThemeSelector() {
    const heroGreen = Color(0xFF14532D);
    const textDark = Color(0xFF1C1917);
    const textMuted = Color(0xFF66605B);
    const sageTint = Color(0xFFDEE7DF);

    return Consumer<ThemeProvider>(
      builder: (context, themeProvider, _) {
        final mode = themeProvider.themeMode;

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    color: sageTint,
                    child: const Center(
                      child: Icon(
                        Icons.palette_outlined,
                        size: 20,
                        color: heroGreen,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Appearance',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: textDark,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Choose light or dark aesthetic',
                        style: TextStyle(fontSize: 12, color: textMuted),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  _buildThemeOption(
                    'Auto',
                    ThemeMode.system,
                    mode == ThemeMode.system,
                    themeProvider,
                  ),
                  const SizedBox(width: 8),
                  _buildThemeOption(
                    'Light',
                    ThemeMode.light,
                    mode == ThemeMode.light,
                    themeProvider,
                  ),
                  const SizedBox(width: 8),
                  _buildThemeOption(
                    'Dark',
                    ThemeMode.dark,
                    mode == ThemeMode.dark,
                    themeProvider,
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildThemeOption(
    String label,
    ThemeMode mode,
    bool isSelected,
    ThemeProvider provider,
  ) {
    const heroGreen = Color(0xFF14532D);
    const cardBg = Color(0xFFFBFAF6);
    const textDark = Color(0xFF1C1917);
    const borderColor = Color(0xFFD9D3C5);

    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          provider.setThemeMode(mode);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? heroGreen : cardBg,
            border: Border.all(
              color: isSelected ? heroGreen : borderColor,
              width: 1.0,
            ),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: isSelected ? Colors.white : textDark,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CardDivider extends StatelessWidget {
  const _CardDivider();

  @override
  Widget build(BuildContext context) {
    return const Divider(height: 1, color: Color(0xFFD9D3C5));
  }
}
