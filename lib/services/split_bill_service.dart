import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import '../models/transaction_model.dart';
import 'database_helper.dart';

class SplitParticipantInput {
  final String name;
  final double shareAmount;

  const SplitParticipantInput({
    required this.name,
    required this.shareAmount,
  });
}

class SplitPersonRecord {
  final int id;
  final int splitBillId;
  final String personName;
  final double shareAmount;
  final bool isPaid;
  final DateTime? paidDate;
  final String? paymentMethod;

  const SplitPersonRecord({
    required this.id,
    required this.splitBillId,
    required this.personName,
    required this.shareAmount,
    required this.isPaid,
    this.paidDate,
    this.paymentMethod,
  });

  factory SplitPersonRecord.fromMap(Map<String, dynamic> map) {
    return SplitPersonRecord(
      id: (map['id'] as num).toInt(),
      splitBillId: (map['split_bill_id'] as num).toInt(),
      personName: (map['person_name'] as String? ?? '').trim(),
      shareAmount: (map['share_amount'] as num).toDouble(),
      isPaid: (map['is_paid'] as num? ?? 0) == 1,
      paidDate: map['paid_date'] != null
          ? DateTime.tryParse(map['paid_date'].toString())
          : null,
      paymentMethod: map['payment_method'] as String?,
    );
  }
}

class SplitBillRecord {
  final int id;
  final String billName;
  final double totalAmount;
  final int? transactionId;
  final DateTime billDate;
  final String? notes;
  final bool isPaidByMe;
  final String status;
  final List<SplitPersonRecord> participants;

  const SplitBillRecord({
    required this.id,
    required this.billName,
    required this.totalAmount,
    required this.transactionId,
    required this.billDate,
    this.notes,
    required this.isPaidByMe,
    required this.status,
    required this.participants,
  });

  double get participantsTotal =>
      participants.fold(0.0, (sum, p) => sum + p.shareAmount);

  double get unpaidTotal => participants
      .where((p) => !p.isPaid)
      .fold(0.0, (sum, p) => sum + p.shareAmount);

  /// Amount actually borne by the user for this bill.
  double get myShare {
    if (isPaidByMe) {
      return (totalAmount - participantsTotal).clamp(0.0, totalAmount);
    }
    if (participants.isNotEmpty) {
      return participantsTotal;
    }
    return totalAmount;
  }

  bool get isSettled => status == 'settled';
}

class PersonUdhaarBalance {
  final String personName;
  final double owedToMe;
  final double iOwe;
  final int unsettledBillCount;
  final List<String> billNames;

  const PersonUdhaarBalance({
    required this.personName,
    required this.owedToMe,
    required this.iOwe,
    required this.unsettledBillCount,
    required this.billNames,
  });

  double get net => owedToMe - iOwe;
}

/// Manages expense splits and peer-to-peer udhaar balances locally in SQLite.
class SplitBillService {
  /// Broadcasts split mutations so visible summaries (e.g. Home) refresh immediately.
  static final ValueNotifier<int> changes = ValueNotifier<int>(0);

  static void notifyChanged() {
    changes.value++;
  }

  final DatabaseHelper _dbHelper;

  SplitBillService({DatabaseHelper? dbHelper})
    : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  /// Splits [totalAmount] evenly across [totalPeople] in integer paise so the
  /// returned shares plus `myShare` add up to [totalAmount] without rounding drift.
  static ({List<double> othersShares, double myShare}) calculateEqualShares({
    required double totalAmount,
    required int totalPeople,
    bool includeMe = true,
  }) {
    if (totalAmount <= 0 || totalPeople <= 0) {
      return (othersShares: const [], myShare: 0.0);
    }
    final otherCount = includeMe ? totalPeople - 1 : totalPeople;
    if (otherCount <= 0) {
      return (othersShares: const [], myShare: _round2(totalAmount));
    }

    final totalPaise = (totalAmount * 100).round();
    final basePaise = totalPaise ~/ totalPeople;
    var remainder = totalPaise % totalPeople;

    final shares = <double>[];
    for (var i = 0; i < otherCount; i++) {
      final extra = !includeMe && remainder > 0 ? 1 : 0;
      if (extra > 0) remainder--;
      shares.add((basePaise + extra) / 100.0);
    }

    final othersPaise = shares.fold<int>(
      0,
      (sum, share) => sum + (share * 100).round(),
    );
    final myShare = includeMe ? (totalPaise - othersPaise) / 100.0 : 0.0;
    return (othersShares: shares, myShare: _round2(myShare));
  }

  /// Aggregates unsettled bills into per-person net balances.
  static List<PersonUdhaarBalance> summarizeByPerson(
    List<SplitBillRecord> bills,
  ) {
    final buckets = <String, _PersonAccumulator>{};

    for (final bill in bills) {
      if (bill.isSettled) continue;
      final participants = bill.participants;
      if (participants.isEmpty && !bill.isPaidByMe) {
        final key = 'friend';
        final acc = buckets.putIfAbsent(key, () => _PersonAccumulator('Friend'));
        acc.iOwe += bill.totalAmount;
        acc.billIds.add(bill.id);
        acc.billNames.add(bill.billName);
        continue;
      }

      for (final p in participants) {
        if (p.isPaid || p.shareAmount <= 0) continue;
        final display = p.personName.isEmpty ? 'Friend' : p.personName;
        final key = display.toLowerCase();
        final acc = buckets.putIfAbsent(key, () => _PersonAccumulator(display));
        if (bill.isPaidByMe) {
          acc.owedToMe += p.shareAmount;
        } else {
          acc.iOwe += p.shareAmount;
        }
        acc.billIds.add(bill.id);
        acc.billNames.add(bill.billName);
      }
    }

    final result = buckets.values
        .map(
          (a) => PersonUdhaarBalance(
            personName: a.displayName,
            owedToMe: _round2(a.owedToMe),
            iOwe: _round2(a.iOwe),
            unsettledBillCount: a.billIds.length,
            billNames: a.billNames.toList(),
          ),
        )
        .toList();

    result.sort((a, b) => b.net.abs().compareTo(a.net.abs()));
    return result;
  }

  /// Formats a polite reminder message for WhatsApp / Android share sheet.
  static String buildReminderMessage({
    required String personName,
    required double amount,
    List<String> billNames = const [],
  }) {
    final formatted = amount == amount.truncateToDouble()
        ? amount.toInt().toString()
        : NumberFormat('#,##0.00', 'en_IN').format(amount);
    final names = billNames
        .map((b) => b.trim())
        .where((b) => b.isNotEmpty)
        .take(3)
        .join(', ');
    final contextPart = names.isEmpty ? '' : ' for $names';
    return 'Hi $personName, quick reminder about ₹$formatted$contextPart. '
        'You can send it via UPI whenever convenient. Thanks!';
  }

  Future<int> createSplitForTransaction({
    required Transaction transaction,
    required List<SplitParticipantInput> participants,
    String? notes,
  }) async {
    final valid = _normalizeParticipants(participants);
    if (valid.isEmpty) {
      throw ArgumentError('Add at least one person with a positive share.');
    }
    final othersSum = valid.fold<double>(0.0, (s, p) => s + p.shareAmount);
    if (othersSum > transaction.amount + 0.01) {
      throw ArgumentError(
        'Participants\' shares cannot exceed the bill amount.',
      );
    }

    final title = transaction.merchantName.trim().isNotEmpty
        ? transaction.merchantName.trim()
        : transaction.category;
    return _insertSplit(
      billName: title,
      totalAmount: transaction.amount,
      transactionId: transaction.id,
      billDate: transaction.date,
      isPaidByMe: true,
      participants: valid,
      notes: notes,
    );
  }

  Future<int> createStandaloneUdhaar({
    required String billName,
    required double totalAmount,
    required bool isPaidByMe,
    required List<SplitParticipantInput> participants,
    DateTime? date,
    String? notes,
  }) async {
    if (billName.trim().isEmpty) {
      throw ArgumentError('Enter a title or description.');
    }
    if (totalAmount <= 0) {
      throw ArgumentError('Enter an amount greater than zero.');
    }
    final valid = _normalizeParticipants(participants);
    if (valid.isEmpty) {
      throw ArgumentError('Add at least one person with a positive share.');
    }
    final sharesSum = valid.fold<double>(0.0, (s, p) => s + p.shareAmount);
    if (sharesSum > totalAmount + 0.01) {
      throw ArgumentError('Share total cannot exceed the bill amount.');
    }

    return _insertSplit(
      billName: billName.trim(),
      totalAmount: totalAmount,
      transactionId: null,
      billDate: date ?? DateTime.now(),
      isPaidByMe: isPaidByMe,
      participants: valid,
      notes: notes,
    );
  }

  Future<int> _insertSplit({
    required String billName,
    required double totalAmount,
    required int? transactionId,
    required DateTime billDate,
    required bool isPaidByMe,
    required List<SplitParticipantInput> participants,
    String? notes,
  }) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();
    final id = await db.transaction((txn) async {
      // Replace any previous split linked to the same transaction while
      // preserving paid status for unchanged (person, share) entries.
      final preservedPaid = <Map<String, dynamic>>[];
      if (transactionId != null) {
        final existing = await txn.query(
          'split_bills',
          columns: ['id'],
          where: 'transaction_id = ?',
          whereArgs: [transactionId],
        );
        for (final row in existing) {
          final oldId = (row['id'] as num).toInt();
          final prevPersons = await txn.query(
            'split_persons',
            where: 'split_bill_id = ?',
            whereArgs: [oldId],
          );
          for (final p in prevPersons) {
            if ((p['is_paid'] as num? ?? 0) == 1) {
              preservedPaid.add(Map<String, dynamic>.from(p));
            }
          }
          await txn.delete(
            'split_persons',
            where: 'split_bill_id = ?',
            whereArgs: [oldId],
          );
          await txn.delete('split_bills', where: 'id = ?', whereArgs: [oldId]);
        }
      }

      final splitBillId = await txn.insert('split_bills', {
        'bill_name': billName,
        'total_amount': _round2(totalAmount),
        'transaction_id': transactionId,
        'bill_date': billDate.toIso8601String(),
        'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
        'is_paid_by_me': isPaidByMe ? 1 : 0,
        'status': 'pending',
        'created_at': now,
        'updated_at': now,
      });

      for (final p in participants) {
        final roundedShare = _round2(p.shareAmount);
        final matchIdx = preservedPaid.indexWhere((old) {
          final oldName = (old['person_name'] as String? ?? '')
              .trim()
              .toLowerCase();
          final oldShare = (old['share_amount'] as num).toDouble();
          return oldName == p.name.trim().toLowerCase() &&
              (oldShare - roundedShare).abs() < 0.01;
        });
        final matched = matchIdx >= 0 ? preservedPaid.removeAt(matchIdx) : null;

        await txn.insert('split_persons', {
          'split_bill_id': splitBillId,
          'person_name': p.name,
          'share_amount': roundedShare,
          'is_paid': matched != null ? 1 : 0,
          'paid_date': matched?['paid_date'],
          'payment_method': matched?['payment_method'],
          'created_at': now,
        });
      }
      await _refreshBillStatus(txn, splitBillId, now);
      return splitBillId;
    });
    notifyChanged();
    return id;
  }

  Future<List<SplitBillRecord>> getAllSplits() async {
    final billRows = await _dbHelper.getAllSplitBills();
    if (billRows.isEmpty) return const [];

    final db = await _dbHelper.database;
    final personRows = await db.query('split_persons', orderBy: 'id ASC');
    final byBill = <int, List<SplitPersonRecord>>{};
    for (final row in personRows) {
      final person = SplitPersonRecord.fromMap(row);
      byBill.putIfAbsent(person.splitBillId, () => []).add(person);
    }

    return billRows.map((row) {
      final id = (row['id'] as num).toInt();
      return SplitBillRecord(
        id: id,
        billName: row['bill_name'] as String? ?? 'Shared Expense',
        totalAmount: (row['total_amount'] as num).toDouble(),
        transactionId: (row['transaction_id'] as num?)?.toInt(),
        billDate:
            DateTime.tryParse(row['bill_date']?.toString() ?? '') ??
            DateTime.now(),
        notes: row['notes'] as String?,
        isPaidByMe: (row['is_paid_by_me'] as num? ?? 1) == 1,
        status: row['status'] as String? ?? 'pending',
        participants: byBill[id] ?? const [],
      );
    }).toList();
  }

  Future<SplitBillRecord?> getSplitForTransaction(int transactionId) async {
    final row = await _dbHelper.getSplitBillByTransactionId(transactionId);
    if (row == null) return null;
    final id = (row['id'] as num).toInt();
    final personRows = await _dbHelper.getSplitPersons(id);
    return SplitBillRecord(
      id: id,
      billName: row['bill_name'] as String? ?? 'Shared Expense',
      totalAmount: (row['total_amount'] as num).toDouble(),
      transactionId: (row['transaction_id'] as num?)?.toInt(),
      billDate:
          DateTime.tryParse(row['bill_date']?.toString() ?? '') ??
          DateTime.now(),
      notes: row['notes'] as String?,
      isPaidByMe: (row['is_paid_by_me'] as num? ?? 1) == 1,
      status: row['status'] as String? ?? 'pending',
      participants: personRows.map(SplitPersonRecord.fromMap).toList(),
    );
  }

  Future<({double owedToMe, double iOwe})> getTotals() async {
    final owedToMe = await _dbHelper.getTotalOwedToMe();
    final iOwe = await _dbHelper.getTotalIOweToOthers();
    return (owedToMe: _round2(owedToMe), iOwe: _round2(iOwe));
  }

  Future<void> markParticipantPaid({
    required int splitBillId,
    required int participantId,
    bool paid = true,
    String paymentMethod = 'UPI',
  }) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      await txn.update(
        'split_persons',
        {
          'is_paid': paid ? 1 : 0,
          'paid_date': paid ? now : null,
          'payment_method': paid ? paymentMethod : null,
        },
        where: 'id = ? AND split_bill_id = ?',
        whereArgs: [participantId, splitBillId],
      );
      await _refreshBillStatus(txn, splitBillId, now);
    });
    notifyChanged();
  }

  Future<int> settleAllForPerson(
    String personName, {
    String paymentMethod = 'UPI',
  }) async {
    final key = personName.trim().toLowerCase();
    if (key.isEmpty) return 0;

    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();
    final count = await db.transaction((txn) async {
      final rows = await txn.query(
        'split_persons',
        where: 'is_paid = 0',
      );
      final affectedBills = <int>{};
      var settledCount = 0;

      for (final row in rows) {
        final name = (row['person_name'] as String? ?? '').trim().toLowerCase();
        if (name != key) continue;
        final pid = (row['id'] as num).toInt();
        final billId = (row['split_bill_id'] as num).toInt();
        await txn.update(
          'split_persons',
          {
            'is_paid': 1,
            'paid_date': now,
            'payment_method': paymentMethod,
          },
          where: 'id = ?',
          whereArgs: [pid],
        );
        affectedBills.add(billId);
        settledCount++;
      }

      for (final billId in affectedBills) {
        await _refreshBillStatus(txn, billId, now);
      }
      return settledCount;
    });
    if (count > 0) notifyChanged();
    return count;
  }

  Future<void> deleteSplit(int splitBillId) async {
    await _dbHelper.deleteSplitBill(splitBillId);
    notifyChanged();
  }

  Future<void> _refreshBillStatus(
    dynamic executor,
    int splitBillId,
    String now,
  ) async {
    final people = await executor.query(
      'split_persons',
      columns: ['is_paid'],
      where: 'split_bill_id = ?',
      whereArgs: [splitBillId],
    );
    String nextStatus;
    if (people.isEmpty) {
      nextStatus = 'settled';
    } else {
      final paidCount = people
          .where((r) => (r['is_paid'] as num? ?? 0) == 1)
          .length;
      if (paidCount == 0) {
        nextStatus = 'pending';
      } else if (paidCount == people.length) {
        nextStatus = 'settled';
      } else {
        nextStatus = 'partial';
      }
    }
    await executor.update(
      'split_bills',
      {'status': nextStatus, 'updated_at': now},
      where: 'id = ?',
      whereArgs: [splitBillId],
    );
  }

  List<SplitParticipantInput> _normalizeParticipants(
    List<SplitParticipantInput> raw,
  ) {
    return raw
        .map(
          (p) => SplitParticipantInput(
            name: p.name.trim(),
            shareAmount: _round2(p.shareAmount),
          ),
        )
        .where((p) => p.name.isNotEmpty && p.shareAmount > 0)
        .toList();
  }

  static double _round2(double value) =>
      (value * 100).roundToDouble() / 100.0;
}

class _PersonAccumulator {
  final String displayName;
  double owedToMe = 0.0;
  double iOwe = 0.0;
  final Set<int> billIds = {};
  final Set<String> billNames = {};

  _PersonAccumulator(this.displayName);
}
