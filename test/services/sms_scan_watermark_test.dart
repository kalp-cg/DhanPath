import 'dart:ffi' hide Size;
import 'dart:io';

import 'package:dhanpath/providers/transaction_provider.dart';
import 'package:dhanpath/services/database_helper.dart';
import 'package:dhanpath/services/sms_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqlite3/open.dart';

void main() {
  const now = 1800000000000;

  group('effectiveScanWatermark', () {
    test('keeps the watermark when the ledger has records', () {
      expect(
        effectiveScanWatermark(stored: 1700, nowMs: now, hasTransactions: true),
        1700,
      );
    });

    test('empty ledger reads the whole inbox again', () {
      // The reported bug: records cleared, watermark kept, Sync found nothing.
      expect(
        effectiveScanWatermark(stored: 1700, nowMs: now, hasTransactions: false),
        0,
      );
    });

    test('a watermark in the future is ignored', () {
      expect(
        effectiveScanWatermark(
          stored: now + 1,
          nowMs: now,
          hasTransactions: true,
        ),
        0,
      );
    });
  });

  test('clearing all transactions resets the scan watermark', () async {
    try {
      open.overrideFor(
        OperatingSystem.linux,
        () => DynamicLibrary.open('libsqlite3.so.0'),
      );
    } catch (_) {}
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    final tmp = await Directory.systemTemp.createTemp('watermark_');
    await databaseFactory.setDatabasesPath(tmp.path);
    await DatabaseHelper.instance.close();
    SharedPreferences.setMockInitialValues({'last_sms_scan_timestamp': 1700});

    await TransactionProvider().clearAllTransactions();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('last_sms_scan_timestamp'), isNull);
    await DatabaseHelper.instance.close();
    await tmp.delete(recursive: true);
  });
}
