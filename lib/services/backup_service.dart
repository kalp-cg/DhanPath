import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'backup_cipher.dart';
import 'backup_snapshot.dart';
import 'database_helper.dart';
import 'export_service.dart';

enum AutoBackupSchedule { off, daily, weekly }

class BackupService {
  static const _prefAutoSchedule = 'auto_backup_schedule';
  static const _prefAutoLastRun = 'auto_backup_last_run';
  static const _secureAutoPassphraseKey = 'auto_backup_passphrase_v1';

  final DatabaseHelper _dbHelper = DatabaseHelper.instance;
  final BackupCipher _cipher = BackupCipher();
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  Future<Uint8List> _buildEncryptedSnapshotBytes(String passphrase) async {
    if (passphrase.runes.length < BackupCipher.minimumPassphraseLength) {
      throw ArgumentError('Use at least 12 characters for a backup password.');
    }

    final databaseDirectory = await getDatabasesPath();
    final databasePath = join(databaseDirectory, 'dhanpath.db');
    final databaseFile = File(databasePath);
    if (!await databaseFile.exists()) {
      throw StateError('DhanPath database is not available.');
    }

    final database = await _dbHelper.database;
    final snapshot = await database.transaction((transaction) async {
      final integrity = await transaction.rawQuery('PRAGMA integrity_check');
      if (integrity.isEmpty || integrity.first.values.first != 'ok') {
        throw StateError('DhanPath database integrity check failed.');
      }

      final walFile = File('$databasePath-wal');
      final databaseLength = await databaseFile.length();
      final walLength = await walFile.exists() ? await walFile.length() : 0;
      if (databaseLength + walLength + 21 > BackupCipher.maxPlaintextBytes) {
        throw StateError('DhanPath data is too large to back up in one file.');
      }

      final databaseBytes = await databaseFile.readAsBytes();
      final walBytes = await walFile.exists()
          ? await walFile.readAsBytes()
          : const <int>[];
      final attachments = await _collectReceiptAttachments(
        transaction,
        baseUsedBytes: databaseBytes.length + walBytes.length + 128,
      );
      return BackupSnapshot.encode(databaseBytes, walBytes, attachments);
    }, exclusive: true);

    return _cipher.encrypt(snapshot, passphrase);
  }

  static const _receiptManifestKey = '__receipt_manifest.json';

  Future<Map<String, List<int>>> _collectReceiptAttachments(
    DatabaseExecutor db, {
    required int baseUsedBytes,
  }) async {
    final paths = <String>{};
    try {
      final txnRows = await db.rawQuery(
        "SELECT receipt_path FROM transactions WHERE is_deleted = 0 AND receipt_path IS NOT NULL AND receipt_path != ''",
      );
      for (final row in txnRows) {
        final p = (row['receipt_path'] ?? '').toString().trim();
        if (p.isNotEmpty) paths.add(p);
      }
    } catch (_) {}
    try {
      final rcptRows = await db.rawQuery(
        "SELECT image_path FROM receipts WHERE image_path IS NOT NULL AND image_path != ''",
      );
      for (final row in rcptRows) {
        final p = (row['image_path'] ?? '').toString().trim();
        if (p.isNotEmpty) paths.add(p);
      }
    } catch (_) {}

    if (paths.isEmpty) return const {};

    final attachments = <String, List<int>>{};
    final manifest = <String, String>{};
    final usedNames = <String>{};
    var remainingBudget = BackupCipher.maxPlaintextBytes - baseUsedBytes - 4096;
    var index = 0;

    for (final originalPath in paths) {
      final file = File(originalPath);
      if (!await file.exists()) continue;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) continue;
      var archiveName = basename(originalPath);
      if (archiveName.isEmpty ||
          archiveName == _receiptManifestKey ||
          usedNames.contains(archiveName)) {
        archiveName = '${index}_$archiveName';
      }
      index++;
      final entryOverhead = 2 + utf8.encode(archiveName).length + 8 + bytes.length;
      if (entryOverhead > remainingBudget) continue;
      remainingBudget -= entryOverhead;
      usedNames.add(archiveName);
      attachments[archiveName] = bytes;
      manifest[originalPath] = archiveName;
    }

    if (manifest.isEmpty) return const {};
    attachments[_receiptManifestKey] = utf8.encode(jsonEncode(manifest));
    return attachments;
  }

  Future<void> createDatabaseBackup(String passphrase) async {
    final encrypted = await _buildEncryptedSnapshotBytes(passphrase);
    final temporaryDirectory = await getTemporaryDirectory();
    final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final output = File(
      join(
        temporaryDirectory.path,
        'dhanpath_backup_${timestamp}_'
        '${DateTime.now().microsecondsSinceEpoch}.dhanpath',
      ),
    );
    await output.writeAsBytes(encrypted, flush: true);
    await Share.shareXFiles(
      [XFile(output.path, mimeType: 'application/vnd.dhanpath.backup')],
      text: 'Password-protected DhanPath backup. Keep the password separately.',
    );
  }

  static AutoBackupSchedule parseSchedule(String? raw) => switch (raw) {
    'daily' => AutoBackupSchedule.daily,
    'weekly' => AutoBackupSchedule.weekly,
    _ => AutoBackupSchedule.off,
  };

  static bool isBackupDue(
    AutoBackupSchedule schedule,
    DateTime? lastRun,
    DateTime now,
  ) {
    if (schedule == AutoBackupSchedule.off) return false;
    if (lastRun == null) return true;
    final elapsed = now.difference(lastRun);
    return switch (schedule) {
      AutoBackupSchedule.daily => elapsed >= const Duration(hours: 24),
      AutoBackupSchedule.weekly => elapsed >= const Duration(days: 7),
      AutoBackupSchedule.off => false,
    };
  }

  Future<AutoBackupSchedule> getAutoBackupSchedule() async {
    final prefs = await SharedPreferences.getInstance();
    return parseSchedule(prefs.getString(_prefAutoSchedule));
  }

  Future<void> setAutoBackupSchedule(AutoBackupSchedule schedule) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefAutoSchedule, schedule.name);
  }

  Future<DateTime?> getLastAutoBackupTime() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefAutoLastRun);
    return raw != null ? DateTime.tryParse(raw) : null;
  }

  Future<bool> hasAutoBackupPassphrase() async {
    try {
      final v = await _secureStorage.read(key: _secureAutoPassphraseKey);
      return v != null && v.runes.length >= BackupCipher.minimumPassphraseLength;
    } catch (_) {
      return false;
    }
  }

  Future<void> setAutoBackupPassphrase(String passphrase) async {
    if (passphrase.runes.length < BackupCipher.minimumPassphraseLength) {
      throw ArgumentError('Use at least 12 characters for a backup password.');
    }
    await _secureStorage.write(
      key: _secureAutoPassphraseKey,
      value: passphrase,
    );
  }

  Future<void> clearAutoBackupPassphrase() async {
    try {
      await _secureStorage.delete(key: _secureAutoPassphraseKey);
    } catch (_) {}
  }

  Future<Directory> _autoBackupDir(Directory? override) async {
    final dir = override ??
        Directory(join((await getApplicationDocumentsDirectory()).path, 'auto_backups'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<List<File>> listLocalAutoBackups({Directory? directoryOverride}) async {
    final dir = directoryOverride ??
        Directory(join((await getApplicationDocumentsDirectory()).path, 'auto_backups'));
    if (!await dir.exists()) return const [];
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => extension(f.path).toLowerCase() == '.dhanpath')
        .toList();
    files.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    return files;
  }

  Future<File> createLocalAutoBackupSnapshot({
    String? passphraseOverride,
    Directory? directoryOverride,
    DateTime? now,
    int retainCount = 5,
  }) async {
    final pass = passphraseOverride ??
        await _secureStorage.read(key: _secureAutoPassphraseKey);
    if (pass == null || pass.runes.length < BackupCipher.minimumPassphraseLength) {
      throw StateError('Auto-backup password is not configured.');
    }

    final refNow = now ?? DateTime.now();
    final encrypted = await _buildEncryptedSnapshotBytes(pass);
    final dir = await _autoBackupDir(directoryOverride);
    final ts = DateFormat('yyyyMMdd_HHmmss').format(refNow);
    final file = File(
      join(dir.path, 'dhanpath_auto_${ts}_${refNow.microsecondsSinceEpoch}.dhanpath'),
    );
    await file.writeAsBytes(encrypted, flush: true);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefAutoLastRun, refNow.toIso8601String());

    final all = await listLocalAutoBackups(directoryOverride: dir);
    if (all.length > retainCount) {
      for (final stale in all.skip(retainCount)) {
        try {
          if (await stale.exists()) await stale.delete();
        } catch (_) {}
      }
    }
    return file;
  }

  Future<bool> runScheduledBackupIfDue({
    String? passphraseOverride,
    Directory? directoryOverride,
    DateTime? now,
  }) async {
    try {
      final refNow = now ?? DateTime.now();
      final schedule = await getAutoBackupSchedule();
      final lastRun = await getLastAutoBackupTime();
      if (!isBackupDue(schedule, lastRun, refNow)) return false;

      if (passphraseOverride == null && !await hasAutoBackupPassphrase()) {
        return false;
      }
      await createLocalAutoBackupSnapshot(
        passphraseOverride: passphraseOverride,
        directoryOverride: directoryOverride,
        now: refNow,
      );
      return true;
    } catch (e) {
      debugPrint('Scheduled local auto-backup skipped: $e');
      return false;
    }
  }

  Future<File?> pickDatabaseBackup() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['dhanpath', 'db'],
    );
    final path = result?.files.single.path;
    if (path == null) return null;
    return File(path);
  }

  Future<bool> isPasswordProtectedBackup(File file) async {
    if (!await file.exists()) return false;
    if (extension(file.path).toLowerCase() == '.dhanpath') return true;
    final handle = await file.open();
    try {
      return _cipher.hasHeader(await handle.read(5));
    } finally {
      await handle.close();
    }
  }

  Future<bool> restoreDatabaseBackup(
    File backupFile, {
    String? passphrase,
    Directory? receiptsDirOverride,
  }) async {
    File? candidateFile;
    File? candidateWalFile;
    try {
      if (!await backupFile.exists()) return false;
      final fileLength = await backupFile.length();
      if (fileLength < 16 ||
          fileLength > BackupCipher.maxPlaintextBytes + 128) {
        return false;
      }

      final contents = await backupFile.readAsBytes();
      late Uint8List databaseBytes;
      Uint8List? walBytes;
      Map<String, Uint8List> attachments = const {};

      if (_cipher.hasHeader(contents)) {
        if (passphrase == null) return false;
        final snapshotBytes = await _cipher.decrypt(contents, passphrase);
        if (!BackupSnapshot.hasHeader(snapshotBytes)) return false;
        final snapshot = BackupSnapshot.decodeBundle(snapshotBytes);
        databaseBytes = snapshot.database;
        walBytes = snapshot.wal;
        attachments = snapshot.attachments;
      } else if (_isSqliteDatabase(contents)) {
        // Earlier DhanPath versions created plain .db backup files.
        databaseBytes = Uint8List.fromList(contents);
      } else {
        return false;
      }

      if (!_isSqliteDatabase(databaseBytes) ||
          (walBytes != null && !_isSqliteWal(walBytes))) {
        return false;
      }

      final temporaryDirectory = await getTemporaryDirectory();
      final candidateBase = join(
        temporaryDirectory.path,
        'dhanpath_restore_${DateTime.now().microsecondsSinceEpoch}.db',
      );
      candidateFile = File(candidateBase);
      candidateWalFile = File('$candidateBase-wal');
      await candidateFile.writeAsBytes(databaseBytes, flush: true);
      if (walBytes != null) {
        await candidateWalFile.writeAsBytes(walBytes, flush: true);
      }
      if (!await _isValidDatabase(candidateBase)) return false;

      if (attachments.isNotEmpty) {
        final restoredDb = await _restoreReceiptsAndRewriteCandidate(
          candidateBase,
          attachments: attachments,
          receiptsDirOverride: receiptsDirOverride,
        );
        databaseBytes = restoredDb.$1;
        walBytes = restoredDb.$2;
      }

      return await _replaceDatabase(
        databaseBytes: databaseBytes,
        walBytes: walBytes,
      );
    } catch (error) {
      debugPrint('DhanPath backup restore failed: $error');
      return false;
    } finally {
      await _deleteIfExists(candidateFile);
      await _deleteIfExists(candidateWalFile);
      if (candidateFile != null) {
        await _deleteIfExists(File('${candidateFile.path}-shm'));
        await _deleteIfExists(File('${candidateFile.path}-journal'));
      }
    }
  }

  Future<(Uint8List, Uint8List?)> _restoreReceiptsAndRewriteCandidate(
    String candidatePath, {
    required Map<String, Uint8List> attachments,
    Directory? receiptsDirOverride,
  }) async {
    final receiptsDir = receiptsDirOverride ??
        Directory(join((await getApplicationDocumentsDirectory()).path, 'receipts'));
    if (!await receiptsDir.exists()) {
      await receiptsDir.create(recursive: true);
    }

    final restoredByArchive = <String, String>{};
    for (final entry in attachments.entries) {
      if (entry.key == _receiptManifestKey) continue;
      final safeName = basename(entry.key);
      if (safeName.isEmpty) continue;
      final dest = File(join(receiptsDir.path, safeName));
      await dest.writeAsBytes(entry.value, flush: true);
      restoredByArchive[entry.key] = dest.path;
      restoredByArchive[safeName] = dest.path;
    }

    final pathMap = <String, String>{};
    final manifestBytes = attachments[_receiptManifestKey];
    if (manifestBytes != null) {
      try {
        final decoded = jsonDecode(utf8.decode(manifestBytes));
        if (decoded is Map) {
          for (final entry in decoded.entries) {
            final newPath = restoredByArchive[entry.value.toString()];
            if (newPath != null) {
              pathMap[entry.key.toString()] = newPath;
            }
          }
        }
      } catch (_) {}
    }

    Database? candidate;
    try {
      candidate = await openDatabase(candidatePath, singleInstance: false);
      try {
        final txnRows = await candidate.rawQuery(
          "SELECT id, receipt_path FROM transactions WHERE receipt_path IS NOT NULL AND receipt_path != ''",
        );
        for (final row in txnRows) {
          final oldPath = (row['receipt_path'] ?? '').toString();
          final newPath = pathMap[oldPath] ?? restoredByArchive[basename(oldPath)];
          if (newPath != null && newPath != oldPath) {
            await candidate.update(
              'transactions',
              {'receipt_path': newPath},
              where: 'id = ?',
              whereArgs: [row['id']],
            );
          }
        }
      } catch (_) {}
      try {
        final rcptRows = await candidate.rawQuery(
          "SELECT id, image_path FROM receipts WHERE image_path IS NOT NULL AND image_path != ''",
        );
        for (final row in rcptRows) {
          final oldPath = (row['image_path'] ?? '').toString();
          final newPath = pathMap[oldPath] ?? restoredByArchive[basename(oldPath)];
          if (newPath != null && newPath != oldPath) {
            await candidate.update(
              'receipts',
              {'image_path': newPath},
              where: 'id = ?',
              whereArgs: [row['id']],
            );
          }
        }
      } catch (_) {}
    } finally {
      await candidate?.close();
    }

    final candidateFile = File(candidatePath);
    final candidateWalFile = File('$candidatePath-wal');
    final dbBytes = await candidateFile.readAsBytes();
    final walBytes =
        await candidateWalFile.exists() ? await candidateWalFile.readAsBytes() : null;
    return (dbBytes, walBytes);
  }

  Future<bool> _isValidDatabase(String path) async {
    Database? candidate;
    try {
      candidate = await openDatabase(path, singleInstance: false);
      final integrity = await candidate.rawQuery('PRAGMA integrity_check');
      if (integrity.isEmpty || integrity.first.values.first != 'ok') {
        return false;
      }

      final versionRows = await candidate.rawQuery('PRAGMA user_version');
      final version = (versionRows.first.values.first as num).toInt();
      if (version > DatabaseHelper.schemaVersion) return false;

      final transactionTable = await candidate.rawQuery(
        "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?",
        ['transactions'],
      );
      if (transactionTable.isEmpty) return false;

      final columns = await _transactionColumns(candidate);
      return columns.containsAll(const {
        'id',
        'amount',
        'merchant_name',
        'category',
        'type',
        'date',
      });
    } catch (error) {
      debugPrint('DhanPath backup validation failed: $error');
      return false;
    } finally {
      await candidate?.close();
    }
  }

  Future<bool> _replaceDatabase({
    required List<int> databaseBytes,
    required List<int>? walBytes,
  }) async {
    final directory = await getDatabasesPath();
    final databasePath = join(directory, 'dhanpath.db');
    final databaseFile = File(databasePath);
    final walFile = File('$databasePath-wal');
    final safetyPath =
        '$databasePath.safety-${DateTime.now().microsecondsSinceEpoch}';
    final safetyFile = File(safetyPath);
    final safetyWalFile = File('$safetyPath-wal');
    var hasSafetyCopy = false;

    try {
      await _dbHelper.close();
      if (await databaseFile.exists()) {
        await databaseFile.copy(safetyPath);
        hasSafetyCopy = true;
      }
      if (await walFile.exists()) {
        await walFile.copy(safetyWalFile.path);
      }

      await _deleteDatabaseSidecars(databasePath);
      await databaseFile.writeAsBytes(databaseBytes, flush: true);
      if (walBytes != null) {
        await walFile.writeAsBytes(walBytes, flush: true);
      }

      final restored = await _dbHelper.database;
      if (!await _databaseIsHealthy(restored)) {
        throw StateError('Restored DhanPath database failed validation.');
      }

      await _deleteIfExists(safetyFile);
      await _deleteIfExists(safetyWalFile);
      return true;
    } catch (error) {
      debugPrint('DhanPath restore swap failed: $error');
      try {
        await _dbHelper.close();
        await _deleteDatabaseSidecars(databasePath);
        if (hasSafetyCopy && await safetyFile.exists()) {
          await safetyFile.copy(databasePath);
          if (await safetyWalFile.exists()) {
            await safetyWalFile.copy(walFile.path);
          }
        } else {
          await _deleteIfExists(databaseFile);
        }
        final restored = await _dbHelper.database;
        await _databaseIsHealthy(restored);
      } catch (rollbackError) {
        debugPrint('DhanPath safety restore failed: $rollbackError');
      }
      return false;
    }
  }

  Future<bool> _databaseIsHealthy(Database database) async {
    final integrity = await database.rawQuery('PRAGMA integrity_check');
    if (integrity.isEmpty || integrity.first.values.first != 'ok') return false;
    final versionRows = await database.rawQuery('PRAGMA user_version');
    if ((versionRows.first.values.first as num).toInt() !=
        DatabaseHelper.schemaVersion) {
      return false;
    }

    final columns = await _transactionColumns(database);
    return columns.containsAll(const {
      'id',
      'amount',
      'merchant_name',
      'category',
      'type',
      'date',
      'description',
      'sms_body',
      'bank_name',
      'account_number',
      'is_recurring',
      'is_deleted',
      'reference',
      'balance',
      'credit_limit',
      'is_from_card',
      'currency',
      'from_account',
      'to_account',
      'transaction_hash',
    });
  }

  Future<Set<String>> _transactionColumns(Database database) async {
    final rows = await database.rawQuery('PRAGMA table_info(transactions)');
    return rows.map((row) => row['name'] as String).toSet();
  }

  Future<void> _deleteDatabaseSidecars(String path) async {
    await _deleteIfExists(File(path));
    await _deleteIfExists(File('$path-wal'));
    await _deleteIfExists(File('$path-shm'));
    await _deleteIfExists(File('$path-journal'));
  }

  Future<void> _deleteIfExists(File? file) async {
    if (file != null && await file.exists()) await file.delete();
  }

  bool _isSqliteDatabase(List<int> bytes) {
    const header = [
      83,
      81,
      76,
      105,
      116,
      101,
      32,
      102,
      111,
      114,
      109,
      97,
      116,
      32,
      51,
      0,
    ];
    if (bytes.length < 100) return false;
    for (var index = 0; index < header.length; index++) {
      if (bytes[index] != header[index]) return false;
    }
    return true;
  }

  bool _isSqliteWal(List<int> bytes) {
    if (bytes.length < 32) return false;
    final magic =
        (bytes[0] << 24) | (bytes[1] << 16) | (bytes[2] << 8) | bytes[3];
    return magic == 0x377f0682 || magic == 0x377f0683;
  }

  Future<void> exportTransactionsToCsv() async {
    final exportService = ExportService();
    await exportService.exportTransactions(
      startDate: DateTime(2000),
      endDate: DateTime.now().add(const Duration(days: 365)),
      isPdf: false,
    );
  }
}
