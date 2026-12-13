import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart' hide Transaction;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:permission_handler/permission_handler.dart';
import '../models/transaction_model.dart';
import 'database_helper.dart';
import 'emi_parser.dart';
import 'split_bill_parser.dart';
import 'bill_reminder_parser.dart';
import 'smart_notification_engine.dart';
import 'rule_service.dart';
import 'taught_sms_service.dart';
import 'duplicate_detector.dart';
import 'unrecognized_sms_policy.dart';
import '../core/parsers/bank_parser_factory.dart';

/// Saves one live bank SMS and posts its alert. Runs in the open app or in the
/// headless engine (see BackgroundIngest.kt). True if a transaction was added.
Future<bool> processIncomingSms({
  required String sender,
  required String body,
  required int receivedAtMs,
}) async {
  final date = receivedAtMs;
  final receivedDate = DateTime.fromMillisecondsSinceEpoch(date);

  // Process as regular transaction (built-in parsers, then user-taught templates)
  final parsedTxn =
      BankParserFactory.parseTransaction(body, sender, date) ??
      await TaughtSmsService().tryParseWithActiveTemplates(body, sender, date);

  if (parsedTxn == null) {
    // OTPs and personal messages are never stored.
    if (UnrecognizedSmsPolicy.shouldKeep(sender: sender, body: body)) {
      await DatabaseHelper.instance.insertUnrecognizedSms({
        'sender': sender,
        'body': body,
        'reason': 'Unrecognized by BankParserFactory',
        'received_at': receivedDate.toIso8601String(),
        'is_processed': 0,
        'created_at': DateTime.now().toIso8601String(),
      });
    }
    return false;
  }

  final transaction = parsedTxn.toTransaction();

  // Time-based dedup: check for an existing transaction with same
  // amount + type within ±2 minutes (catches BGGB-style dual SMS)
  final db = await DatabaseHelper.instance.database;
  final from = receivedDate
      .subtract(const Duration(minutes: 2))
      .toIso8601String();
  final to = receivedDate.add(const Duration(minutes: 2)).toIso8601String();
  final typeStr = transaction.type.name;
  final existing = await db.query(
    'transactions',
    where:
        'amount = ? AND type = ? AND date BETWEEN ? AND ? AND is_deleted = 0',
    columns: ['date', 'reference'],
    whereArgs: [transaction.amount, typeStr, from, to],
  );
  if (DuplicateDetector.matchesAny(
    reference: transaction.reference,
    date: transaction.date,
    candidates: existing,
  )) {
    debugPrint(
      '⏭️ Skipped duplicate transaction: ${transaction.merchantName} Rs.${transaction.amount}',
    );
    return false;
  }

  final storedBody = await DuplicateDetector.storableBody(
    db,
    body: transaction.smsBody ?? body,
    date: transaction.date,
  );
  if (storedBody == null) return false;

  // Apply user automation rules (including blocking rules)
  final eval = await RuleService().evaluateTransaction(
    transaction.copyWith(smsBody: storedBody),
    allowBlock: true,
    resolveCategory: true,
  );
  if (eval.isBlocked) {
    debugPrint(
      '🚫 Blocked SMS transaction by rule "${eval.blockedByRule?.name}": '
      '${transaction.merchantName} Rs.${transaction.amount}',
    );
    return false;
  }
  final processed = eval.transaction;

  // Save transaction and capture the auto-generated ID
  final transactionId = await DatabaseHelper.instance.create(processed);
  await RuleService().persistPostSaveEffects(transactionId, eval);

  // The alert comes first: nothing below may delay or lose it.
  try {
    await SmartNotificationEngine().onNewTransaction(
      amount: processed.amount,
      merchant: processed.merchantName,
      type: processed.type.name,
      category: processed.category,
      bankName: processed.bankName,
      transactionId: transactionId,
    );
  } catch (e) {
    debugPrint('Notification error: $e');
  }

  try {
    await _autoDetect(db, processed, eval, transactionId, body, sender);
  } catch (e) {
    debugPrint('Auto-detection error: $e');
  }

  // Notify UI if we are in main isolate
  SmsService.notifyTransactionUpdated();
  return true;
}

/// Updates EMIs, splits, tags and bills from a saved bank SMS.
Future<void> _autoDetect(
  Database db,
  Transaction processed,
  RuleEvaluationResult eval,
  int transactionId,
  String body,
  String sender,
) async {
  // 1. Check if it's an EMI payment SMS - auto-update EMI
  final emiPayment = EmiParser.detectEmiPayment(body, sender);
  if (emiPayment != null) {
    final matchingEmi = await EmiParser.findMatchingEmi(
      emiPayment.amount,
      emiPayment.lenderName,
      emiPayment.type,
      db,
    );

    if (matchingEmi != null) {
      final currentPaidMonths = matchingEmi['paid_months'] as int? ?? 0;
      final tenureMonths = matchingEmi['tenure_months'] as int;

      // Check if already completed
      if (currentPaidMonths >= tenureMonths) {
        debugPrint('EMI already completed: ${matchingEmi['lender_name']}');
      } else {
        final newPaidMonths = currentPaidMonths + 1;
        final isCompleted = newPaidMonths >= tenureMonths;

        // Calculate new outstanding - ensure it doesn't go negative
        final principalAmount = matchingEmi['principal_amount'] as double;
        final newOutstanding = isCompleted
            ? 0.0
            : principalAmount -
                  (principalAmount / tenureMonths) * newPaidMonths;

        await db.update(
          'emis',
          {
            'paid_months': newPaidMonths,
            'current_outstanding': newOutstanding,
            'is_active': isCompleted ? 0 : 1,
            'updated_at': DateTime.now().toIso8601String(),
          },
          where: 'id = ?',
          whereArgs: [matchingEmi['id']],
        );
        debugPrint(
          isCompleted
              ? 'EMI COMPLETED: ${matchingEmi['lender_name']} - All $tenureMonths months paid!'
              : 'EMI updated: ${matchingEmi['lender_name']} - Month $newPaidMonths/$tenureMonths',
        );
      }
    }
  }

  // 2. Check if it's a Split Bill SMS - auto-create split bill entry
  final splitBill = SplitBillParser.detectSplitBill(body, sender);
  if (splitBill != null) {
    final now = DateTime.now().toIso8601String();

    // Create split bill
    final splitBillId = await db.insert('split_bills', {
      'bill_name': splitBill.billName,
      'total_amount': splitBill.amount,
      'transaction_id': transactionId,
      'bill_date': now,
      'is_paid_by_me': splitBill.isPaidByMe ? 1 : 0,
      'status': 'pending',
      'created_at': now,
      'updated_at': now,
    });

    // Add person to split
    await db.insert('split_persons', {
      'split_bill_id': splitBillId,
      'person_name': splitBill.personName,
      'share_amount': splitBill.amount,
      'is_paid': 0,
      'created_at': now,
    });

    debugPrint(
      'Split Bill created: ${splitBill.billName} with ${splitBill.personName}',
    );
  }

  // 3. Auto-tag transaction based on category
  final categoryTags = {
    'Food & Dining': 'Personal',
    'Entertainment': 'Personal',
    'Shopping': 'Personal',
    'Utilities': 'Personal',
    'Education': 'Tax Deductible',
    'Healthcare': 'Tax Deductible',
    'Fitness': 'Personal',
    'Business': 'Business',
  };

  final tagName = categoryTags[processed.category] ?? 'Personal';
  final tags = await db.query(
    'expense_tags',
    where: 'name = ?',
    whereArgs: [tagName],
  );
  if (tags.isNotEmpty) {
    await db.insert('transaction_tags', {
      'transaction_id': transactionId,
      'tag_id': tags.first['id'],
      'created_at': DateTime.now().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    debugPrint('Transaction auto-tagged: $tagName');
  }
  // Re-apply explicit REMOVE_TAG rule overrides if the default tag conflicts
  if (eval.tagsToRemove.isNotEmpty) {
    await DatabaseHelper.instance.ensureAndApplyTagChanges(
      transactionId,
      remove: eval.tagsToRemove,
    );
  }

  // 4. Check if it's a Bill SMS - auto-create bill reminder
  final billDetected = BillReminderParser.detectBill(body, sender);
  if (billDetected != null) {
    final now = DateTime.now();
    final nextDueDate = _calculateNextBillDue(now, billDetected.frequency);

    await db.insert('bill_reminders', {
      'bill_name': billDetected.billName,
      'category': billDetected.category,
      'amount': billDetected.amount,
      'frequency': billDetected.frequency.toString().split('.').last,
      'day_of_month': now.day,
      'next_due_date': nextDueDate.toIso8601String(),
      'status': 'paid',
      'is_active': 1,
      'auto_detected': 1,
      'created_at': now.toIso8601String(),
      'updated_at': now.toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);

    debugPrint('Bill Reminder auto-created: ${billDetected.billName}');
  }

  // 5. Update Net Worth if it's a major transaction (asset/liability change)
  if (processed.amount > 10000 &&
      (processed.category.contains('Investment') ||
          processed.category.contains('Loan') ||
          processed.category.contains('Deposit'))) {
    // Calculate actual totals from assets and liabilities tables
    final assetResult = await db.rawQuery(
      'SELECT COALESCE(SUM(current_value), 0) as total FROM assets',
    );
    final liabilityResult = await db.rawQuery(
      'SELECT COALESCE(SUM(current_balance), 0) as total FROM liabilities',
    );
    final totalAssets = (assetResult.first['total'] as num?)?.toDouble() ?? 0.0;
    final totalLiabilities =
        (liabilityResult.first['total'] as num?)?.toDouble() ?? 0.0;

    await db.insert('net_worth_snapshots', {
      'snapshot_date': DateTime.now().toIso8601String().split('T')[0],
      'total_assets': totalAssets,
      'total_liabilities': totalLiabilities,
      'net_worth': totalAssets - totalLiabilities,
      'created_at': DateTime.now().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    debugPrint('Net Worth snapshot created');
  }
}

class SmsService {
  static final StreamController<void> _transactionUpdateController =
      StreamController<void>.broadcast();
  static Stream<void> get onTransactionUpdated =>
      _transactionUpdateController.stream;

  static void notifyTransactionUpdated() {
    if (!_transactionUpdateController.isClosed) {
      _transactionUpdateController.add(null);
    }
  }

  static const _channel = MethodChannel(
    'com.dhanpath.tracker/push_notifications',
  );

  /// Asks for SMS and notification access together. Android rejects a second
  /// request while one is open, so asking separately lost one of the two, and
  /// someone who declined SMS was never asked about notifications.
  Future<bool> requestPermissions() async {
    final wanted = [
      if (!await Permission.sms.isGranted) Permission.sms,
      if (!await Permission.notification.isGranted) Permission.notification,
    ];
    if (wanted.isNotEmpty) {
      try {
        await wanted.request();
      } catch (e) {
        debugPrint('Permission request failed: $e');
      }
    }
    return Permission.sms.isGranted;
  }

  static const _catchUpKey = 'sms_catch_up_from';

  /// Picks up bank SMS that live capture missed (phone off, app force-stopped
  /// or restricted) since the last time the app was open. Reading older
  /// history stays behind the Sync button.
  Future<int> catchUpMissed() async {
    if (!await Permission.sms.isGranted) return 0;
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now().millisecondsSinceEpoch;
    final from = prefs.getInt(_catchUpKey);
    var found = 0;
    if (from != null && from < now) {
      found = (await scanInbox(sinceMs: from)).transactionsFound;
    }
    await prefs.setInt(_catchUpKey, now);
    return found;
  }

  /// Scan the SMS inbox for new transactions.
  /// Pass [resetScan] = true to ignore the last-scan timestamp and process
  /// all SMS from the beginning (used by Full Resync). [sinceMs] reads only
  /// newer messages and leaves the last-scan timestamp alone.
  Future<ScanResult> scanInbox({bool resetScan = false, int? sinceMs}) async {
    final smsStatus = await Permission.sms.status;
    if (!smsStatus.isGranted) {
      return ScanResult(totalSmsRead: 0, transactionsFound: 0);
    }

    final prefs = await SharedPreferences.getInstance();
    if (resetScan) {
      await prefs.remove('last_sms_scan_timestamp');
    }
    final db = await DatabaseHelper.instance.database;
    final txnCount =
        Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM transactions'),
        ) ??
        0;
    final lastScanMs =
        sinceMs ??
        effectiveScanWatermark(
          stored: prefs.getInt('last_sms_scan_timestamp') ?? 0,
          nowMs: DateTime.now().millisecondsSinceEpoch,
          hasTransactions: txnCount > 0,
        );

    // Incremental: only messages newer than the last scan. No new messages
    // means nothing to do (a full re-scan here used to re-parse the whole
    // inbox on every sync and re-store every unrecognised SMS).
    final messages =
        await _channel.invokeListMethod<Map<Object?, Object?>>('readSmsInbox', {
          'sinceMs': lastScanMs,
        }) ??
        const [];

    int count = 0;
    int newestTimestamp = lastScanMs;

    // In-memory dedup: stores (amount, typeName, tsMs) of transactions
    // already committed this scan. Avoids BGGB-style dual-SMS duplicates
    // regardless of bucket boundaries or batch-commit timing.
    final List<({double amount, String type, int tsMs, String? ref})>
    committedThisScan = [];
    const dedupWindowMs = 2 * 60 * 1000; // 2-minute window

    for (final message in messages) {
      final sender = message['sender'] as String;
      final body = message['body'] as String;
      final date = message['date'] as int;
      // Track newest SMS for next incremental scan
      if (date > newestTimestamp) {
        newestTimestamp = date;
      }

      // Process as regular transaction (built-in parsers, then user-taught templates)
      final parsedTxn =
          BankParserFactory.parseTransaction(body, sender, date) ??
          await TaughtSmsService().tryParseWithActiveTemplates(
            body,
            sender,
            date,
            db: db,
          );

      if (parsedTxn != null) {
        final tsMs = date;
        final amt = parsedTxn.amount;
        final typ = parsedTxn.type.name;

        // Step 1: In-memory check against already-committed SMS in this scan.
        // This catches same-batch duplicates even if timestamps straddle a
        // bucket boundary (unlike the old ~/ 120000 approach).
        final ref = parsedTxn.reference;
        final inMemoryDupe = committedThisScan.any(
          (s) =>
              s.amount == amt &&
              s.type == typ &&
              (tsMs - s.tsMs).abs() <= dedupWindowMs &&
              DuplicateDetector.isDuplicate(
                reference: ref,
                date: DateTime.fromMillisecondsSinceEpoch(tsMs),
                existingReference: s.ref,
                existingDate: DateTime.fromMillisecondsSinceEpoch(s.tsMs),
              ),
        );
        if (inMemoryDupe) continue;

        // Step 2: DB check for cross-batch / cross-scan duplicates.
        // This works because each insert is now committed immediately (no batch).
        final from = DateTime.fromMillisecondsSinceEpoch(
          tsMs,
        ).subtract(const Duration(minutes: 2)).toIso8601String();
        final to = DateTime.fromMillisecondsSinceEpoch(
          tsMs,
        ).add(const Duration(minutes: 2)).toIso8601String();
        final existing = await db.query(
          'transactions',
          where:
              'amount = ? AND type = ? AND date BETWEEN ? AND ? AND is_deleted = 0',
          columns: ['date', 'reference'],
          whereArgs: [amt, typ, from, to],
        );
        if (DuplicateDetector.matchesAny(
          reference: ref,
          date: DateTime.fromMillisecondsSinceEpoch(tsMs),
          candidates: existing,
        )) {
          committedThisScan.add((amount: amt, type: typ, tsMs: tsMs, ref: ref));
          continue;
        }

        // Step 3: Apply automation rules (and blocking rules) & commit immediately.
        final rawTxn = parsedTxn.toTransaction();
        final eval = await RuleService().evaluateTransaction(
          rawTxn,
          allowBlock: true,
          resolveCategory: true,
        );
        if (eval.isBlocked) {
          continue;
        }
        final processed = eval.transaction;
        final insertedId = await db.insert(
          'transactions',
          processed.toMap(),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
        if (insertedId > 0) {
          await RuleService().persistPostSaveEffects(
            insertedId,
            eval,
            executor: db,
          );
          count++;
        }
        committedThisScan.add((amount: amt, type: typ, tsMs: tsMs, ref: ref));
      } else if (UnrecognizedSmsPolicy.shouldKeep(sender: sender, body: body)) {
        // Unrecognised but mentions an amount: keep for review. OTPs and
        // personal messages are never stored.
        await db.insert('unrecognized_sms', {
          'sender': sender,
          'body': body,
          'reason': 'Parser could not identify transaction',
          'received_at': DateTime.fromMillisecondsSinceEpoch(
            date,
          ).toIso8601String(),
          'is_processed': 0,
          'created_at': DateTime.now().toIso8601String(),
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
    }

    await DatabaseHelper.pruneUnrecognizedSms(db);

    // Save scan timestamp for incremental scanning next time
    if (sinceMs == null && newestTimestamp > lastScanMs) {
      await prefs.setInt('last_sms_scan_timestamp', newestTimestamp);
    }

    return ScanResult(totalSmsRead: messages.length, transactionsFound: count);
  }
}

/// Where an incremental inbox scan starts. 0 means read the whole inbox.
///
/// A watermark in the future (clock changed) would hide every new SMS. An
/// empty ledger with a watermark means the records were cleared or lost
/// while the watermark survived; scanning only newer SMS would then never
/// bring the older ones back, so the whole inbox is read again. Duplicate
/// checks make a full read safe.
@visibleForTesting
int effectiveScanWatermark({
  required int stored,
  required int nowMs,
  required bool hasTransactions,
}) {
  if (stored > nowMs) return 0;
  if (!hasTransactions) return 0;
  return stored;
}

/// Result of an SMS inbox scan
class ScanResult {
  final int totalSmsRead;
  final int transactionsFound;

  ScanResult({required this.totalSmsRead, required this.transactionsFound});
}

/// Helper function to calculate next bill due date
DateTime _calculateNextBillDue(DateTime now, dynamic frequency) {
  // frequency is a BillFrequency enum from bill_reminder_parser
  final freqStr = frequency.toString();

  if (freqStr.contains('monthly')) {
    return DateTime(now.year, now.month + 1, now.day);
  } else if (freqStr.contains('quarterly')) {
    return DateTime(now.year, now.month + 3, now.day);
  } else if (freqStr.contains('yearly')) {
    return DateTime(now.year + 1, now.month, now.day);
  } else if (freqStr.contains('weekly')) {
    return now.add(const Duration(days: 7));
  } else if (freqStr.contains('daily')) {
    return now.add(const Duration(days: 1));
  }

  return DateTime(now.year, now.month + 1, now.day); // Default to monthly
}
