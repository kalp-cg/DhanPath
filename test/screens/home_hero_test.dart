import 'dart:ffi' show DynamicLibrary;
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/open.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;
import 'package:dhanpath/core/utils/result.dart';
import 'package:dhanpath/domain/repositories/transaction_repository.dart';
import 'package:dhanpath/domain/usecases/get_all_transactions_usecase.dart';
import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/providers/transaction_provider.dart';
import 'package:dhanpath/screens/home_screen.dart';
import 'package:dhanpath/services/database_helper.dart';
import 'package:dhanpath/services/split_bill_service.dart';

class _Repo implements TransactionRepository {
  final List<Transaction> data;
  _Repo(this.data);
  @override
  Future<Result<List<Transaction>>> getAllTransactions() async => Success(data);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    // Platform plugins (SMS, permissions, notification access) are absent in
    // tests; answer every channel call with null.
    // Permissions answer "denied", as on a fresh install.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('flutter.baseflow.com/permissions/methods'),
          (call) async => call.method == 'requestPermissions'
              ? {for (var i = 0; i < 40; i++) i: 0}
              : 0,
        );
    for (final name in [
      'plugins.shounakmulay.com/foreground_sms_channel',
      'com.dhanpath.tracker/push_notifications',
      'com.dhanpath.tracker/general_voice',
    ]) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(name), (_) async => null);
    }
  });

  testWidgets('hero shows month spend and fits a 320dp screen', (tester) async {
    tester.view.physicalSize = const Size(320 * 3, 720 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final now = DateTime.now();
    final data = [
      Transaction(
        id: 1,
        amount: 123456,
        merchantName: 'Rent',
        category: 'Rent & Housing',
        type: TransactionType.expense,
        date: DateTime(now.year, now.month, now.day, 9),
      ),
      Transaction(
        id: 2,
        amount: 98765,
        merchantName: 'Last month',
        category: 'Shopping',
        type: TransactionType.expense,
        date: DateTime(now.year, now.month - 1, 1, 9),
      ),
    ];
    final provider = TransactionProvider(
      getAllTransactionsUseCase: GetAllTransactionsUseCase(_Repo(data)),
    );
    await provider.loadTransactions();

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    await tester.pump();

    expect(find.textContaining('SPENT IN'), findsOneWidget);
    expect(find.textContaining('YOU CAN SPEND TODAY'), findsNothing);
    expect(find.textContaining('Last month by today'), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'no layout overflow');
  });

  testWidgets('hero shows daily allowance when monthly budget is set', (tester) async {
    tester.view.physicalSize = const Size(320 * 3, 720 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final now = DateTime.now();
    final provider = TransactionProvider(
      getAllTransactionsUseCase: GetAllTransactionsUseCase(
        _Repo([
          Transaction(
            id: 1,
            amount: 500,
            merchantName: 'Lunch',
            category: 'Food & Dining',
            type: TransactionType.expense,
            date: DateTime(now.year, now.month, now.day, 12),
          ),
        ]),
      ),
    );
    await provider.loadTransactions();
    provider.setMonthlyBudget(31000);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.textContaining('You can spend ₹'), findsOneWidget);
    expect(find.textContaining('left of ₹'), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'no layout overflow');
  });

  group('320dp at 1.3x scale with budget and unsettled splits', () {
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
      tempDir = await Directory.systemTemp.createTemp('dhanpath_home_split_');
      await DatabaseHelper.instance.close();
      await databaseFactory.setDatabasesPath(tempDir.path);
    });

    tearDown(() async {
      await DatabaseHelper.instance.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    testWidgets(
      'HomeScreen shows daily allowance and unsettled splits at 320dp 1.3x without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(320 * 3, 720 * 3);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);

        await tester.runAsync(() async {
          await SplitBillService().createStandaloneUdhaar(
            billName: 'Lunch',
            totalAmount: 500,
            isPaidByMe: true,
            participants: const [
              SplitParticipantInput(name: 'Rahul', shareAmount: 250),
            ],
          );
        });

        final now = DateTime.now();
        final provider = TransactionProvider(
          getAllTransactionsUseCase: GetAllTransactionsUseCase(
            _Repo([
              Transaction(
                id: 1,
                amount: 500,
                merchantName: 'Lunch',
                category: 'Food & Dining',
                type: TransactionType.expense,
                date: DateTime(now.year, now.month, now.day, 12),
              ),
            ]),
          ),
        );
        await provider.loadTransactions();
        provider.setMonthlyBudget(31000);

        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: provider,
            child: MaterialApp(
              home: const HomeScreen(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(1.3)),
                child: child!,
              ),
            ),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 80)),
        );
        await tester.pump();
        await tester.runAsync(() => GoogleFonts.pendingFonts());
        await tester.pump();

        expect(find.textContaining('You can spend ₹'), findsOneWidget);
        expect(find.text('Friends owe you ₹250'), findsOneWidget);
        expect(find.text('Settle →'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'no layout overflow');
      },
    );
  });
}
