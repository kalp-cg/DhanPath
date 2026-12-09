import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import '../services/backup_service.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../providers/transaction_provider.dart';

class BackupSettingsScreen extends StatefulWidget {
  const BackupSettingsScreen({super.key});

  @override
  State<BackupSettingsScreen> createState() => _BackupSettingsScreenState();
}

class _BackupSettingsScreenState extends State<BackupSettingsScreen> {
  final _backupService = BackupService();
  bool _isLoading = false;
  AutoBackupSchedule _schedule = AutoBackupSchedule.off;
  bool _hasAutoPass = false;
  DateTime? _lastAutoRun;
  List<File> _snapshots = const [];

  @override
  void initState() {
    super.initState();
    _loadScheduleState();
  }

  Future<void> _loadScheduleState() async {
    try {
      final schedule = await _backupService.getAutoBackupSchedule();
      final hasPass = await _backupService.hasAutoBackupPassphrase();
      final lastRun = await _backupService.getLastAutoBackupTime();
      final snaps = await _backupService.listLocalAutoBackups();
      if (!mounted) return;
      setState(() {
        _schedule = schedule;
        _hasAutoPass = hasPass;
        _lastAutoRun = lastRun;
        _snapshots = snaps;
      });
    } catch (_) {}
  }

  Future<void> _changeSchedule(AutoBackupSchedule next) async {
    if (next == _schedule) return;
    if (next != AutoBackupSchedule.off && !_hasAutoPass) {
      final pwd = await _requestBackupPassphrase(confirm: true);
      if (pwd == null || !mounted) return;
      await _backupService.setAutoBackupPassphrase(pwd);
    }
    await _backupService.setAutoBackupSchedule(next);
    await _loadScheduleState();
  }

  Future<void> _runSnapshotNow() async {
    if (!_hasAutoPass) {
      final pwd = await _requestBackupPassphrase(confirm: true);
      if (pwd == null || !mounted) return;
      await _backupService.setAutoBackupPassphrase(pwd);
    }
    _showLoading('Creating encrypted local snapshot...');
    try {
      await _backupService.createLocalAutoBackupSnapshot();
      await _loadScheduleState();
      if (mounted) {
        _showBackupMessage('Encrypted local snapshot saved (last 5 retained).');
      }
    } catch (e) {
      if (mounted) _showBackupMessage('Snapshot failed: $e');
    } finally {
      _hideLoading();
    }
  }

  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);
  static const sageTint = Color(0xFFDEE7DF);

  void _showLoading(String message) {
    setState(() => _isLoading = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 1),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      ),
    );
  }

  void _hideLoading() {
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _exportCsv() async {
    _showLoading('Generating CSV export...');
    try {
      await _backupService.exportTransactionsToCsv();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Export ready! Choose where to save it.'),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to export: $e'),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
          ),
        );
      }
    } finally {
      _hideLoading();
    }
  }

  Future<void> _createBackup() async {
    final passphrase = await _requestBackupPassphrase(confirm: true);
    if (passphrase == null || !mounted) return;

    _showLoading('Encrypting database backup...');
    try {
      await _backupService.createDatabaseBackup(passphrase);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Encrypted backup ready. Keep its password somewhere safe.',
            ),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
          ),
        );
      }
    } catch (error) {
      debugPrint('DhanPath backup creation failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not create the encrypted backup.'),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
          ),
        );
      }
    } finally {
      _hideLoading();
    }
  }

  Future<void> _restoreBackup() async {
    File? file;
    try {
      file = await _backupService.pickDatabaseBackup();
    } catch (error) {
      debugPrint('DhanPath backup picker failed: $error');
      if (mounted) _showBackupMessage('Could not open the selected backup.');
      return;
    }
    if (file == null || !mounted) return;

    bool passwordProtected;
    try {
      passwordProtected = await _backupService.isPasswordProtectedBackup(file);
    } catch (error) {
      debugPrint('DhanPath backup inspection failed: $error');
      if (mounted) _showBackupMessage('Could not read the selected backup.');
      return;
    }

    final passphrase = passwordProtected
        ? await _requestBackupPassphrase(confirm: false)
        : null;
    if (!mounted || (passwordProtected && passphrase == null)) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: cardBg,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        title: const Text(
          'RESTORE BACKUP?',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
            color: Color(0xFFDC2626),
          ),
        ),
        content: Text(
          passwordProtected
              ? 'This replaces your current DhanPath data with the selected encrypted backup. The backup is checked before it is restored.'
              : 'This older .db file is unencrypted. Restore it only if you trust where it came from. Your current DhanPath data will be replaced.',
          style: const TextStyle(color: textDark, fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(
              'CANCEL',
              style: TextStyle(color: textMuted, fontWeight: FontWeight.w700),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.zero,
              ),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'OVERWRITE DATA',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );

    if (!mounted || confirm != true) return;

    final transactions = context.read<TransactionProvider>();
    _showLoading('Restoring from backup...');
    try {
      final success = await _backupService.restoreDatabaseBackup(
        file,
        passphrase: passphrase,
      );
      if (success) {
        await transactions.loadTransactions();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Restore successful! App data updated.'),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
            ),
          );
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Backup could not be restored. Check the file and password.',
              ),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
            ),
          );
        }
      }
    } catch (error) {
      debugPrint('DhanPath backup restore failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not restore this backup.'),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
          ),
        );
      }
    } finally {
      _hideLoading();
    }
  }

  Future<String?> _requestBackupPassphrase({required bool confirm}) async {
    final passwordController = TextEditingController();
    final confirmationController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    try {
      return await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: cardBg,
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
          title: Text(
            confirm ? 'Protect backup' : 'Unlock backup',
            style: const TextStyle(
              color: textDark,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: passwordController,
                    autofocus: true,
                    obscureText: true,
                    textInputAction: confirm
                        ? TextInputAction.next
                        : TextInputAction.done,
                    decoration: const InputDecoration(
                      labelText: 'Backup password',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.zero,
                      ),
                    ),
                    validator: (value) => (value ?? '').runes.length < 12
                        ? 'Use at least 12 characters.'
                        : null,
                  ),
                  if (confirm) ...[
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: confirmationController,
                      obscureText: true,
                      textInputAction: TextInputAction.done,
                      decoration: const InputDecoration(
                        labelText: 'Confirm password',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.zero,
                        ),
                      ),
                      validator: (value) => value != passwordController.text
                          ? 'Passwords do not match.'
                          : null,
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    confirm
                        ? 'DhanPath cannot recover this password. Save it separately from the backup file.'
                        : 'Enter the password used when this backup was created.',
                    style: const TextStyle(
                      color: textMuted,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('CANCEL'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: heroGreen,
                foregroundColor: Colors.white,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.zero,
                ),
              ),
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.pop(dialogContext, passwordController.text);
                }
              },
              child: Text(confirm ? 'CREATE BACKUP' : 'UNLOCK'),
            ),
          ],
        ),
      );
    } finally {
      passwordController.dispose();
      confirmationController.dispose();
    }
  }

  void _showBackupMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        title: const Text(
          'Backup & Restore',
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
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardBg,
                  border: Border.all(color: borderColor, width: 1.0),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'LOCAL DATA & MANUAL TRANSFER',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: heroGreen,
                        letterSpacing: 0.8,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Financial records stay in DhanPath on this device. Database backups are encrypted with your password before sharing. CSV and PDF exports are readable files, so choose their destination carefully.',
                      style: TextStyle(
                        color: textMuted,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              const Text(
                'EXPORTS & SPREADSHEETS',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: textMuted,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 10),

              _buildTile(
                icon: Icons.table_chart_outlined,
                title: 'Export to CSV',
                subtitle: 'Download spreadsheet for Excel or Google Sheets',
                onTap: _exportCsv,
              ),

              const SizedBox(height: 20),

              const Text(
                'PASSWORD-PROTECTED BACKUP',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: textMuted,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 10),

              _buildTile(
                icon: Icons.save_alt_rounded,
                title: 'Create Encrypted Backup',
                subtitle: 'Create a password-protected .dhanpath file',
                onTap: _createBackup,
              ),
              const SizedBox(height: 10),
              _buildTile(
                icon: Icons.restore_rounded,
                title: 'Restore Backup',
                subtitle: 'Restore .dhanpath files or older .db backups',
                onTap: _restoreBackup,
              ),

              const SizedBox(height: 20),

              const Text(
                'SCHEDULED LOCAL SNAPSHOTS',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: textMuted,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cardBg,
                  border: Border.all(color: borderColor, width: 1.0),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: AutoBackupSchedule.values.map((opt) {
                        final selected = opt == _schedule;
                        final label = switch (opt) {
                          AutoBackupSchedule.off => 'OFF',
                          AutoBackupSchedule.daily => 'DAILY',
                          AutoBackupSchedule.weekly => 'WEEKLY',
                        };
                        return Expanded(
                          child: InkWell(
                            onTap: () => _changeSchedule(opt),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              color: selected ? heroGreen : canvasBg,
                              alignment: Alignment.center,
                              child: Text(
                                label,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: selected ? Colors.white : textDark,
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _schedule == AutoBackupSchedule.off
                          ? 'Turn on Daily or Weekly encrypted local snapshots stored inside app private files (last 5 kept).'
                          : _lastAutoRun != null
                          ? 'Last auto-snapshot: ${DateFormat('dd MMM yyyy, HH:mm').format(_lastAutoRun!)}'
                          : 'Scheduled ${_schedule.name} backup ready on next launch.',
                      style: const TextStyle(fontSize: 12, color: textMuted),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: heroGreen,
                          side: const BorderSide(color: heroGreen),
                          shape: const RoundedRectangleBorder(
                            borderRadius: BorderRadius.zero,
                          ),
                        ),
                        onPressed: _runSnapshotNow,
                        icon: const Icon(Icons.bolt_rounded, size: 17),
                        label: const Text(
                          'RUN LOCAL SNAPSHOT NOW',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_snapshots.isNotEmpty) ...[
                const SizedBox(height: 12),
                ..._snapshots.map((snap) {
                  final stat = snap.statSync();
                  final kb = (stat.size / 1024).toStringAsFixed(1);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Material(
                      color: cardBg,
                      shape: const Border.fromBorderSide(
                        BorderSide(color: borderColor),
                      ),
                      child: ListTile(
                        dense: true,
                        title: Text(
                          p.basename(snap.path),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: textDark,
                          ),
                        ),
                        subtitle: Text(
                          '$kb KB · ${DateFormat('dd MMM, HH:mm').format(stat.modified)}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: textMuted,
                          ),
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.share_outlined, size: 18),
                          color: heroGreen,
                          onPressed: () =>
                              Share.shareXFiles([XFile(snap.path)]),
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ],
          ),
          if (_isLoading)
            Container(
              color: Colors.black26,
              child: const Center(
                child: CircularProgressIndicator(color: heroGreen),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: cardBg,
      shape: const Border.fromBorderSide(
        BorderSide(color: borderColor, width: 1.0),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        leading: Container(
          width: 40,
          height: 40,
          color: sageTint,
          child: Icon(icon, color: heroGreen, size: 20),
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 15,
            color: textDark,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(color: textMuted, fontSize: 12),
        ),
        trailing: const Icon(
          Icons.arrow_forward_ios_rounded,
          size: 14,
          color: textMuted,
        ),
        onTap: onTap,
      ),
    );
  }
}
