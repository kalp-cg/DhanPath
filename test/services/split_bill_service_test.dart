import 'dart:ffi';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;
import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/services/database_helper.dart';
import 'package:dhanpath/services/split_bill_service.dart';

void main() {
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

  group('SplitBillService pure logic', () {
    test('calculateEqualShares splits ₹100 among 3 people without paise drift', () {
      final res = SplitBillService.calculateEqualShares(
        totalAmount: 100,
        totalPeople: 3,
        includeMe: true,
      );
      expect(res.othersShares, [33.33, 33.33]);
      expect(res.myShare, 33.34);
      final total = res.othersShares.fold(0.0, (a, b) => a + b) + res.myShare;
      expect(total, 100.0);
    });

    test('calculateEqualShares without me distributes remainder fairly', () {
      final res = SplitBillService.calculateEqualShares(
        totalAmount: 100,
        totalPeople: 3,
        includeMe: false,
      );
      expect(res.othersShares, [33.34, 33.33, 33.33]);
      expect(res.myShare, 0.0);
    });

    test('summarizeByPerson computes net udhaar across bills', () {
      final bills = [
        SplitBillRecord(
          id: 1,
          billName: 'Chai & Samosa',
          totalAmount: 300,
          transactionId: 10,
          billDate: DateTime(2026, 12, 8),
          isPaidByMe: true,
          status: 'pending',
          participants: const [
            SplitPersonRecord(
              id: 1,
              splitBillId: 1,
              personName: 'Rahul',
              shareAmount: 150,
              isPaid: false,
            ),
            SplitPersonRecord(
              id: 2,
              splitBillId: 1,
              personName: 'Amit',
              shareAmount: 100,
              isPaid: true,
            ),
          ],
        ),
        SplitBillRecord(
          id: 2,
          billName: 'Auto',
          totalAmount: 100,
          transactionId: null,
          billDate: DateTime(2026, 12, 8),
          isPaidByMe: false,
          status: 'pending',
          participants: const [
            SplitPersonRecord(
              id: 3,
              splitBillId: 2,
              personName: 'rahul',
              shareAmount: 50,
              isPaid: false,
            ),
          ],
        ),
      ];

      final summary = SplitBillService.summarizeByPerson(bills);
      expect(summary, hasLength(1));
      expect(summary.single.personName, 'Rahul');
      expect(summary.single.owedToMe, 150);
      expect(summary.single.iOwe, 50);
      expect(summary.single.net, 100);
      expect(summary.single.unsettledBillCount, 2);
    });

    test('buildReminderMessage stays concise and hides sensitive info', () {
      final msg = SplitBillService.buildReminderMessage(
        personName: 'Rahul',
        amount: 250,
        billNames: const ['Lunch', 'Chai'],
      );
      expect(msg, contains('Rahul'));
      expect(msg, contains('₹250'));
      expect(msg, contains('Lunch, Chai'));
    });
  });

  group('v22 migration', () {
    late Database db;

    setUp(() async {
      db = await databaseFactoryFfiNoIsolate.openDatabase(inMemoryDatabasePath);
      await db.execute('''
        CREATE TABLE transactions (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          amount REAL NOT NULL
        )
      ''');
      await db.execute('''
        CREATE TABLE split_bills (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          bill_name TEXT NOT NULL,
          total_amount REAL NOT NULL,
          transaction_id INTEGER NOT NULL,
          bill_date TEXT NOT NULL,
          notes TEXT,
          is_paid_by_me INTEGER DEFAULT 1,
          status TEXT NOT NULL,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL
        )
      ''');
      await db.execute('''
        CREATE TABLE split_persons (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          split_bill_id INTEGER NOT NULL,
          person_name TEXT NOT NULL,
          share_amount REAL NOT NULL,
          is_paid INTEGER DEFAULT 0,
          paid_date TEXT,
          payment_method TEXT,
          created_at TEXT NOT NULL
        )
      ''');
    });

    tearDown(() => db.close());

    test('preserves existing rows, normalizes fullPaid, allows null transaction_id', () async {
      final now = DateTime(2026, 12, 8).toIso8601String();
      await db.insert('split_bills', {
        'bill_name': 'Dinner',
        'total_amount': 600,
        'transaction_id': 42,
        'bill_date': now,
        'is_paid_by_me': 1,
        'status': 'fullPaid',
        'created_at': now,
        'updated_at': now,
      });

      await DatabaseHelper.migrateSplitBillsV22(db);

      final rows = await db.query('split_bills');
      expect(rows, hasLength(1));
      expect(rows.single['status'], 'settled');
      expect(rows.single['transaction_id'], 42);

      // Standalone bill without transaction_id now succeeds
      final id = await db.insert('split_bills', {
        'bill_name': 'Cab',
        'total_amount': 200,
        'transaction_id': null,
        'bill_date': now,
        'is_paid_by_me': 0,
        'status': 'pending',
        'created_at': now,
        'updated_at': now,
      });
      expect(id, greaterThan(1));
    });
  });

  group('SplitBillService SQLite round-trip', () {
    late Directory tempDir;
    late SplitBillService service;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('dhanpath_split_test_');
      await DatabaseHelper.instance.close();
      await databaseFactory.setDatabasesPath(tempDir.path);
      service = SplitBillService();
    });

    tearDown(() async {
      await DatabaseHelper.instance.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('creates, partially settles, settles all, and deletes splits accurately', () async {
      final txnId = await DatabaseHelper.instance.create(
        Transaction(
          amount: 450,
          merchantName: 'Swiggy Lunch',
          category: 'Food & Dining',
          type: TransactionType.expense,
          date: DateTime(2026, 12, 8, 13),
        ),
      );
      final txn = Transaction(
        id: txnId,
        amount: 450,
        merchantName: 'Swiggy Lunch',
        category: 'Food & Dining',
        type: TransactionType.expense,
        date: DateTime(2026, 12, 8, 13),
      );

      final billId = await service.createSplitForTransaction(
        transaction: txn,
        participants: const [
          SplitParticipantInput(name: 'Rahul', shareAmount: 150),
          SplitParticipantInput(name: 'Amit', shareAmount: 150),
        ],
      );

      await service.createStandaloneUdhaar(
        billName: 'Auto Share',
        totalAmount: 120,
        isPaidByMe: false,
        participants: const [
          SplitParticipantInput(name: 'Rahul', shareAmount: 60),
        ],
      );

      var totals = await service.getTotals();
      expect(totals.owedToMe, 300);
      expect(totals.iOwe, 60);

      final linked = await service.getSplitForTransaction(txnId);
      expect(linked, isNotNull);
      expect(linked!.myShare, 150);
      expect(linked.status, 'pending');

      // Partial settle: mark Amit paid
      final amit = linked.participants.firstWhere((p) => p.personName == 'Amit');
      await service.markParticipantPaid(
        splitBillId: billId,
        participantId: amit.id,
      );

      final afterPartial = await service.getSplitForTransaction(txnId);
      expect(afterPartial!.status, 'partial');
      totals = await service.getTotals();
      expect(totals.owedToMe, 150);
      expect(totals.iOwe, 60);

      // Settle all for Rahul settles both the lunch bill and the auto udhaar
      final settled = await service.settleAllForPerson('Rahul');
      expect(settled, 2);

      totals = await service.getTotals();
      expect(totals.owedToMe, 0);
      expect(totals.iOwe, 0);

      final all = await service.getAllSplits();
      expect(all.every((b) => b.isSettled), isTrue);

      await service.deleteSplit(billId);
      expect(await service.getSplitForTransaction(txnId), isNull);
    });

    test('rejects invalid split inputs with ArgumentError', () async {
      final txn = Transaction(
        id: 1,
        amount: 200,
        merchantName: 'Coffee',
        category: 'Food & Dining',
        type: TransactionType.expense,
        date: DateTime(2026, 12, 8),
      );

      await expectLater(
        service.createSplitForTransaction(
          transaction: txn,
          participants: const [SplitParticipantInput(name: '   ', shareAmount: 100)],
        ),
        throwsArgumentError,
      );
      await expectLater(
        service.createSplitForTransaction(
          transaction: txn,
          participants: const [SplitParticipantInput(name: 'Rahul', shareAmount: 0)],
        ),
        throwsArgumentError,
      );
      await expectLater(
        service.createSplitForTransaction(
          transaction: txn,
          participants: const [
            SplitParticipantInput(name: 'Rahul', shareAmount: 250),
          ],
        ),
        throwsArgumentError,
      );
      await expectLater(
        service.createStandaloneUdhaar(
          billName: '',
          totalAmount: 100,
          isPaidByMe: true,
          participants: const [SplitParticipantInput(name: 'Rahul', shareAmount: 50)],
        ),
        throwsArgumentError,
      );
      await expectLater(
        service.createStandaloneUdhaar(
          billName: 'Chai',
          totalAmount: 10,
          isPaidByMe: true,
          participants: const [
            SplitParticipantInput(name: 'Rahul', shareAmount: 0.004),
          ],
        ),
        throwsArgumentError,
      );
    });

    test('soft-deleted linked transaction hides split until restored', () async {
      final txnId = await DatabaseHelper.instance.create(
        Transaction(
          amount: 500,
          merchantName: 'Dinner',
          category: 'Food & Dining',
          type: TransactionType.expense,
          date: DateTime(2026, 12, 8),
        ),
      );
      final txn = Transaction(
        id: txnId,
        amount: 500,
        merchantName: 'Dinner',
        category: 'Food & Dining',
        type: TransactionType.expense,
        date: DateTime(2026, 12, 8),
      );
      await service.createSplitForTransaction(
        transaction: txn,
        participants: const [SplitParticipantInput(name: 'Neha', shareAmount: 250)],
      );
      expect((await service.getTotals()).owedToMe, 250);

      final db = await DatabaseHelper.instance.database;
      await db.update(
        'transactions',
        {'is_deleted': 1},
        where: 'id = ?',
        whereArgs: [txnId],
      );

      expect(await service.getAllSplits(), isEmpty);
      expect(await service.getSplitForTransaction(txnId), isNull);
      expect((await service.getTotals()).owedToMe, 0);

      await db.update(
        'transactions',
        {'is_deleted': 0},
        where: 'id = ?',
        whereArgs: [txnId],
      );
      expect((await service.getTotals()).owedToMe, 250);
    });

    test('editing transaction split preserves paid state for matching shares', () async {
      final txnId = await DatabaseHelper.instance.create(
        Transaction(
          amount: 600,
          merchantName: 'Team Lunch',
          category: 'Food & Dining',
          type: TransactionType.expense,
          date: DateTime(2026, 12, 8),
        ),
      );
      final txn = Transaction(
        id: txnId,
        amount: 600,
        merchantName: 'Team Lunch',
        category: 'Food & Dining',
        type: TransactionType.expense,
        date: DateTime(2026, 12, 8),
      );

      final firstId = await service.createSplitForTransaction(
        transaction: txn,
        participants: const [
          SplitParticipantInput(name: 'Rahul', shareAmount: 200),
          SplitParticipantInput(name: 'Amit', shareAmount: 200),
        ],
      );
      final initial = await service.getSplitForTransaction(txnId);
      final rahul = initial!.participants.firstWhere((p) => p.personName == 'Rahul');
      await service.markParticipantPaid(splitBillId: firstId, participantId: rahul.id);

      await service.createSplitForTransaction(
        transaction: txn,
        participants: const [
          SplitParticipantInput(name: 'Rahul', shareAmount: 200),
          SplitParticipantInput(name: 'Priya', shareAmount: 200),
        ],
      );

      final updated = await service.getSplitForTransaction(txnId);
      expect(updated, isNotNull);
      expect(updated!.status, 'partial');
      expect(updated.participants.firstWhere((p) => p.personName == 'Rahul').isPaid, isTrue);
      expect(updated.participants.firstWhere((p) => p.personName == 'Priya').isPaid, isFalse);
      expect((await service.getTotals()).owedToMe, 200);
    });
  });
}
