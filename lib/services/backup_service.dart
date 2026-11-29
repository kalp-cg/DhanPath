import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sqflite/sqflite.dart';

import 'backup_cipher.dart';
import 'backup_snapshot.dart';
import 'database_helper.dart';
import 'export_service.dart';

class BackupService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;
  final BackupCipher _cipher = BackupCipher();

  Future<void> createDatabaseBackup(String passphrase) async {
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
      return BackupSnapshot.encode(databaseBytes, walBytes);
    }, exclusive: true);

    final encrypted = await _cipher.encrypt(snapshot, passphrase);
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
      late final Uint8List databaseBytes;
      Uint8List? walBytes;

      if (_cipher.hasHeader(contents)) {
        if (passphrase == null) return false;
        final snapshotBytes = await _cipher.decrypt(contents, passphrase);
        if (!BackupSnapshot.hasHeader(snapshotBytes)) return false;
        final snapshot = BackupSnapshot.decode(snapshotBytes);
        databaseBytes = snapshot.database;
        walBytes = snapshot.wal;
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
