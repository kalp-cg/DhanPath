import 'dart:ffi';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:dhanpath/services/database_helper.dart';
import 'package:dhanpath/services/unrecognized_sms_policy.dart';

void main() {
  bool keep(String sender, String body) =>
      UnrecognizedSmsPolicy.shouldKeep(sender: sender, body: body);

  test('keeps amount-bearing messages from bank/app senders', () {
    expect(keep('VM-SBIBNK-S', 'Your A/C XX12 has credit for MREF 123 of Rs 500'), isTrue);
  });

  test('never keeps OTPs, personal messages or text without an amount', () {
    expect(keep('VM-HDFCBK-S', 'OTP for txn of Rs 500 is 123456'), isFalse);
    expect(keep('+919812345678', 'Send me Rs 500 bro'), isFalse);
    expect(keep('98123 45678', 'Rs 200 for tea'), isFalse);
    expect(keep('VM-HDFCBK-S', 'Your statement is ready'), isFalse);
  });

  group('v19 migration', () {
    late Database db;
    setUpAll(() {
      try {
        open.overrideFor(OperatingSystem.linux, () => DynamicLibrary.open('libsqlite3.so.0'));
      } catch (_) {}
      sqfliteFfiInit();
    });
    setUp(() async {
      db = await databaseFactoryFfiNoIsolate.openDatabase(inMemoryDatabasePath);
      await db.execute('''CREATE TABLE unrecognized_sms (
        id INTEGER PRIMARY KEY AUTOINCREMENT, sender TEXT NOT NULL, body TEXT NOT NULL,
        reason TEXT, received_at TEXT NOT NULL DEFAULT '', is_processed INTEGER DEFAULT 0,
        created_at TEXT NOT NULL DEFAULT '')''');
    });
    tearDown(() => db.close());

    Future<void> add(String s, String b, String at) =>
        db.insert('unrecognized_sms', {'sender': s, 'body': b, 'received_at': at});

    test('removes duplicates, OTPs and personal messages; adds unique key', () async {
      for (var i = 0; i < 13; i++) {
        await add('VM-SBIBNK-S', 'credit of Rs 500', '2026-11-01');
      }
      await add('VM-HDFCBK-S', 'OTP is 1234 for Rs 10', '2026-11-02');
      await add('+919812345678', 'Rs 50 for chai', '2026-11-03');

      await DatabaseHelper.migrateUnrecognizedSmsV19(db);

      final rows = await db.query('unrecognized_sms');
      expect(rows, hasLength(1));
      expect(
        () => add('VM-SBIBNK-S', 'credit of Rs 500', '2026-11-01'),
        throwsA(isA<DatabaseException>()),
      );
    });

    test('caps the table at maxRows keeping the newest', () async {
      final n = UnrecognizedSmsPolicy.maxRows + 20;
      for (var i = 0; i < n; i++) {
        await add('AD-BANK', 'Rs $i', '2026-01-01T00:00:${i.toString().padLeft(4, '0')}');
      }
      await DatabaseHelper.pruneUnrecognizedSms(db);
      final rows = await db.query('unrecognized_sms', orderBy: 'received_at ASC', limit: 1);
      expect((await db.rawQuery('SELECT COUNT(*) AS n FROM unrecognized_sms')).first['n'],
          UnrecognizedSmsPolicy.maxRows);
      expect(rows.first['body'], 'Rs 20');
    });
  });
}
