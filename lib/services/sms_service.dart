import 'dart:async';
import 'dart:ui';
import 'package:flutter/widgets.dart';
import '../core/utils/release_logging.dart';
import 'package:telephony/telephony.dart';
import 'package:sqflite/sqflite.dart' hide Transaction;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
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
import 'notification_service.dart';

// Top-level function for background handling (must be outside any class)
@pragma('vm:entry-point')
void backgroundMessageHandler(SmsMessage message) async {
  // MUST initialize when running in a background isolate!
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  silenceLogsInRelease();

  try {
    tz.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
  } catch (_) {}

  // MUST initialize notifications for background isolates!
  await NotificationService().initialize();

  String? sender = message.address;
  String? body = message.body;
  int? date = message.date;

  if (sender != null && body != null && date != null) {
    final receivedDate = DateTime.fromMillisecondsSinceEpoch(date);

    // Process as regular transaction (built-in parsers, then user-taught templates)
    final parsedTxn =
        BankParserFactory.parseTransaction(body, sender, date) ??
        await TaughtSmsService().tryParseWithActiveTemplates(
          body,
          sender,
          date,
        );

    if (parsedTxn != null) {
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
        return;
      }

      // Apply user automation rules (including blocking rules)
      final eval = await RuleService().evaluateTransaction(
        transaction,
        allowBlock: true,
        resolveCategory: true,
      );
      if (eval.isBlocked) {
        debugPrint(
          '🚫 Blocked SMS transaction by rule "${eval.blockedByRule?.name}": '
          '${transaction.merchantName} Rs.${transaction.amount}',
        );
        return;
      }
      final processed = eval.transaction;

      // Save transaction and capture the auto-generated ID
      final transactionId = await DatabaseHelper.instance.create(processed);
      await RuleService().persistPostSaveEffects(transactionId, eval);

      // ==================== AUTO-DETECT & UPDATE FEATURES ====================

      // db already obtained above for dedup check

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
        final totalAssets =
            (assetResult.first['total'] as num?)?.toDouble() ?? 0.0;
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

      debugPrint(
        'Auto-detection complete for transaction: ${processed.merchantName}',
      );

      // ── Fire smart notification for this new transaction ──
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

      // Notify UI if we are in main isolate
      try {
        SmsService.notifyTransactionUpdated();
      } catch (e) {
        // Ignore
      }
    } else {
      // Save to Unrecognized SMS if BankParserFactory didn't recognize it
      await DatabaseHelper.instance.insertUnrecognizedSms({
        'sender': sender,
        'body': body,
        'reason': 'Unrecognized by BankParserFactory',
        'received_at': receivedDate.toIso8601String(),
      });
    }
  }
}

class SmsService {
  static bool _isListenerAttached = false;

  static final StreamController<void> _transactionUpdateController =
      StreamController<void>.broadcast();
  static Stream<void> get onTransactionUpdated =>
      _transactionUpdateController.stream;

  static void notifyTransactionUpdated() {
    if (!_transactionUpdateController.isClosed) {
      _transactionUpdateController.add(null);
    }
  }

  // ... existing code ...
  final Telephony telephony = Telephony.instance;

  Future<void> init() async {
    // Avoid plugin-internal permission request path (which can crash on old telephony).
    final smsStatus = await Permission.sms.status;
    if (!smsStatus.isGranted) {
      debugPrint('SMS listener init skipped: SMS permission not granted yet.');
      return;
    }

    // `listenIncomingSms` should only be registered once per process.
    if (_isListenerAttached) {
      return;
    }

    telephony.listenIncomingSms(
      onNewMessage: (SmsMessage message) {
        backgroundMessageHandler(message);
      },
      onBackgroundMessage: backgroundMessageHandler,
    );

    _isListenerAttached = true;
  }

  Future<bool> requestPermissions() async {
    // Request SMS permission
    final smsStatus = await Permission.sms.status;
    if (!smsStatus.isGranted) {
    final result = await Permission.sms.request();
      if (!result.isGranted) return false;
    }

    // Request notification permission (Android 13+)
    final notifStatus = await Permission.notification.status;
    if (!notifStatus.isGranted) {
      await Permission.notification.request();
    }

    return true;
  }

  /// Scan the SMS inbox for new transactions.
  /// Pass [resetScan] = true to ignore the last-scan timestamp and process
  /// all SMS from the beginning (used by Full Resync).
  Future<ScanResult> scanInbox({bool resetScan = false}) async {
    // Guard to ensure telephony plugin does not attempt its own permission reply path.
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
    var lastScanMs = effectiveScanWatermark(
      stored: prefs.getInt('last_sms_scan_timestamp') ?? 0,
      nowMs: DateTime.now().millisecondsSinceEpoch,
      hasTransactions: txnCount > 0,
    );

    // Incremental: only messages newer than the last scan. No new messages
    // means nothing to do (a full re-scan here used to re-parse the whole
    // inbox on every sync and re-store every unrecognised SMS).
    final List<SmsMessage> messages = await telephony.getInboxSms(
      filter: lastScanMs > 0
          ? SmsFilter.where(SmsColumn.DATE).greaterThan(lastScanMs.toString())
          : null,
    );

    int count = 0;
    int newestTimestamp = lastScanMs;

    // In-memory dedup: stores (amount, typeName, tsMs) of transactions
    // already committed this scan. Avoids BGGB-style dual-SMS duplicates
    // regardless of bucket boundaries or batch-commit timing.
    final List<({double amount, String type, int tsMs, String? ref})>
    committedThisScan = [];
    const dedupWindowMs = 2 * 60 * 1000; // 2-minute window

    for (var message in messages) {
      if (message.address != null &&
          message.body != null &&
          message.date != null) {
        // Track newest SMS for next incremental scan
        if (message.date! > newestTimestamp) {
          newestTimestamp = message.date!;
        }

        // Process as regular transaction (built-in parsers, then user-taught templates)
        final parsedTxn =
            BankParserFactory.parseTransaction(
              message.body!,
              message.address!,
              message.date!,
            ) ??
            await TaughtSmsService().tryParseWithActiveTemplates(
              message.body!,
              message.address!,
              message.date!,
              db: db,
            );

        if (parsedTxn != null) {
          final tsMs = message.date!;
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
            committedThisScan.add(
              (amount: amt, type: typ, tsMs: tsMs, ref: ref),
            );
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
          }
          committedThisScan.add(
            (amount: amt, type: typ, tsMs: tsMs, ref: ref),
          );
          count++;
        } else if (UnrecognizedSmsPolicy.shouldKeep(
          sender: message.address,
          body: message.body,
        )) {
          // Unrecognised but mentions an amount: keep for review. OTPs and
          // personal messages are never stored.
          await db.insert('unrecognized_sms', {
            'sender': message.address,
            'body': message.body,
            'reason': 'Parser could not identify transaction',
            'received_at': DateTime.fromMillisecondsSinceEpoch(
              message.date!,
            ).toIso8601String(),
            'is_processed': 0,
            'created_at': DateTime.now().toIso8601String(),
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
      }
    }

    await DatabaseHelper.pruneUnrecognizedSms(db);

    // Save scan timestamp for incremental scanning next time
    if (newestTimestamp > lastScanMs) {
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
