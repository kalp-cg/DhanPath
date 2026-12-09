// Reproduces a real phone (vivo V2319: 420dp wide, system font scale 1.3)
// where the home screen overflowed and Awaaz's typing dialog crashed.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dhanpath/core/utils/result.dart';
import 'package:dhanpath/domain/repositories/transaction_repository.dart';
import 'package:dhanpath/domain/usecases/get_all_transactions_usecase.dart';
import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/providers/transaction_provider.dart';
import 'package:dhanpath/screens/awaaz_screen.dart';
import 'package:dhanpath/screens/home_screen.dart';

class _Repo implements TransactionRepository {
  final List<Transaction> data;
  _Repo(this.data);
  @override
  Future<Result<List<Transaction>>> getAllTransactions() async => Success(data);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<TransactionProvider> _provider() async {
  final now = DateTime.now();
  final p = TransactionProvider(
    getAllTransactionsUseCase: GetAllTransactionsUseCase(_Repo([
      Transaction(
        id: 1,
        amount: 50,
        merchantName: 'મેં મારા દોસ્ત ને',
        category: 'Uncategorized',
        type: TransactionType.expense,
        date: DateTime(now.year, now.month, now.day, 9),
      ),
    ])),
  );
  await p.loadTransactions();
  return p;
}

Widget _app(TransactionProvider p, Widget home) => ChangeNotifierProvider.value(
      value: p,
      child: MaterialApp(
        home: home,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({'awaaz_language': 'gu'});
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/permissions/methods'),
      (call) async => call.method == 'requestPermissions' ? {for (var i = 0; i < 40; i++) i: 0} : 0,
    );
    for (final name in [
      'plugins.shounakmulay.com/foreground_sms_channel',
      'com.dhanpath.tracker/push_notifications',
      'com.dhanpath.tracker/general_voice',
      'plugin.csdcorp.com/speech_to_text',
    ]) {
      messenger.setMockMethodCallHandler(MethodChannel(name), (_) async => null);
    }
  });

  void phoneSize(WidgetTester tester) {
    tester.view.physicalSize = const Size(1260, 2800);
    tester.view.devicePixelRatio = 3; // 420 x 933 dp
    addTearDown(tester.view.reset);
  }

  testWidgets('home fits a 420dp phone at font scale 1.3', (tester) async {
    phoneSize(tester);
    await tester.pumpWidget(_app(await _provider(), const HomeScreen()));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    await tester.pump();
    expect(tester.takeException(), isNull, reason: 'no layout overflow');
  });

  testWidgets('home fits 320dp at font scale 1.3 with budget set', (tester) async {
    tester.view.physicalSize = const Size(320 * 3, 720 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final p = await _provider();
    p.setMonthlyBudget(31000);
    await tester.pumpWidget(_app(p, const HomeScreen()));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    await tester.pump();

    expect(find.textContaining('You can spend ₹'), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'no layout overflow');
  });

  testWidgets('Awaaz fits at font scale 1.3 and typing an answer does not crash', (tester) async {
    phoneSize(tester);
    await tester.pumpWidget(_app(await _provider(), const AwaazScreen()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'no layout overflow');

    // The flow that crashed on the phone: keyboard icon, type, submit.
    await tester.tap(find.byIcon(Icons.keyboard_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'chai 20');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'typing dialog must not crash');
    expect(find.textContaining('20'), findsWidgets);

    // And confirming with the big button.
    await tester.tap(find.text('હા, સેવ કરો'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
