import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart' hide Transaction;
import '../core/categories.dart';
import '../models/transaction_model.dart';
import 'database_helper.dart';

class TransferPairCandidate {
  final Transaction outflow;
  final Transaction inflow;
  final String fromLabel;
  final String toLabel;

  const TransferPairCandidate({
    required this.outflow,
    required this.inflow,
    required this.fromLabel,
    required this.toLabel,
  });
}

class BalanceHistoryPoint {
  final DateTime date;
  final double balance;
  final bool isReported;
  final String label;

  const BalanceHistoryPoint({
    required this.date,
    required this.balance,
    required this.isReported,
    required this.label,
  });
}

class BalanceDiscrepancy {
  final Transaction transaction;
  final double expectedBalance;
  final double reportedBalance;
  final double delta;

  const BalanceDiscrepancy({
    required this.transaction,
    required this.expectedBalance,
    required this.reportedBalance,
    required this.delta,
  });
}

class AccountLedgerSummary {
  final double? openingBalance;
  final double? computedBalance;
  final double? latestReportedBalance;
  final List<BalanceDiscrepancy> discrepancies;
  final List<BalanceHistoryPoint> history;
  final List<Transaction> transactions;

  const AccountLedgerSummary({
    required this.openingBalance,
    required this.computedBalance,
    required this.latestReportedBalance,
    required this.discrepancies,
    required this.history,
    required this.transactions,
  });
}

class CreditCardSummary {
  final int? cardId;
  final String cardName;
  final String bankName;
  final String last4;
  final double creditLimit;
  final double? availableCredit;
  final double cycleSpend;
  final double statementAmount;
  final double paidAmount;
  final double outstandingDue;
  final String? dueDate;

  const CreditCardSummary({
    this.cardId,
    required this.cardName,
    required this.bankName,
    required this.last4,
    required this.creditLimit,
    required this.availableCredit,
    required this.cycleSpend,
    required this.statementAmount,
    required this.paidAmount,
    required this.outstandingDue,
    this.dueDate,
  });

  double get utilizationRatio =>
      creditLimit > 0 ? (outstandingDue / creditLimit).clamp(0.0, 1.0) : 0.0;
}

class LoanPaymentRecord {
  final int? id;
  final int loanId;
  final double amount;
  final DateTime paidDate;
  final String? notes;
  final int? transactionId;

  const LoanPaymentRecord({
    this.id,
    required this.loanId,
    required this.amount,
    required this.paidDate,
    this.notes,
    this.transactionId,
  });

  factory LoanPaymentRecord.fromMap(Map<String, dynamic> map) {
    return LoanPaymentRecord(
      id: (map['id'] as num?)?.toInt(),
      loanId: (map['loan_id'] as num).toInt(),
      amount: (map['amount'] as num).toDouble(),
      paidDate:
          DateTime.tryParse((map['paid_date'] ?? '').toString()) ??
          DateTime.now(),
      notes: map['notes'] as String?,
      transactionId: (map['transaction_id'] as num?)?.toInt(),
    );
  }
}

class LoanRecord {
  final int? id;
  final String personName;
  final String direction; // 'LENT' | 'BORROWED'
  final double principalAmount;
  final double paidAmount;
  final String currency;
  final DateTime? dueDate;
  final String? notes;
  final String status; // 'active' | 'settled'
  final List<LoanPaymentRecord> payments;

  const LoanRecord({
    this.id,
    required this.personName,
    required this.direction,
    required this.principalAmount,
    this.paidAmount = 0,
    this.currency = 'INR',
    this.dueDate,
    this.notes,
    this.status = 'active',
    this.payments = const [],
  });

  double get remainingAmount => max(0.0, principalAmount - paidAmount);
  bool get isSettled => status == 'settled' || remainingAmount <= 0.01;
}

class TransactionGroup {
  final int? id;
  final String name;
  final DateTime startDate;
  final DateTime endDate;
  final bool autoAttach;
  final String? notes;

  const TransactionGroup({
    this.id,
    required this.name,
    required this.startDate,
    required this.endDate,
    this.autoAttach = false,
    this.notes,
  });

  factory TransactionGroup.fromMap(Map<String, dynamic> map) {
    return TransactionGroup(
      id: (map['id'] as num?)?.toInt(),
      name: (map['name'] ?? '').toString(),
      startDate:
          DateTime.tryParse((map['start_date'] ?? '').toString()) ??
          DateTime.now(),
      endDate:
          DateTime.tryParse((map['end_date'] ?? '').toString()) ??
          DateTime.now(),
      autoAttach: (map['auto_attach'] as num?)?.toInt() == 1,
      notes: map['notes'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    final now = DateTime.now().toIso8601String();
    return {
      if (id != null) 'id': id,
      'name': name.trim(),
      'start_date': startDate.toIso8601String(),
      'end_date': endDate.toIso8601String(),
      'auto_attach': autoAttach ? 1 : 0,
      'notes': notes?.trim(),
      'created_at': now,
      'updated_at': now,
    };
  }
}

class SmartLedgerService {
  /// Returns true when [t] should count toward Income, Expense, Budgets & Reports.
  /// Excludes soft-deleted items, user-excluded items, paired self-transfers,
  /// and standalone balance snapshots.
  static bool countsInAnalytics(Transaction t) {
    if (t.isDeleted || t.excludedFromAnalytics) return false;
    if (t.transferPairId != null) return false;
    if (t.type == TransactionType.transfer ||
        t.type == TransactionType.balance_update) {
      return false;
    }
    return true;
  }

  /// Counts total transfer money moved without double-counting paired legs.
  static double uniqueTransferVolume(Iterable<Transaction> transactions) {
    final seenPairs = <int>{};
    double total = 0.0;
    for (final t in transactions) {
      if (t.isDeleted) continue;
      if (t.transferPairId != null) {
        if (seenPairs.add(t.transferPairId!)) {
          total += t.amount;
        }
      } else if (t.type == TransactionType.transfer) {
        total += t.amount;
      }
    }
    return total;
  }

  static String _accountLabel(Transaction t) {
    final bank = (t.bankName ?? '').trim();
    final acc = (t.accountNumber ?? '').trim();
    if (bank.isNotEmpty && acc.isNotEmpty) return '$bank (XX$acc)';
    if (bank.isNotEmpty) return bank;
    if (acc.isNotEmpty) return 'XX$acc';
    return 'Account';
  }

  static String _accountIdentityKey(Transaction t) {
    final bank = (t.bankName ?? '').trim().toLowerCase();
    final acc = (t.accountNumber ?? '').trim().toLowerCase();
    if (acc.isNotEmpty) return '$bank::$acc';
    return bank;
  }

  // ── 1. Paired Transfer Detection & Linking ────────────────────────────

  /// Pure detector returning likely unpaired self-transfer candidates within 24h.
  static List<TransferPairCandidate> detectTransferCandidates(
    List<Transaction> transactions, {
    Duration window = const Duration(hours: 24),
  }) {
    final live = transactions
        .where((t) => !t.isDeleted && t.id != null && t.transferPairId == null)
        .toList();
    final outflows = live
        .where(
          (t) =>
              t.type == TransactionType.expense ||
              t.type == TransactionType.transfer,
        )
        .toList();
    final inflows = live
        .where((t) => t.type == TransactionType.income)
        .toList();

    final usedInflows = <int>{};
    final usedOutflows = <int>{};
    final pairs = <TransferPairCandidate>[];

    for (final outTx in outflows) {
      if (usedOutflows.contains(outTx.id)) continue;
      final outKey = _accountIdentityKey(outTx);
      Transaction? match;

      for (final inTx in inflows) {
        if (usedInflows.contains(inTx.id)) continue;
        if ((outTx.amount - inTx.amount).abs() > 0.01) continue;
        if (outTx.date.difference(inTx.date).abs() > window) continue;
        final inKey = _accountIdentityKey(inTx);
        if (outKey.isEmpty || inKey.isEmpty || outKey == inKey) continue;
        match = inTx;
        break;
      }

      if (match != null) {
        usedOutflows.add(outTx.id!);
        usedInflows.add(match.id!);
        pairs.add(
          TransferPairCandidate(
            outflow: outTx,
            inflow: match,
            fromLabel: _accountLabel(outTx),
            toLabel: _accountLabel(match),
          ),
        );
      }
    }
    return pairs;
  }

  Future<int> linkTransferPair({
    required int outflowId,
    required int inflowId,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final pairId = min(outflowId, inflowId);

    await db.transaction((txn) async {
      final rows = await txn.query(
        'transactions',
        where: 'id IN (?, ?) AND is_deleted = 0',
        whereArgs: [outflowId, inflowId],
      );
      if (rows.length != 2) return;
      final txA = Transaction.fromMap(
        rows.firstWhere((r) => (r['id'] as num).toInt() == outflowId),
      );
      final txB = Transaction.fromMap(
        rows.firstWhere((r) => (r['id'] as num).toInt() == inflowId),
      );
      final fromBank = _accountLabel(txA);
      final toBank = _accountLabel(txB);

      final common = {
        'type': TransactionType.transfer.name,
        'category': 'Transfers',
        'transfer_pair_id': pairId,
        'transfer_from_bank': fromBank,
        'transfer_to_bank': toBank,
        'from_account': txA.accountNumber ?? fromBank,
        'to_account': txB.accountNumber ?? toBank,
      };
      await txn.update(
        'transactions',
        common,
        where: 'id = ?',
        whereArgs: [outflowId],
      );
      await txn.update(
        'transactions',
        common,
        where: 'id = ?',
        whereArgs: [inflowId],
      );
    });
    return pairId;
  }

  Future<void> unlinkTransferPair(int pairId) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(
      'transactions',
      where: 'transfer_pair_id = ?',
      whereArgs: [pairId],
      orderBy: 'id ASC',
    );
    if (rows.isEmpty) return;

    await db.transaction((txn) async {
      for (int i = 0; i < rows.length; i++) {
        final t = Transaction.fromMap(rows[i]);
        final acc = (t.accountNumber ?? '').trim().toLowerCase();
        final fromAcc = (t.fromAccount ?? '').trim().toLowerCase();
        final toAcc = (t.toAccount ?? '').trim().toLowerCase();
        final bank = (t.bankName ?? '').trim().toLowerCase();
        final fromBank = (t.transferFromBank ?? '').trim().toLowerCase();
        final toBank = (t.transferToBank ?? '').trim().toLowerCase();

        final bool isSource;
        if (acc.isNotEmpty && fromAcc != toAcc && (acc == fromAcc || acc == toAcc)) {
          isSource = acc == fromAcc;
        } else if (bank.isNotEmpty && fromBank != toBank &&
            (fromBank.startsWith(bank) || toBank.startsWith(bank))) {
          isSource = fromBank.startsWith(bank);
        } else {
          isSource = rows.length == 2 && i == 0;
        }
        await txn.update(
          'transactions',
          {
            'transfer_pair_id': null,
            'transfer_from_bank': null,
            'transfer_to_bank': null,
            'from_account': null,
            'to_account': null,
            'type': isSource
                ? TransactionType.expense.name
                : TransactionType.income.name,
          },
          where: 'id = ?',
          whereArgs: [t.id],
        );
      }
    });
  }

  Future<int> autoLinkDetectedTransfers() async {
    final txns = await DatabaseHelper.instance.readAllTransactions();
    final candidates = detectTransferCandidates(txns);
    int linked = 0;
    for (final c in candidates) {
      await linkTransferPair(outflowId: c.outflow.id!, inflowId: c.inflow.id!);
      linked++;
    }
    return linked;
  }

  // ── 2. ATM Withdrawal -> Cash Wallet Routing ──────────────────────────

  static bool isAtmWithdrawalCandidate(Transaction t) {
    if (t.isDeleted || t.transferPairId != null) return false;
    if (t.type != TransactionType.expense) return false;
    final merch = t.merchantName.trim().toLowerCase();
    final body = (t.smsBody ?? '').toLowerCase();
    return merch == 'atm' ||
        merch.contains('atm cash') ||
        merch.contains('atm withdrawal') ||
        (body.contains('atm') &&
            (body.contains('withdrawn') || body.contains('cash')));
  }

  Future<int> ensureCashWalletAccount({DatabaseExecutor? db}) async {
    final executor = db ?? await DatabaseHelper.instance.database;
    final existing = await executor.query(
      'accounts',
      where: "account_number = 'CASH' OR LOWER(bank_name) = 'cash wallet'",
      limit: 1,
    );
    if (existing.isNotEmpty) {
      final row = existing.first;
      final id = (row['id'] as num).toInt();
      if ((row['is_active'] as num?)?.toInt() == 0) {
        await executor.update(
          'accounts',
          {'is_active': 1},
          where: 'id = ?',
          whereArgs: [id],
        );
      }
      return id;
    }
    return await executor.insert('accounts', {
      'bank_name': 'Cash Wallet',
      'account_number': 'CASH',
      'account_type': 'Cash',
      'current_balance': 0.0,
      'is_active': 1,
    });
  }

  /// Routes an ATM cash withdrawal into a paired transfer to Cash Wallet so
  /// cash on hand rises without inflating monthly expenses.
  Future<int?> routeAtmWithdrawalToCash(int atmTransactionId) async {
    final db = await DatabaseHelper.instance.database;
    int? pairId;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'transactions',
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [atmTransactionId],
        limit: 1,
      );
      if (rows.isEmpty) return;
      final atmTx = Transaction.fromMap(rows.first);
      if (atmTx.transferPairId != null) {
        pairId = atmTx.transferPairId;
        return;
      }

      final walletId = await ensureCashWalletAccount(db: txn);
      final sourceLabel = _accountLabel(atmTx);
      pairId = atmTx.id!;

      final cashLegId = await txn.insert('transactions', {
        'amount': atmTx.amount,
        'merchant_name': 'ATM Cash Top-up',
        'category': 'Transfers',
        'type': TransactionType.transfer.name,
        'date': atmTx.date.toIso8601String(),
        'description': 'Auto-routed ATM withdrawal from $sourceLabel',
        'bank_name': 'Cash Wallet',
        'account_number': 'CASH',
        'is_recurring': 0,
        'is_deleted': 0,
        'is_from_card': 0,
        'currency': atmTx.currency,
        'from_account': atmTx.accountNumber ?? sourceLabel,
        'to_account': 'CASH',
        'transfer_pair_id': pairId,
        'transfer_from_bank': sourceLabel,
        'transfer_to_bank': 'Cash Wallet (XXCASH)',
        'excluded_from_analytics': 0,
      });

      await txn.update(
        'transactions',
        {
          'type': TransactionType.transfer.name,
          'category': 'Transfers',
          'transfer_pair_id': pairId,
          'transfer_from_bank': sourceLabel,
          'transfer_to_bank': 'Cash Wallet (XXCASH)',
          'from_account': atmTx.accountNumber ?? sourceLabel,
          'to_account': 'CASH',
        },
        where: 'id = ?',
        whereArgs: [atmTx.id],
      );

      final walletRow = (await txn.query(
        'accounts',
        where: 'id = ?',
        whereArgs: [walletId],
      )).first;
      final prevCash = (walletRow['current_balance'] as num?)?.toDouble() ?? 0.0;
      await txn.update(
        'accounts',
        {'current_balance': prevCash + atmTx.amount},
        where: 'id = ?',
        whereArgs: [walletId],
      );
      debugPrint('Routed ATM txn ${atmTx.id} -> Cash Wallet leg $cashLegId');
    });
    return pairId;
  }

  // ── 3. Account Balance Timeline, Discrepancies, Merge & Visibility ────

  static bool matchesAccount(
    Transaction t, {
    required String accountNumber,
    String? bankName,
  }) {
    final acc = accountNumber.trim().toLowerCase();
    final tAcc = (t.accountNumber ?? '').trim().toLowerCase();
    final tFrom = (t.fromAccount ?? '').trim().toLowerCase();
    final tTo = (t.toAccount ?? '').trim().toLowerCase();

    if (t.transferPairId != null) {
      if (acc.isNotEmpty && tAcc.isNotEmpty) return tAcc == acc;
      if (tAcc.isEmpty && bankName != null && bankName.isNotEmpty) {
        return (t.bankName ?? '').trim().toLowerCase() ==
            bankName.trim().toLowerCase();
      }
      return false;
    }

    if (acc.isNotEmpty) {
      if (tAcc == acc) return true;
      if (tFrom == acc || tTo == acc) return true;
    }
    if (tAcc.isEmpty && bankName != null && bankName.isNotEmpty) {
      return (t.bankName ?? '').trim().toLowerCase() ==
          bankName.trim().toLowerCase();
    }
    return false;
  }

  /// Pure ledger calculation for one account: computes chronological balance
  /// evolution and flags discrepancies > ₹1 whenever an SMS reports a balance
  /// that disagrees with the running calculation.
  static AccountLedgerSummary computeLedgerTimeline({
    required List<Transaction> allTransactions,
    required String accountNumber,
    String? bankName,
    double? currentStoredBalance,
  }) {
    final accountTxns = allTransactions
        .where(
          (t) =>
              !t.isDeleted &&
              matchesAccount(
                t,
                accountNumber: accountNumber,
                bankName: bankName,
              ),
        )
        .toList()
      ..sort((a, b) {
        final cmp = a.date.compareTo(b.date);
        return cmp != 0 ? cmp : (a.id ?? 0).compareTo(b.id ?? 0);
      });

    if (accountTxns.isEmpty) {
      return AccountLedgerSummary(
        openingBalance: currentStoredBalance,
        computedBalance: currentStoredBalance,
        latestReportedBalance: currentStoredBalance,
        discrepancies: const [],
        history: currentStoredBalance != null
            ? [
                BalanceHistoryPoint(
                  date: DateTime.now(),
                  balance: currentStoredBalance,
                  isReported: true,
                  label: 'Stored Balance',
                ),
              ]
            : const [],
        transactions: const [],
      );
    }

    final accLower = accountNumber.trim().toLowerCase();
    double signedDeltaForAccount(Transaction t) {
      if (t.type == TransactionType.balance_update) return 0.0;
      if (t.type == TransactionType.transfer) {
        final toAcc = (t.toAccount ?? '').trim().toLowerCase();
        final fromAcc = (t.fromAccount ?? '').trim().toLowerCase();
        final tAcc = (t.accountNumber ?? '').trim().toLowerCase();
        if (t.transferPairId != null) {
          if (tAcc.isNotEmpty && toAcc != fromAcc) {
            if (tAcc == toAcc) return t.amount;
            if (tAcc == fromAcc) return -t.amount;
          }
          final bank = (t.bankName ?? '').trim().toLowerCase();
          final toBank = (t.transferToBank ?? '').trim().toLowerCase();
          final fromBank = (t.transferFromBank ?? '').trim().toLowerCase();
          if (bank.isNotEmpty && toBank != fromBank) {
            if (toBank.startsWith(bank)) return t.amount;
            if (fromBank.startsWith(bank)) return -t.amount;
          }
        }
        if (toAcc == accLower && fromAcc != accLower) return t.amount;
        if (fromAcc == accLower && toAcc != accLower) return -t.amount;
        if (tAcc == accLower && toAcc == accLower) return t.amount;
        return -t.amount;
      }
      if (t.type == TransactionType.income) return t.amount;
      return -t.amount;
    }

    double? runningBalance;
    double? openingBalance;
    double? latestReported;
    final discrepancies = <BalanceDiscrepancy>[];
    final history = <BalanceHistoryPoint>[];

    // Anchor at the first transaction that carries an SMS-reported balance so
    // transactions prior to app installation never create false discrepancies.
    final firstReportedIdx = accountTxns.indexWhere((t) => t.balance != null);
    if (firstReportedIdx >= 0) {
      runningBalance =
          accountTxns[firstReportedIdx].balance! -
          signedDeltaForAccount(accountTxns[firstReportedIdx]);
      openingBalance = runningBalance;
      for (int j = firstReportedIdx - 1; j >= 0; j--) {
        openingBalance = openingBalance! - signedDeltaForAccount(accountTxns[j]);
      }
      runningBalance = openingBalance;
    } else if (currentStoredBalance != null) {
      var netAll = 0.0;
      for (final t in accountTxns) {
        netAll += signedDeltaForAccount(t);
      }
      openingBalance = currentStoredBalance - netAll;
      runningBalance = openingBalance;
    }

    for (final t in accountTxns) {
      final delta = signedDeltaForAccount(t);
      if (runningBalance != null) {
        final expected = runningBalance + delta;
        if (t.balance != null) {
          latestReported = t.balance;
          if ((t.balance! - expected).abs() > 1.0) {
            discrepancies.add(
              BalanceDiscrepancy(
                transaction: t,
                expectedBalance: expected,
                reportedBalance: t.balance!,
                delta: t.balance! - expected,
              ),
            );
          }
          runningBalance = t.balance!;
        } else {
          runningBalance = expected;
        }
        history.add(
          BalanceHistoryPoint(
            date: t.date,
            balance: runningBalance,
            isReported: t.balance != null,
            label: t.merchantName,
          ),
        );
      } else if (t.balance != null) {
        latestReported = t.balance;
        runningBalance = t.balance;
        history.add(
          BalanceHistoryPoint(
            date: t.date,
            balance: t.balance!,
            isReported: true,
            label: t.merchantName,
          ),
        );
      }
    }

    return AccountLedgerSummary(
      openingBalance: openingBalance,
      computedBalance: runningBalance ?? currentStoredBalance,
      latestReportedBalance: latestReported ?? currentStoredBalance,
      discrepancies: discrepancies,
      history: history,
      transactions: accountTxns.reversed.toList(),
    );
  }

  Future<void> mergeAccounts({
    required int sourceAccountId,
    required int targetAccountId,
  }) async {
    if (sourceAccountId == targetAccountId) return;
    final db = await DatabaseHelper.instance.database;
    await db.transaction((txn) async {
      final srcRows = await txn.query(
        'accounts',
        where: 'id = ?',
        whereArgs: [sourceAccountId],
      );
      final dstRows = await txn.query(
        'accounts',
        where: 'id = ?',
        whereArgs: [targetAccountId],
      );
      if (srcRows.isEmpty || dstRows.isEmpty) return;

      final src = srcRows.first;
      final dst = dstRows.first;
      final srcAcc = (src['account_number'] ?? '').toString();
      final srcBank = (src['bank_name'] ?? '').toString();
      final dstAcc = (dst['account_number'] ?? '').toString();
      final dstBank = (dst['bank_name'] ?? '').toString();

      await txn.update(
        'transactions',
        {'account_number': dstAcc, 'bank_name': dstBank},
        where: 'account_number = ? AND bank_name = ?',
        whereArgs: [srcAcc, srcBank],
      );
      await txn.update(
        'account_balances',
        {'account_number': dstAcc, 'bank_name': dstBank},
        where: 'account_number = ? AND bank_name = ?',
        whereArgs: [srcAcc, srcBank],
      );

      final srcBal = (src['current_balance'] as num?)?.toDouble();
      final dstBal = (dst['current_balance'] as num?)?.toDouble();
      if (srcBal != null && dstBal == null) {
        await txn.update(
          'accounts',
          {'current_balance': srcBal},
          where: 'id = ?',
          whereArgs: [targetAccountId],
        );
      }

      await txn.update(
        'accounts',
        {'is_active': 0},
        where: 'id = ?',
        whereArgs: [sourceAccountId],
      );
    });
  }

  Future<List<Map<String, dynamic>>> getAllAccountsRaw({
    bool includeHidden = false,
  }) async {
    final db = await DatabaseHelper.instance.database;
    return await db.query(
      'accounts',
      where: includeHidden ? null : 'is_active = 1',
      orderBy: 'is_active DESC, bank_name ASC',
    );
  }

  Future<void> setAccountActive(int id, bool active) async {
    final db = await DatabaseHelper.instance.database;
    await db.update(
      'accounts',
      {'is_active': active ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> setAccountBalance(int id, double balance) async {
    final db = await DatabaseHelper.instance.database;
    await db.update(
      'accounts',
      {'current_balance': balance},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ── 4. Credit Cards & Statement Reconciliation ────────────────────────

  Future<List<CreditCardSummary>> getCreditCardSummaries({
    DateTime? now,
  }) async {
    final refNow = now ?? DateTime.now();
    final db = await DatabaseHelper.instance.database;
    final cards = await db.query(
      'credit_cards',
      where: 'is_active = 1',
      orderBy: 'card_name ASC',
    );
    final payments = await db.query('card_statement_payments');
    final allTxns = await DatabaseHelper.instance.readAllTransactions();

    final result = <CreditCardSummary>[];
    final seenCardKeys = <String>{};
    final bankCardCounts = <String, int>{};
    for (final c in cards) {
      final b = (c['bank_name'] ?? '').toString().trim().toLowerCase();
      if (b.isNotEmpty) {
        bankCardCounts[b] = (bankCardCounts[b] ?? 0) + 1;
      }
    }

    for (final c in cards) {
      final last4 = (c['last_4_digits'] ?? '').toString().trim();
      final bank = (c['bank_name'] ?? '').toString().trim();
      final normBank = bank.toLowerCase();
      final limit = (c['credit_limit'] as num?)?.toDouble() ?? 0.0;
      seenCardKeys.add('$normBank|$last4');
      final singleCardAtBank =
          normBank.isEmpty || (bankCardCounts[normBank] ?? 0) <= 1;

      final cardTxns = allTxns.where((t) {
        if (t.isDeleted) return false;
        final tLast4 = (t.accountNumber ?? '').trim();
        final tBank = (t.bankName ?? '').trim().toLowerCase();
        final bankOk = normBank.isEmpty || tBank.isEmpty || tBank == normBank;
        if (last4.isNotEmpty && tLast4.isNotEmpty) {
          return tLast4 == last4 && bankOk;
        }
        return singleCardAtBank &&
            t.isFromCard &&
            normBank.isNotEmpty &&
            tBank == normBank;
      }).toList()
        ..sort((a, b) => b.date.compareTo(a.date));

      final monthStart = DateTime(refNow.year, refNow.month, 1);
      final monthEnd = DateTime(refNow.year, refNow.month + 1, 1);
      final cycleTxns = cardTxns
          .where(
            (t) =>
                (t.type == TransactionType.credit ||
                    t.type == TransactionType.expense) &&
                !t.date.isBefore(monthStart) &&
                t.date.isBefore(monthEnd),
          )
          .toList();
      final cycleSpend = cycleTxns.fold(0.0, (sum, t) => sum + t.amount);

      final cardPayments = payments.where((p) {
        final pLast4 = (p['last4'] ?? '').toString().trim();
        if (pLast4 != last4) return false;
        final pBank = (p['bank_name'] ?? '').toString().trim().toLowerCase();
        if (normBank.isNotEmpty && pBank.isNotEmpty && pBank != normBank) {
          return false;
        }
        final rawDate = (p['statement_date'] ?? p['created_at'] ?? '').toString();
        final dt = DateTime.tryParse(rawDate);
        return dt == null || (!dt.isBefore(monthStart) && dt.isBefore(monthEnd));
      }).toList();

      final paid = cardPayments.fold(
        0.0,
        (sum, p) => sum + ((p['paid_amount'] as num?)?.toDouble() ?? 0.0),
      );
      final stmtAmt = cardPayments.fold(
        0.0,
        (best, p) =>
            max(best, (p['statement_amount'] as num?)?.toDouble() ?? 0.0),
      );

      final latestSmsLimit = cardTxns
          .map((t) => t.creditLimit)
          .whereType<double>()
          .firstOrNull;
      final storedBal = (c['current_balance'] as num?)?.toDouble() ?? 0.0;

      late final double outstanding;
      if (cardPayments.isNotEmpty) {
        DateTime? latestStmtDate;
        for (final p in cardPayments) {
          final rawDate =
              (p['statement_date'] ?? p['created_at'] ?? '').toString();
          final dt = DateTime.tryParse(rawDate);
          if (dt != null &&
              (latestStmtDate == null || dt.isAfter(latestStmtDate))) {
            latestStmtDate = dt;
          }
        }
        final cutoff = latestStmtDate == null
            ? monthEnd
            : DateTime(
                latestStmtDate.year,
                latestStmtDate.month,
                latestStmtDate.day,
                23,
                59,
                59,
                999,
              );
        final billedCycleSpend = cycleTxns
            .where((t) => !t.date.isAfter(cutoff))
            .fold(0.0, (sum, t) => sum + t.amount);
        final unbilledSpend = cycleTxns
            .where((t) => t.date.isAfter(cutoff))
            .fold(0.0, (sum, t) => sum + t.amount);
        final billedBase = max(stmtAmt, max(storedBal, billedCycleSpend));
        outstanding = max(0.0, billedBase + unbilledSpend - paid);
      } else {
        outstanding = max(0.0, max(storedBal, cycleSpend) - paid);
      }

      result.add(
        CreditCardSummary(
          cardId: (c['id'] as num?)?.toInt(),
          cardName: (c['card_name'] ?? '$bank Card').toString(),
          bankName: bank,
          last4: last4,
          creditLimit: limit,
          availableCredit:
              latestSmsLimit ?? (limit > 0 ? max(0.0, limit - outstanding) : null),
          cycleSpend: cycleSpend,
          statementAmount: stmtAmt > 0 ? stmtAmt : cycleSpend,
          paidAmount: paid,
          outstandingDue: outstanding,
          dueDate: c['due_date'] as String?,
        ),
      );
    }

    // Also surface card accounts inferred from SMS/transactions if not yet saved
    final cardAccounts = await db.query(
      'accounts',
      where: "is_active = 1 AND account_type = 'Credit Card'",
    );
    for (final a in cardAccounts) {
      final last4 = (a['account_number'] ?? '').toString().trim();
      final bank = (a['bank_name'] ?? 'Card').toString().trim();
      final normBank = bank.toLowerCase();
      if (seenCardKeys.contains('$normBank|$last4')) continue;
      final cardTxns = allTxns.where((t) {
        if (t.isDeleted || (t.accountNumber ?? '').trim() != last4) {
          return false;
        }
        final tBank = (t.bankName ?? '').trim().toLowerCase();
        return normBank.isEmpty || tBank.isEmpty || tBank == normBank;
      }).toList()
        ..sort((a, b) => b.date.compareTo(a.date));
      final latestSmsLimit = cardTxns
          .map((t) => t.creditLimit)
          .whereType<double>()
          .firstOrNull;
      final cycleSpend = cardTxns
          .where(
            (t) =>
                (t.type == TransactionType.credit ||
                    t.type == TransactionType.expense) &&
                t.date.year == refNow.year &&
                t.date.month == refNow.month,
          )
          .fold(0.0, (s, t) => s + t.amount);
      result.add(
        CreditCardSummary(
          cardName: '$bank • $last4',
          bankName: bank,
          last4: last4,
          creditLimit: latestSmsLimit ?? 0.0,
          availableCredit: latestSmsLimit,
          cycleSpend: cycleSpend,
          statementAmount: cycleSpend,
          paidAmount: 0.0,
          outstandingDue: cycleSpend,
        ),
      );
    }

    return result;
  }

  Future<int> saveCreditCard({
    int? id,
    required String cardName,
    required String bankName,
    required String last4,
    String cardType = 'Credit Card',
    required double creditLimit,
    double currentBalance = 0,
    String? statementDate,
    String? dueDate,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final now = DateTime.now().toIso8601String();
    final map = {
      'card_name': cardName.trim(),
      'bank_name': bankName.trim(),
      'last_4_digits': last4.trim(),
      'card_type': cardType,
      'credit_limit': creditLimit,
      'current_balance': currentBalance,
      'statement_date': statementDate,
      'due_date': dueDate,
      'is_active': 1,
      'created_at': now,
      'updated_at': now,
    };
    if (id != null) {
      map.remove('created_at');
      await db.update('credit_cards', map, where: 'id = ?', whereArgs: [id]);
      return id;
    }
    return await db.insert('credit_cards', map);
  }

  Future<void> recordCardStatementPayment({
    required String bankName,
    required String last4,
    required double paidAmount,
    double? statementAmount,
    String? dueDate,
    DateTime? statementDate,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final refDate = statementDate ?? DateTime.now();
    final now = DateTime.now().toIso8601String();
    await db.insert('card_statement_payments', {
      'bank_name': bankName,
      'last4': last4,
      'statement_date': refDate.toIso8601String().split('T').first,
      'statement_amount': statementAmount ?? paidAmount,
      'paid_amount': paidAmount,
      'due_date': dueDate,
      'created_at': now,
    });
  }

  // ── 5. EMIs ───────────────────────────────────────────────────────────

  Future<void> recordEmiInstallment(int emiId) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query('emis', where: 'id = ?', whereArgs: [emiId]);
    if (rows.isEmpty) return;
    final emi = rows.first;
    final paid = (emi['paid_months'] as num?)?.toInt() ?? 0;
    final tenure = (emi['tenure_months'] as num?)?.toInt() ?? 1;
    if (paid >= tenure) return;
    final newPaid = paid + 1;
    final principal = (emi['principal_amount'] as num?)?.toDouble() ?? 0.0;
    final completed = newPaid >= tenure;
    final outstanding = completed
        ? 0.0
        : max(0.0, principal - (principal / tenure) * newPaid);
    await db.update(
      'emis',
      {
        'paid_months': newPaid,
        'current_outstanding': outstanding,
        'is_active': completed ? 0 : 1,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [emiId],
    );
  }

  // ── 6. Loans & Reimbursements ─────────────────────────────────────────

  Future<List<LoanRecord>> getLoans({bool includeSettled = true}) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(
      'loans',
      where: includeSettled ? null : "status != 'settled'",
      orderBy: "CASE WHEN status = 'active' THEN 0 ELSE 1 END, created_at DESC",
    );
    final paymentsRows = await db.query(
      'loan_payments',
      orderBy: 'paid_date DESC',
    );
    final paymentsByLoan = <int, List<LoanPaymentRecord>>{};
    for (final p in paymentsRows) {
      final rec = LoanPaymentRecord.fromMap(p);
      paymentsByLoan.putIfAbsent(rec.loanId, () => []).add(rec);
    }

    return rows.map((r) {
      final id = (r['id'] as num).toInt();
      final payments = paymentsByLoan[id] ?? const <LoanPaymentRecord>[];
      final paid = payments.fold(0.0, (s, p) => s + p.amount);
      return LoanRecord(
        id: id,
        personName: (r['person_name'] ?? '').toString(),
        direction: (r['direction'] ?? 'LENT').toString(),
        principalAmount: (r['principal_amount'] as num).toDouble(),
        paidAmount: paid,
        currency: (r['currency'] ?? 'INR').toString(),
        dueDate: r['due_date'] != null
            ? DateTime.tryParse(r['due_date'].toString())
            : null,
        notes: r['notes'] as String?,
        status: (r['status'] ?? 'active').toString(),
        payments: payments,
      );
    }).toList();
  }

  Future<int> saveLoan({
    int? id,
    required String personName,
    required String direction,
    required double principalAmount,
    DateTime? dueDate,
    String? notes,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final now = DateTime.now().toIso8601String();
    final map = {
      'person_name': personName.trim(),
      'direction': direction,
      'principal_amount': principalAmount,
      'currency': 'INR',
      'due_date': dueDate?.toIso8601String(),
      'notes': notes?.trim(),
      'status': 'active',
      'created_at': now,
      'updated_at': now,
    };
    if (id != null) {
      map.remove('created_at');
      await db.update('loans', map, where: 'id = ?', whereArgs: [id]);
      return id;
    }
    return await db.insert('loans', map);
  }

  Future<void> addLoanPayment({
    required int loanId,
    required double amount,
    DateTime? paidDate,
    String? notes,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final now = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      await txn.insert('loan_payments', {
        'loan_id': loanId,
        'amount': amount,
        'paid_date': (paidDate ?? DateTime.now()).toIso8601String(),
        'notes': notes?.trim(),
        'created_at': now,
      });

      final loanRow = (await txn.query(
        'loans',
        where: 'id = ?',
        whereArgs: [loanId],
      )).firstOrNull;
      if (loanRow == null) return;
      final principal = (loanRow['principal_amount'] as num).toDouble();
      final sumRows = await txn.rawQuery(
        'SELECT COALESCE(SUM(amount), 0) as total FROM loan_payments WHERE loan_id = ?',
        [loanId],
      );
      final paidTotal = (sumRows.first['total'] as num?)?.toDouble() ?? 0.0;
      if (paidTotal >= principal - 0.01) {
        await txn.update(
          'loans',
          {'status': 'settled', 'updated_at': now},
          where: 'id = ?',
          whereArgs: [loanId],
        );
      }
    });
  }

  Future<void> deleteLoan(int id) async {
    final db = await DatabaseHelper.instance.database;
    await db.delete('loan_payments', where: 'loan_id = ?', whereArgs: [id]);
    await db.delete('loans', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Transaction>> getReimbursableTransactions() async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(
      'transactions',
      where: 'reimbursement_status IS NOT NULL AND is_deleted = 0',
      orderBy: 'date DESC',
    );
    return rows.map(Transaction.fromMap).toList();
  }

  Future<void> updateReimbursementStatus(int txnId, String? status) async {
    final db = await DatabaseHelper.instance.database;
    await db.update(
      'transactions',
      {'reimbursement_status': status},
      where: 'id = ?',
      whereArgs: [txnId],
    );
  }

  // ── 7. Trips / Event Groups ───────────────────────────────────────────

  Future<List<TransactionGroup>> getTransactionGroups() async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(
      'transaction_groups',
      orderBy: 'start_date DESC',
    );
    return rows.map(TransactionGroup.fromMap).toList();
  }

  Future<int> saveTransactionGroup(TransactionGroup group) async {
    final db = await DatabaseHelper.instance.database;
    final map = group.toMap();
    late final int savedId;
    if (group.id != null) {
      map.remove('created_at');
      await db.update(
        'transaction_groups',
        map,
        where: 'id = ?',
        whereArgs: [group.id],
      );
      savedId = group.id!;
    } else {
      savedId = await db.insert('transaction_groups', map);
    }

    if (group.autoAttach) {
      await autoAttachGroupTransactions(savedId);
    }
    return savedId;
  }

  Future<int> autoAttachGroupTransactions(int groupId) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(
      'transaction_groups',
      where: 'id = ?',
      whereArgs: [groupId],
      limit: 1,
    );
    if (rows.isEmpty) return 0;
    final g = TransactionGroup.fromMap(rows.first);
    final start = DateTime(
      g.startDate.year,
      g.startDate.month,
      g.startDate.day,
    ).toIso8601String();
    final end = DateTime(
      g.endDate.year,
      g.endDate.month,
      g.endDate.day,
      23,
      59,
      59,
      999,
    ).toIso8601String();

    return await db.update(
      'transactions',
      {'group_id': groupId},
      where:
          'is_deleted = 0 AND COALESCE(excluded_from_analytics, 0) = 0 AND transfer_pair_id IS NULL AND group_id IS NULL AND date BETWEEN ? AND ? AND type IN (?, ?)',
      whereArgs: [
        start,
        end,
        TransactionType.expense.name,
        TransactionType.credit.name,
      ],
    );
  }

  Future<void> setTransactionGroup(int txnId, int? groupId) async {
    final db = await DatabaseHelper.instance.database;
    await db.update(
      'transactions',
      {'group_id': groupId},
      where: 'id = ?',
      whereArgs: [txnId],
    );
  }

  Future<void> deleteTransactionGroup(int groupId) async {
    final db = await DatabaseHelper.instance.database;
    await db.transaction((txn) async {
      await txn.update(
        'transactions',
        {'group_id': null},
        where: 'group_id = ?',
        whereArgs: [groupId],
      );
      await txn.delete(
        'transaction_groups',
        where: 'id = ?',
        whereArgs: [groupId],
      );
    });
  }

  Future<Map<String, double>> getGroupCategoryTotals(int groupId) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(
      'transactions',
      where: 'group_id = ? AND is_deleted = 0 AND excluded_from_analytics = 0',
      whereArgs: [groupId],
    );
    final totals = <String, double>{};
    for (final r in rows) {
      final t = Transaction.fromMap(r);
      if (!countsInAnalytics(t) ||
          (t.type != TransactionType.expense &&
              t.type != TransactionType.credit)) {
        continue;
      }
      final cat = Categories.normalize(t.category);
      totals[cat] = (totals[cat] ?? 0.0) + t.amount;
    }
    return totals;
  }
}
