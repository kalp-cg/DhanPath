import 'dart:ffi';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/open.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;
import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/services/database_helper.dart';
import 'package:dhanpath/services/smart_ledger_service.dart';

void main() {
  late Directory tempDir;
  late SmartLedgerService ledger;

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
    tempDir = await Directory.systemTemp.createTemp('dhanpath_ledger_test_');
    await databaseFactory.setDatabasesPath(tempDir.path);
    await DatabaseHelper.instance.close();
    ledger = SmartLedgerService();
  });

  tearDown(() async {
    await DatabaseHelper.instance.close();
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  group('Paired Transfers & Analytics Filtering', () {
    test('detects and links cross-bank transfers counting volume once', () async {
      final db = await DatabaseHelper.instance.database;
      final now = DateTime(2026, 12, 8, 14, 0);

      await DatabaseHelper.instance.create(
        Transaction(
          amount: 10000,
          merchantName: 'Self Transfer',
          category: 'Transfers',
          type: TransactionType.expense,
          date: now,
          bankName: 'HDFC Bank',
          accountNumber: '1111',
          balance: 40000,
        ),
      );
      await DatabaseHelper.instance.create(
        Transaction(
          amount: 10000,
          merchantName: 'NEFT Credit',
          category: 'Income',
          type: TransactionType.income,
          date: now.add(const Duration(minutes: 5)),
          bankName: 'SBI',
          accountNumber: '2222',
          balance: 25000,
        ),
      );

      final before = await DatabaseHelper.instance.readAllTransactions();
      final candidates = SmartLedgerService.detectTransferCandidates(before);
      expect(candidates, hasLength(1));

      final linked = await ledger.autoLinkDetectedTransfers();
      expect(linked, 1);

      final after = await DatabaseHelper.instance.readAllTransactions();
      expect(
        after.where(SmartLedgerService.countsInAnalytics),
        isEmpty,
        reason: 'Paired transfers must not inflate income or spending',
      );
      expect(SmartLedgerService.uniqueTransferVolume(after), 10000.0);

      // Unlinking restores regular expense/income types
      final pairId = after.first.transferPairId!;
      await ledger.unlinkTransferPair(pairId);
      final restored = await DatabaseHelper.instance.readAllTransactions();
      expect(restored.every((t) => t.transferPairId == null), isTrue);
      expect(
        restored.map((t) => t.type).toSet(),
        containsAll([TransactionType.expense, TransactionType.income]),
      );
      expect(db.isOpen, isTrue);
    });

    test('routes ATM withdrawal to Cash Wallet without inflating spending', () async {
      final atmId = await DatabaseHelper.instance.create(
        Transaction(
          amount: 2500,
          merchantName: 'ATM',
          category: 'Others',
          type: TransactionType.expense,
          date: DateTime(2026, 12, 8, 16, 0),
          bankName: 'SBI',
          accountNumber: '5555',
          balance: 17500,
        ),
      );

      final pairId = await ledger.routeAtmWithdrawalToCash(atmId);
      expect(pairId, isNotNull);

      final accounts = await ledger.getAllAccountsRaw();
      final cashAcc = accounts.firstWhere(
        (a) => a['account_number'] == 'CASH',
      );
      expect((cashAcc['current_balance'] as num).toDouble(), 2500.0);

      final txns = await DatabaseHelper.instance.readAllTransactions();
      expect(txns, hasLength(2));
      expect(txns.where(SmartLedgerService.countsInAnalytics), isEmpty);
      expect(SmartLedgerService.uniqueTransferVolume(txns), 2500.0);
    });
  });

  group('Account Ledger, Discrepancies & Merge', () {
    test('flags balance discrepancy > Rs 1 accurately', () {
      final t1 = Transaction(
        id: 1,
        amount: 500,
        merchantName: 'Cafe',
        category: 'Food & Dining',
        type: TransactionType.expense,
        date: DateTime(2026, 12, 1),
        bankName: 'HDFC Bank',
        accountNumber: '1234',
        balance: 9500, // implies opening 10000
      );
      final t2 = Transaction(
        id: 2,
        amount: 1000,
        merchantName: 'Grocer',
        category: 'Groceries',
        type: TransactionType.expense,
        date: DateTime(2026, 12, 2),
        bankName: 'HDFC Bank',
        accountNumber: '1234',
        balance: 8500, // exact match
      );
      final t3 = Transaction(
        id: 3,
        amount: 200,
        merchantName: 'Pharmacy',
        category: 'Healthcare',
        type: TransactionType.expense,
        date: DateTime(2026, 12, 3),
        bankName: 'HDFC Bank',
        accountNumber: '1234',
        balance: 8000, // expected 8300 -> discrepancy -300
      );

      final summary = SmartLedgerService.computeLedgerTimeline(
        allTransactions: [t1, t2, t3],
        accountNumber: '1234',
        bankName: 'HDFC Bank',
      );
      expect(summary.openingBalance, closeTo(10000, 0.01));
      expect(summary.discrepancies, hasLength(1));
      expect(summary.discrepancies.first.expectedBalance, closeTo(8300, 0.01));
      expect(summary.discrepancies.first.reportedBalance, closeTo(8000, 0.01));
      expect(summary.discrepancies.first.delta, closeTo(-300, 0.01));
    });

    test('merges duplicate account into canonical target', () async {
      final srcId = await DatabaseHelper.instance.createAccount({
        'bank_name': 'HDFC Bank',
        'account_number': '9900',
        'account_type': 'Savings',
        'current_balance': 5000.0,
        'is_active': 1,
      });
      final dstId = await DatabaseHelper.instance.createAccount({
        'bank_name': 'HDFC',
        'account_number': '9900',
        'account_type': 'Savings',
        'current_balance': null,
        'is_active': 1,
      });
      await DatabaseHelper.instance.create(
        Transaction(
          amount: 150,
          merchantName: 'Metro',
          category: 'Transportation',
          type: TransactionType.expense,
          date: DateTime(2026, 12, 8),
          bankName: 'HDFC Bank',
          accountNumber: '9900',
        ),
      );

      await ledger.mergeAccounts(sourceAccountId: srcId, targetAccountId: dstId);
      final active = await ledger.getAllAccountsRaw();
      expect(active.where((a) => a['id'] == srcId), isEmpty);
      final target = active.firstWhere((a) => a['id'] == dstId);
      expect((target['current_balance'] as num).toDouble(), 4850.0);

      final txns = await DatabaseHelper.instance.readAllTransactions();
      expect(txns.first.bankName, 'HDFC');
    });
  });

  group('Credit Cards, Loans, Reimbursements & Trips', () {
    test('tracks credit card available limit vs due after bill payment', () async {
      await ledger.saveCreditCard(
        cardName: 'HDFC Millennia',
        bankName: 'HDFC Bank',
        last4: '4321',
        creditLimit: 100000,
      );
      await DatabaseHelper.instance.create(
        Transaction(
          amount: 3500,
          merchantName: 'Amazon',
          category: 'Shopping',
          type: TransactionType.credit,
          date: DateTime(2026, 12, 5),
          bankName: 'HDFC Bank',
          accountNumber: '4321',
          creditLimit: 96500,
          isFromCard: true,
        ),
      );

      var cards = await ledger.getCreditCardSummaries(
        now: DateTime(2026, 12, 8),
      );
      expect(cards, hasLength(1));
      expect(cards.first.availableCredit, 96500.0);
      expect(cards.first.outstandingDue, 3500.0);

      // Prior month payment must NOT bleed into Dec 2026 cycle
      await ledger.recordCardStatementPayment(
        bankName: 'HDFC Bank',
        last4: '4321',
        paidAmount: 4000,
        statementAmount: 4000,
        statementDate: DateTime(2026, 11, 20),
      );

      // Two partial payments in Dec 2026 against the same 3500 statement
      await ledger.recordCardStatementPayment(
        bankName: 'HDFC Bank',
        last4: '4321',
        paidAmount: 2000,
        statementAmount: 3500,
        statementDate: DateTime(2026, 12, 8),
      );
      cards = await ledger.getCreditCardSummaries(
        now: DateTime(2026, 12, 8),
      );
      expect(cards.first.outstandingDue, 1500.0);

      await ledger.recordCardStatementPayment(
        bankName: 'HDFC Bank',
        last4: '4321',
        paidAmount: 1000,
        statementAmount: 3500,
        statementDate: DateTime(2026, 12, 9),
      );

      cards = await ledger.getCreditCardSummaries(
        now: DateTime(2026, 12, 9),
      );
      expect(cards.first.paidAmount, 3000.0);
      expect(cards.first.statementAmount, 3500.0);
      expect(cards.first.outstandingDue, 500.0);

      // Post-statement unbilled spend adds cleanly on top of unpaid statement due
      await DatabaseHelper.instance.create(
        Transaction(
          amount: 400,
          merchantName: 'Flipkart',
          category: 'Shopping',
          type: TransactionType.credit,
          date: DateTime(2026, 12, 10, 12),
          bankName: 'HDFC Bank',
          accountNumber: '4321',
          isFromCard: true,
        ),
      );
      cards = await ledger.getCreditCardSummaries(
        now: DateTime(2026, 12, 10),
      );
      expect(cards.first.outstandingDue, 900.0);

      // Second card at the same bank must stay strictly isolated by last4
      await ledger.saveCreditCard(
        cardName: 'HDFC Regalia',
        bankName: 'HDFC Bank',
        last4: '8899',
        creditLimit: 50000,
      );
      await DatabaseHelper.instance.create(
        Transaction(
          amount: 1200,
          merchantName: 'BookMyShow',
          category: 'Entertainment',
          type: TransactionType.credit,
          date: DateTime(2026, 12, 10, 15),
          bankName: 'HDFC Bank',
          accountNumber: '8899',
          isFromCard: true,
        ),
      );
      cards = await ledger.getCreditCardSummaries(
        now: DateTime(2026, 12, 10),
      );
      final millennia = cards.firstWhere((c) => c.last4 == '4321');
      final regalia = cards.firstWhere((c) => c.last4 == '8899');
      expect(millennia.outstandingDue, 900.0);
      expect(regalia.outstandingDue, 1200.0);
      expect(regalia.paidAmount, 0.0);
    });

    test('manages loans, auto-settles on full payment & tracks trips', () async {
      final loanId = await ledger.saveLoan(
        personName: 'Rohan',
        direction: 'LENT',
        principalAmount: 2000,
        notes: 'Goa split',
      );
      await ledger.addLoanPayment(loanId: loanId, amount: 1200);
      var loans = await ledger.getLoans();
      expect(loans.first.remainingAmount, 800.0);
      expect(loans.first.isSettled, isFalse);

      await ledger.addLoanPayment(loanId: loanId, amount: 800);
      loans = await ledger.getLoans();
      expect(loans.first.isSettled, isTrue);

      await DatabaseHelper.instance.create(
        Transaction(
          amount: 1400,
          merchantName: 'Indigo Flight',
          category: 'Travel',
          type: TransactionType.expense,
          date: DateTime(2026, 12, 6),
          reimbursementStatus: 'pending',
        ),
      );
      final groupId = await ledger.saveTransactionGroup(
        TransactionGroup(
          name: 'Bengaluru Work Trip',
          startDate: DateTime(2026, 12, 5),
          endDate: DateTime(2026, 12, 7),
          autoAttach: true,
        ),
      );
      final cats = await ledger.getGroupCategoryTotals(groupId);
      expect(cats['Travel'], 1400.0);

      final reimb = await ledger.getReimbursableTransactions();
      expect(reimb, hasLength(1));
    });

    test('paired transfer timeline avoids double-counting, unlink preserves income leg regardless of id order, and trips skip transfers', () async {
      // Create inflow row FIRST (lower id) and outflow row SECOND (higher id)
      final inId = await DatabaseHelper.instance.create(
        Transaction(
          amount: 5000,
          merchantName: 'From HDFC',
          category: 'Income',
          type: TransactionType.income,
          date: DateTime(2026, 12, 8, 10, 0),
          bankName: 'SBI',
          accountNumber: '9999',
          balance: 15000,
        ),
      );
      final outId = await DatabaseHelper.instance.create(
        Transaction(
          amount: 5000,
          merchantName: 'To SBI',
          category: 'Food & Dining',
          type: TransactionType.expense,
          date: DateTime(2026, 12, 8, 10, 1),
          bankName: 'HDFC Bank',
          accountNumber: '1111',
          balance: 20000,
        ),
      );

      final pairId = await ledger.linkTransferPair(
        outflowId: outId,
        inflowId: inId,
      );

      final all = await DatabaseHelper.instance.readAllTransactions();
      final hdfcTimeline = SmartLedgerService.computeLedgerTimeline(
        allTransactions: all,
        accountNumber: '1111',
        bankName: 'HDFC Bank',
        currentStoredBalance: 20000,
      );
      expect(hdfcTimeline.transactions, hasLength(1));
      expect(hdfcTimeline.openingBalance, 25000.0);
      expect(hdfcTimeline.computedBalance, 20000.0);
      expect(hdfcTimeline.discrepancies, isEmpty);

      final sbiTimeline = SmartLedgerService.computeLedgerTimeline(
        allTransactions: all,
        accountNumber: '9999',
        bankName: 'SBI',
        currentStoredBalance: 15000,
      );
      expect(sbiTimeline.transactions, hasLength(1));
      expect(sbiTimeline.openingBalance, 10000.0);
      expect(sbiTimeline.computedBalance, 15000.0);
      expect(sbiTimeline.discrepancies, isEmpty);

      final tripId = await ledger.saveTransactionGroup(
        TransactionGroup(
          name: 'Trip With Transfer',
          startDate: DateTime(2026, 12, 8),
          endDate: DateTime(2026, 12, 8),
          autoAttach: true,
        ),
      );
      final tripTotals = await ledger.getGroupCategoryTotals(tripId);
      expect(tripTotals, isEmpty);

      await ledger.unlinkTransferPair(pairId);
      final afterUnlink = await DatabaseHelper.instance.readAllTransactions();
      final restoredIn = afterUnlink.firstWhere((t) => t.id == inId);
      final restoredOut = afterUnlink.firstWhere((t) => t.id == outId);
      expect(restoredIn.type, TransactionType.income);
      expect(restoredOut.type, TransactionType.expense);
    });
  });
}
