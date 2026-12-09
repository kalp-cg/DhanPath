import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dhanpath/core/utils/result.dart';
import 'package:dhanpath/domain/repositories/transaction_repository.dart';
import 'package:dhanpath/domain/usecases/get_all_transactions_usecase.dart';
import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/providers/transaction_provider.dart';
import 'package:dhanpath/screens/daily_boss_wrap_up_screen.dart';
import 'package:dhanpath/services/daily_audit_engine.dart';

void main() {
  final now = DateTime(2026, 12, 8, 21, 0);

  List<Transaction> sampleTxns() => [
        Transaction(
          id: 1,
          amount: 40,
          merchantName: 'Chai Stall',
          category: 'Food & Dining',
          type: TransactionType.expense,
          date: DateTime(2026, 12, 8, 10),
          bankName: 'Cash',
        ),
        Transaction(
          id: 2,
          amount: 160,
          merchantName: 'Auto',
          category: 'Transportation',
          type: TransactionType.expense,
          date: DateTime(2026, 12, 8, 18),
          bankName: 'Cash',
        ),
        // Deleted today: must be ignored
        Transaction(
          id: 3,
          amount: 999,
          merchantName: 'Swiggy Deleted',
          category: 'Food & Dining',
          type: TransactionType.expense,
          date: DateTime(2026, 12, 8, 19),
          isDeleted: true,
        ),
        // Earlier this month
        Transaction(
          id: 4,
          amount: 300,
          merchantName: 'Swiggy',
          category: 'Food & Dining',
          type: TransactionType.expense,
          date: DateTime(2026, 12, 2, 13),
          bankName: 'Google Pay',
        ),
        // Last month: must be excluded from current month queries
        Transaction(
          id: 5,
          amount: 500,
          merchantName: 'Zomato',
          category: 'Food & Dining',
          type: TransactionType.expense,
          date: DateTime(2026, 11, 20, 20),
          bankName: 'Cash',
        ),
        // Income today: must not inflate expense totals
        Transaction(
          id: 6,
          amount: 5000,
          merchantName: 'Client',
          category: 'Income',
          type: TransactionType.income,
          date: DateTime(2026, 12, 8, 12),
        ),
      ];

  group('DailyAuditEngine', () {
    test('buildGreeting reports today expenses excluding deleted and income', () {
      final msg = DailyAuditEngine.buildGreeting(
        transactions: sampleTxns(),
        dailyBudgetLeft: 600,
        symbol: '₹',
        now: now,
      );
      expect(msg, contains('2 expenses today totaling ₹200'));
      expect(msg, contains('Transportation accounted for 80% (₹160)'));
      expect(msg, contains('₹600 more today'));
    });

    test('food query sums only current month live food expenses', () {
      final ans = DailyAuditEngine.answerQuery(
        'How much on food this month?',
        transactions: sampleTxns(),
        currentMonthExpenses: 500,
        lastMonthExpenses: 500,
        dailyBudgetLeft: null,
        symbol: '₹',
        now: now,
      );
      // 40 today + 300 on Dec 2 = 340 (ignores 999 deleted & 500 from Nov)
      expect(ans, contains('₹340'));
      expect(ans, contains('2 entries'));
    });

    test('cash query matches bankName Cash for current month only', () {
      final ans = DailyAuditEngine.answerQuery(
        'Show cash expenses this month',
        transactions: sampleTxns(),
        currentMonthExpenses: 500,
        lastMonthExpenses: 500,
        dailyBudgetLeft: null,
        symbol: '₹',
        now: now,
      );
      // 40 + 160 = 200 (ignores 500 cash from Nov)
      expect(ans, contains('2 cash expenses totaling ₹200'));
    });

    test('compare query calculates truthful increase and decrease', () {
      final more = DailyAuditEngine.answerQuery(
        'Compare this month to last month',
        transactions: sampleTxns(),
        currentMonthExpenses: 600,
        lastMonthExpenses: 500,
        dailyBudgetLeft: null,
        symbol: '₹',
        now: now,
      );
      expect(more, contains('₹100 (20%) more'));

      final less = DailyAuditEngine.answerQuery(
        'Compare this month to last month',
        transactions: sampleTxns(),
        currentMonthExpenses: 400,
        lastMonthExpenses: 500,
        dailyBudgetLeft: null,
        symbol: '₹',
        now: now,
      );
      expect(less, contains('₹100 (20%) less'));

      final noneLast = DailyAuditEngine.answerQuery(
        'Compare this month to last month',
        transactions: sampleTxns(),
        currentMonthExpenses: 400,
        lastMonthExpenses: 0,
        dailyBudgetLeft: null,
        symbol: '₹',
        now: now,
      );
      expect(noneLast, contains('No expenses were recorded'));
    });

    testWidgets('DailyBossWrapUpScreen awaits initial load on cold launch', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final today = DateTime.now();
      final repo = _SlowRepo([
        Transaction(
          id: 1,
          amount: 200,
          merchantName: 'Chai Stall',
          category: 'Food & Dining',
          type: TransactionType.expense,
          date: DateTime(today.year, today.month, today.day, 18),
        ),
      ]);
      final provider = TransactionProvider(
        getAllTransactionsUseCase: GetAllTransactionsUseCase(repo),
      );
      provider.setMonthlyBudget(31000);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: const MaterialApp(home: DailyBossWrapUpScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.textContaining('1 expense today totaling ₹200'), findsOneWidget);
    });

    test('concurrent loadTransactions queues a follow-up reload instead of dropping writes', () async {
      final repo = _SlowRepo([
        Transaction(
          id: 1,
          amount: 100,
          merchantName: 'First',
          category: 'Food & Dining',
          type: TransactionType.expense,
          date: DateTime(2026, 12, 8, 9),
        ),
      ]);
      final provider = TransactionProvider(
        getAllTransactionsUseCase: GetAllTransactionsUseCase(repo),
      );

      final firstLoad = provider.loadTransactions();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      repo.data.add(
        Transaction(
          id: 2,
          amount: 250,
          merchantName: 'Concurrent UPI',
          category: 'Shopping',
          type: TransactionType.expense,
          date: DateTime(2026, 12, 8, 10),
        ),
      );
      final secondLoad = provider.loadTransactions();

      await Future.wait([firstLoad, secondLoad]);
      expect(provider.allTransactions, hasLength(2));
      expect(provider.allTransactions.last.merchantName, 'Concurrent UPI');
    });
  });
}

class _SlowRepo implements TransactionRepository {
  final List<Transaction> data;
  _SlowRepo(this.data);

  @override
  Future<Result<List<Transaction>>> getAllTransactions() async {
    final snapshot = List<Transaction>.from(data);
    await Future<void>.delayed(const Duration(milliseconds: 40));
    return Success(snapshot);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
