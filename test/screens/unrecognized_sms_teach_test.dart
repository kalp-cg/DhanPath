import 'dart:ffi' hide Size;
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/open.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:dhanpath/screens/unrecognized_sms_screen.dart';
import 'package:dhanpath/services/database_helper.dart';

Future<void> flushAsync(WidgetTester tester) async {
  await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 120)));
  await tester.pump();
}

void main() {
  late Directory tempDir;

  setUpAll(() {
    try {
      open.overrideFor(
        OperatingSystem.linux,
        () => DynamicLibrary.open('libsqlite3.so.0'),
      );
    } catch (_) {}
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('dhanpath_teach_ui_test_');
    await databaseFactory.setDatabasesPath(tempDir.path);
    await DatabaseHelper.instance.close();
  });

  tearDown(() async {
    await DatabaseHelper.instance.close();
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  testWidgets(
    'UnrecognizedSmsScreen Teach DhanPath flow renders without overflow at 320dp 1.3x',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.runAsync(() async {
        final db = await DatabaseHelper.instance.database;
        await db.insert('unrecognized_sms', {
          'sender': 'JD-NEWBNK-S',
          'body': 'Spent INR 350.00 at CAFE_Z on 08-12-26 card **7788',
          'reason': 'Unrecognized sender',
          'received_at': DateTime(2026, 12, 8, 9, 30).toIso8601String(),
          'is_processed': 0,
          'created_at': DateTime.now().toIso8601String(),
        });
      });

      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: const UnrecognizedSmsScreen(),
        ),
      );
      await flushAsync(tester);

      expect(find.text('TEACH PARSER'), findsOneWidget);
      await tester.tap(find.text('TEACH PARSER'));
      await tester.pump(const Duration(milliseconds: 400));
      await flushAsync(tester);

      expect(find.text('TEACH DHANPATH'), findsOneWidget);
      expect(find.text('LIVE PARSE PREVIEW'), findsOneWidget);

      final saveBtn = find.text('SAVE & IMPORT MATCHING SMS');
      await tester.ensureVisible(saveBtn);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(saveBtn);
      await flushAsync(tester);
      await flushAsync(tester);

      final txns = await tester.runAsync(
        () => DatabaseHelper.instance.readAllTransactions(),
      );
      expect(txns, isNotEmpty);
      expect(txns!.first.amount, 350.0);
    },
  );
}
