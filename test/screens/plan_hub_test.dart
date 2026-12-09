import 'dart:ffi' hide Size;
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/open.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:dhanpath/screens/challenges_screen.dart';
import 'package:dhanpath/screens/net_worth_screen.dart';
import 'package:dhanpath/screens/plan_hub_screen.dart';
import 'package:dhanpath/services/budget_service.dart';
import 'package:dhanpath/services/database_helper.dart';

Future<void> flushAsync(WidgetTester tester) async {
  await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 140)));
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
    tempDir = await Directory.systemTemp.createTemp('dhanpath_plan_ui_test_');
    await databaseFactory.setDatabasesPath(tempDir.path);
    await DatabaseHelper.instance.close();
  });

  tearDown(() async {
    await DatabaseHelper.instance.close();
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  Widget wrapCompact(Widget child) {
    return MaterialApp(
      builder: (context, inner) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: const TextScaler.linear(1.3)),
        child: inner!,
      ),
      home: child,
    );
  }

  testWidgets('PlanHub, Challenges, NetWorth render cleanly at 320dp 1.3x', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.runAsync(() async {
      await DatabaseHelper.instance.createAccount({
        'bank_name': 'SBI',
        'account_number': '5678',
        'account_type': 'Savings',
        'current_balance': 42000.0,
        'is_active': 1,
      });
      await BudgetService().createChallenge(
        kind: 'no_spend_days',
        lengthDays: 7,
      );
      await DatabaseHelper.instance.insertAsset({
        'name': 'PPF Account',
        'type': 'Fixed Deposit / Bonds',
        'current_value': 150000.0,
        'valuation_date': DateTime.now().toIso8601String(),
        'is_active': 1,
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      });
    });

    await tester.pumpWidget(wrapCompact(const PlanHubScreen()));
    await flushAsync(tester);
    expect(find.text('SAFE TO SPEND'), findsOneWidget);
    expect(find.text('PLANNING SUITE'), findsOneWidget);

    await tester.pumpWidget(wrapCompact(const ChallengesScreen()));
    await flushAsync(tester);
    expect(find.text('No-Spend Days'), findsOneWidget);

    await tester.pumpWidget(wrapCompact(const NetWorthScreen()));
    await flushAsync(tester);
    expect(find.text('PPF Account'), findsOneWidget);
  });
}
