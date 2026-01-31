import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import '../screens/manage_accounts_screen.dart';
import '../screens/subscriptions_screen.dart';
import '../widgets/export_dialog.dart';
import 'package:provider/provider.dart';
import '../providers/theme_provider.dart';
import '../providers/transaction_provider.dart';
import '../services/backup_service.dart';
import '../services/secure_storage_service.dart';
import '../screens/manage_categories_screen.dart';
import '../screens/rules_screen.dart';
import '../screens/unrecognized_sms_screen.dart';
import '../screens/app_lock_screen.dart';
import '../screens/help_faq_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _appLockEnabled = false;
  bool _biometricEnabled = false;
  bool _biometricAvailable = false;
  bool _isLoadingLock = true;
  final _secureStorage = SecureStorageService();

  @override
  void initState() {
    super.initState();
    _loadAppLockState();
  }

  Future<void> _loadAppLockState() async {
    final enabled = await _secureStorage.isAppLockEnabled();
    final biometricEnabled = await _secureStorage.isBiometricEnabled();

    // Check if biometric is available on device
    bool bioAvailable = false;
    try {
      final localAuth = LocalAuthentication();
      bioAvailable =
          await localAuth.canCheckBiometrics ||
          await localAuth.isDeviceSupported();
    } catch (_) {}

    if (mounted) {
      setState(() {
        _appLockEnabled = enabled;
        _biometricEnabled = biometricEnabled;
        _biometricAvailable = bioAvailable;
        _isLoadingLock = false;
      });
    }
  }

  Future<void> _handleAppLockToggle(bool enable) async {
    if (enable) {
      // Navigate to AppLockScreen to set up PIN
      final result = await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => const AppLockScreen(isSettingUp: true),
        ),
      );

      if (result == true) {
        // PIN was set successfully
        await _secureStorage.setAppLockEnabled(true);
        setState(() => _appLockEnabled = true);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('App Lock enabled successfully!')),
          );
        }
      }
    } else {
      // Verify current PIN before disabling
      final verified = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => const AppLockScreen(isSettingUp: false),
        ),
      );

      if (verified == true) {
        // Disable app lock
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Settings'),
        backgroundColor: isDark ? const Color(0xFF1A1A1A) : Colors.white,
        elevation: 0,
      ),
      body: ListView(
        children: [
          const SizedBox(height: 8),
          _buildSection('Account Management'),
          _buildTile(
            context,
            icon: Icons.auto_fix_high,
            title: 'Automation Rules',
            subtitle: 'Auto-categorize transactions',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const RulesScreen()),
            ),
          ),
          _buildTile(
            context,
            icon: Icons.sms_failed_outlined,
            title: 'Unrecognized SMS',
            subtitle: 'View SMS that failed parsing',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const UnrecognizedSmsScreen()),
            ),
          ),
          _buildTile(
            context,
            icon: Icons.category_outlined,
            title: 'Categories',
            subtitle: 'Manage expense & income categories',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ManageCategoriesScreen()),
            ),
          ),
          _buildTile(
            context,
            icon: Icons.account_balance,
            title: 'Manage Accounts',
            subtitle: 'Add and manage your bank accounts',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ManageAccountsScreen()),
            ),
          ),

          const SizedBox(height: 16),
          _buildSection('Data'),
          _buildTile(
            context,
            icon: Icons.file_download,
            title: 'Export Transactions',
            subtitle: 'Export to CSV or PDF',
            onTap: () {
              showDialog(
                context: context,
                builder: (context) => const ExportDialog(),
              );
            },
          ),
          _buildTile(
            context,
            icon: Icons.backup_outlined,
            title: 'Backup Data',
            subtitle: 'Save a copy of your data',
            onTap: () async {
              try {
                await BackupService().createBackup();
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text('Backup failed: $e')));
                }
              }
            },
          ),
          _buildTile(
            context,
            icon: Icons.restore_outlined,
            title: 'Restore Data',
            subtitle: 'Restore from a backup file',
            onTap: () async {
              try {
                bool success = await BackupService().restoreBackup();
                if (success && mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Restore successful! Restarting app recommended.',
                      ),
                    ),
                  );
                  Provider.of<TransactionProvider>(
                    context,
                    listen: false,
                  ).loadTransactions();
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text('Restore failed: $e')));
                }
              }
            },
          ),
          _buildTile(
            context,
            icon: Icons.delete_forever_outlined,
            title: 'Clear All Transactions',
            subtitle: 'Delete all data and rescan inbox',
            textColor: Colors.red,
            onTap: () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Clear All Transactions?'),
                  content: const Text(
                    'This will delete ALL transactions from the app. '
                    'You can then scan your inbox to re-import them with improved parsing.\n\n'
                    'This action cannot be undone!',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Cancel'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(context, true),
                      style: TextButton.styleFrom(foregroundColor: Colors.red),
                      child: const Text('Clear All'),
                    ),
                  ],
                ),
              );

              if (confirmed == true && mounted) {
                try {
                  // Clear all transactions
                  await Provider.of<TransactionProvider>(
                    context,
                    listen: false,
                  ).clearAllTransactions();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'All transactions cleared! Go to Scan Inbox to re-import.',
                        ),
                      ),
                    );
                  }
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Error clearing data: $e')),
                    );
                  }
                }
              }
            },
          ),

          const SizedBox(height: 16),
          _buildSection('Preferences'),
          _buildTile(
            context,
            icon: Icons.dark_mode_outlined,
            title: 'Theme',
            subtitle: 'Choose app appearance',
            trailing: Consumer<ThemeProvider>(
              builder: (context, themeProvider, child) {
                return DropdownButton<ThemeMode>(
                  value: themeProvider.themeMode,
                  underline: const SizedBox(),
                  onChanged: (ThemeMode? newValue) {
                    if (newValue != null) {
                      themeProvider.setThemeMode(newValue);
                    }
                  },
                  items: const [
                    DropdownMenuItem(
                      value: ThemeMode.system,
                      child: Text('System'),
                    ),
                    DropdownMenuItem(
                      value: ThemeMode.light,
                      child: Text('Light'),
                    ),
                    DropdownMenuItem(
                      value: ThemeMode.dark,
                      child: Text('Dark'),
                    ),
                  ],
                );
              },
            ),
          ),
          _buildTile(
            context,
            icon: Icons.lock_outline,
            title: 'App Lock',
            subtitle: _appLockEnabled
                ? 'PIN enabled - Tap to disable'
                : 'PIN or fingerprint security',
            trailing: _isLoadingLock
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Switch(
                    value: _appLockEnabled,
                    activeColor: const Color(0xFF1976D2),
                    onChanged: _handleAppLockToggle,
                  ),
          ),

          // Biometric toggle (only show if app lock is enabled and biometric available)
          if (_appLockEnabled && _biometricAvailable)
            _buildTile(
              context,
              icon: Icons.fingerprint,
              title: 'Fingerprint Unlock',
              subtitle: 'Use fingerprint to unlock app',
              trailing: Switch(
                value: _biometricEnabled,
                activeColor: const Color(0xFF1976D2),
                onChanged: (val) async {
                  await _secureStorage.setBiometricEnabled(val);
                  setState(() => _biometricEnabled = val);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          val
                              ? 'Fingerprint unlock enabled'
                              : 'Fingerprint unlock disabled',
                        ),
                      ),
                    );
                  }
                },
              ),
            ),
          const SizedBox(height: 16),
          _buildSection('About'),
          _buildTile(
            context,
            icon: Icons.info_outline,
            title: 'Version',
            subtitle: '1.0.0',
          ),
          _buildTile(
            context,
            icon: Icons.help_outline,
            title: 'Help & FAQ',
            subtitle: 'Get help using PennyWise',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const HelpFaqScreen()),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSection(String title) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: theme.textTheme.bodySmall?.color ?? const Color(0xFF757575),
        ),
      ),
    );
  }

  Widget _buildTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    String? subtitle,
    VoidCallback? onTap,
    Widget? trailing,
    Color? textColor,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final titleColor = textColor ?? theme.textTheme.bodyLarge?.color;
    final iconColor = textColor ?? const Color(0xFF1976D2);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: isDark ? Border.all(color: Colors.white10) : null,
      ),
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: (textColor ?? const Color(0xFF1976D2)).withOpacity(
              isDark ? 0.2 : 0.1,
            ),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: iconColor, size: 20),
        ),
        title: Text(
          title,
          style: TextStyle(fontWeight: FontWeight.w500, color: titleColor),
        ),
        subtitle: subtitle != null
            ? Text(
                subtitle,
                style: TextStyle(
                  fontSize: 12,
                  color: theme.textTheme.bodySmall?.color,
                ),
              )
            : null,
        trailing:
            trailing ??
            (onTap != null
                ? Icon(
                    Icons.chevron_right,
                    color: theme.textTheme.bodySmall?.color,
                  )
                : null),
        onTap: onTap,
      ),
    );
  }
}
