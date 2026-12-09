import 'dart:io';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'database_helper.dart';

class ReceiptService {
  static const _channel = MethodChannel('com.dhanpath.tracker/receipts');

  Future<Directory> _receiptsDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'receipts'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Stores a downscaled copy of [sourcePath] in private app storage and links
  /// it to transaction [transactionId].
  Future<String> attachReceipt({
    required int transactionId,
    required String sourcePath,
    String? customDestinationDir,
  }) async {
    final source = File(sourcePath);
    if (!await source.exists()) {
      throw const FileSystemException('Selected receipt file no longer exists.');
    }

    final ext = p.extension(sourcePath).toLowerCase();
    final isImage = ext == '.jpg' || ext == '.jpeg' || ext == '.png' || ext == '.webp';
    final targetExt = isImage ? '.jpg' : (ext.isEmpty ? '.jpg' : ext);
    final dir = customDestinationDir != null
        ? Directory(customDestinationDir)
        : await _receiptsDir();
    if (!await dir.exists()) await dir.create(recursive: true);

    final destPath = p.join(
      dir.path,
      'rcpt_${transactionId}_${DateTime.now().microsecondsSinceEpoch}$targetExt',
    );

    bool downscaled = false;
    if (isImage) {
      try {
        final ok = await _channel.invokeMethod<bool>('downscaleImage', {
          'sourcePath': sourcePath,
          'destPath': destPath,
          'maxDimension': 1600,
        });
        downscaled = ok == true && await File(destPath).exists();
      } catch (_) {
        downscaled = false;
      }
    }

    if (!downscaled) {
      await source.copy(destPath);
    }

    final db = await DatabaseHelper.instance.database;
    final now = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      final oldRows = await txn.query(
        'transactions',
        columns: ['receipt_path'],
        where: 'id = ?',
        whereArgs: [transactionId],
        limit: 1,
      );
      final oldPath = oldRows.firstOrNull?['receipt_path'] as String?;

      await txn.update(
        'transactions',
        {'receipt_path': destPath},
        where: 'id = ?',
        whereArgs: [transactionId],
      );
      await txn.insert('receipts', {
        'image_path': destPath,
        'linked_transaction_id': transactionId,
        'is_processed': 1,
        'created_at': now,
        'updated_at': now,
      });

      if (oldPath != null && oldPath.isNotEmpty && oldPath != destPath) {
        try {
          final f = File(oldPath);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
    });

    return destPath;
  }

  Future<void> removeReceipt(int transactionId) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(
      'transactions',
      columns: ['receipt_path'],
      where: 'id = ?',
      whereArgs: [transactionId],
      limit: 1,
    );
    final oldPath = rows.firstOrNull?['receipt_path'] as String?;

    await db.transaction((txn) async {
      await txn.update(
        'transactions',
        {'receipt_path': null},
        where: 'id = ?',
        whereArgs: [transactionId],
      );
      await txn.delete(
        'receipts',
        where: 'linked_transaction_id = ?',
        whereArgs: [transactionId],
      );
    });

    if (oldPath != null && oldPath.isNotEmpty) {
      try {
        final f = File(oldPath);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
  }
}
