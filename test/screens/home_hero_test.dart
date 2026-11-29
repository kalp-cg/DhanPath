import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dhanpath/core/utils/result.dart';
import 'package:dhanpath/domain/repositories/transaction_repository.dart';
import 'package:dhanpath/domain/usecases/get_all_transactions_usecase.dart';
import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/providers/transaction_provider.dart';
import 'package:dhanpath/screens/home_screen.dart';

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

    expect(find.textContaining('SPENT IN'), findsOneWidget);
    expect(find.textContaining('YOU CAN SPEND TODAY'), findsNothing);
    expect(find.textContaining('Last month by today'), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'no layout overflow');
  });
}
