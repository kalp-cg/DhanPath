import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'database_helper.dart';
import 'general_voice_service.dart';
import 'notification_service.dart';
import 'secure_storage_service.dart';

/// Removes sensitive data the app leaves on disk, and erases everything on
/// request. Nothing here touches the network.
class PrivacyService {
  static const _pushChannel = MethodChannel(
    'com.dhanpath.tracker/push_notifications',
  );

  /// Files the app writes to its cache to hand to the share sheet. CSV/PDF
  /// exports are plaintext copies of the whole ledger.
  static const sharedFilePrefixes = [
    'dhanpath_export_',
    'dhanpath_report_',
    'dhanpath_backup_',
  ];

  static bool isSharedExport(String fileName) =>
      sharedFilePrefixes.any(fileName.startsWith);

  /// Delete shared exports older than [olderThan] (the receiving app has had
  /// time to read them) and the copies file_picker keeps of imported bank
  /// statements and backups. Call at startup, when no import is running.
  static Future<int> sweepTemporaryFiles({
    Duration olderThan = const Duration(minutes: 30),
  }) async {
    var removed = 0;
    try {
      final dir = await getTemporaryDirectory();
      final cutoff = DateTime.now().subtract(olderThan);
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File || !isSharedExport(basename(entity.path))) continue;
        if ((await entity.lastModified()).isBefore(cutoff)) {
          await entity.delete();
          removed++;
        }
      }
    } catch (e) {
      debugPrint('Temp sweep failed: $e');
    }
    try {
      await FilePicker.platform.clearTemporaryFiles();
    } catch (_) {}
    return removed;
  }

  /// Permanently erase every piece of DhanPath data on this device:
  /// database, preferences, PIN and keys, queued notifications, scheduled
  /// reminders and cached files. The app must restart afterwards.
  static Future<void> eraseAllData() async {
    try {
      await NotificationService().cancelAllNotifications();
    } catch (_) {}
    try {
      await GeneralVoiceService().stopService();
    } catch (_) {}
    try {
      // Draining empties the native queue; the items are discarded.
      await _pushChannel.invokeMethod('drainPendingNotifications');
    } catch (_) {}

    await DatabaseHelper.instance.close();
    await deleteDatabase(join(await getDatabasesPath(), 'dhanpath.db'));

    await (await SharedPreferences.getInstance()).clear();
    await SecureStorageService().clearAll();
    await sweepTemporaryFiles(olderThan: Duration.zero);
  }
}
