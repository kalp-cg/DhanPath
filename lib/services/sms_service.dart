import 'package:telephony/telephony.dart';
import 'package:sqflite/sqflite.dart' hide Transaction;
import 'sms_parser.dart';
import 'database_helper.dart';
import 'ipo_mandate_parser.dart';
import 'emi_parser.dart';
import 'split_bill_parser.dart';
import 'bill_reminder_parser.dart';
import 'smart_notification_engine.dart';

// Top-level function for background handling (must be outside any class)
@pragma('vm:entry-point')
void backgroundMessageHandler(SmsMessage message) async {
  String? sender = message.address;
  String? body = message.body;
  int? date = message.date;

  if (sender != null && body != null && date != null) {
    final receivedDate = DateTime.fromMillisecondsSinceEpoch(date);

    // First check if it's an IPO mandate SMS
    final ipoMandate = IpoMandateParser.parseIpoMandate(
      body,
      receivedDate,
      sender,
    );

    if (ipoMandate != null) {
      // Handle IPO mandate
      final now = DateTime.now().toIso8601String();
      final mandateMap = ipoMandate.toMap();
      mandateMap['created_at'] = now;
      mandateMap['updated_at'] = now;

      // Check if this is a revocation of an existing mandate
      if (ipoMandate.status == 'REVOKED') {
        final existing = await DatabaseHelper.instance.findActiveMandate(
          ipoMandate.companyName,
          ipoMandate.amount,
        );

        if (existing != null) {
          // Update existing mandate to REVOKED
          await DatabaseHelper.instance.updateMandateStatus(
            existing['id'] as int,
            'REVOKED',
            ipoMandate.revokedDate?.toIso8601String(),
          );
          return;
        }
      }

      // Insert new mandate
      await DatabaseHelper.instance.insertIpoMandate(mandateMap);
      return;
    }

    // Not an IPO mandate, process as regular transaction
    final parser = SmsParser();
    final result = parser.parse(sender, body, date);

    if (result.transaction != null) {
      // Save transaction and capture the auto-generated ID
      final transactionId = await DatabaseHelper.instance.create(result.transaction!);

      // ==================== AUTO-DETECT & UPDATE FEATURES ====================

      final db = await DatabaseHelper.instance.database;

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
            print('⚠️ EMI already completed: ${matchingEmi['lender_name']}');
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
            print(
              isCompleted
                  ? '🎉 EMI COMPLETED: ${matchingEmi['lender_name']} - All ${tenureMonths} months paid!'
                  : '✅ EMI updated: ${matchingEmi['lender_name']} - Month ${newPaidMonths}/${tenureMonths}',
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

        print(
          '✅ Split Bill created: ${splitBill.billName} with ${splitBill.personName}',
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

      final tagName = categoryTags[result.transaction!.category] ?? 'Personal';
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
        print('✅ Transaction auto-tagged: $tagName');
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

        print('✅ Bill Reminder auto-created: ${billDetected.billName}');
      }

      // 5. Update Net Worth if it's a major transaction (asset/liability change)
      if (result.transaction!.amount > 10000 &&
          (result.transaction!.category.contains('Investment') ||
              result.transaction!.category.contains('Loan') ||
              result.transaction!.category.contains('Deposit'))) {
        // Calculate actual totals from assets and liabilities tables
        final assetResult = await db.rawQuery(
          'SELECT COALESCE(SUM(current_value), 0) as total FROM assets',
        );
        final liabilityResult = await db.rawQuery(
          'SELECT COALESCE(SUM(current_balance), 0) as total FROM liabilities',
        );
        final totalAssets = (assetResult.first['total'] as num?)?.toDouble() ?? 0.0;
        final totalLiabilities = (liabilityResult.first['total'] as num?)?.toDouble() ?? 0.0;

        await db.insert('net_worth_snapshots', {
          'snapshot_date': DateTime.now().toIso8601String().split('T')[0],
          'total_assets': totalAssets,
          'total_liabilities': totalLiabilities,
          'net_worth': totalAssets - totalLiabilities,
          'created_at': DateTime.now().toIso8601String(),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        print('✅ Net Worth snapshot created');
      }

      print(
        '🎯 Auto-detection complete for transaction: ${result.transaction!.merchantName}',
      );

      // ── Fire smart notification for this new transaction ──
      try {
        await SmartNotificationEngine().onNewTransaction(
          amount: result.transaction!.amount,
          merchant: result.transaction!.merchantName,
          type: result.transaction!.type.name,
          category: result.transaction!.category,
          bankName: result.transaction!.bankName,
        );
      } catch (e) {
        print('⚠️ Notification error: $e');
      }
    } else if (!result.isIgnored) {
      // Save to Unrecognized SMS
      await DatabaseHelper.instance.insertUnrecognizedSms({
        'sender': sender,
        'body': body,
        'reason': result.failureReason ?? 'Unknown',
        'received_at': receivedDate.toIso8601String(),
      });
    }
  }
}

class SmsService {
  // ... existing code ...
  final Telephony telephony = Telephony.instance;

  void init() {
    telephony.listenIncomingSms(
      onNewMessage: (SmsMessage message) {
        backgroundMessageHandler(message);
      },
      onBackgroundMessage: backgroundMessageHandler,
    );
  }

  Future<bool> requestPermissions() async {
    bool? permissions = await telephony.requestPhoneAndSmsPermissions;
    return permissions ?? false;
  }

  Future<int> scanInbox() async {
    final messages = await telephony.getInboxSms();

    int count = 0;
    final parser = SmsParser();
    final db = await DatabaseHelper.instance.database;
    final batch = db.batch();

    for (var message in messages) {
      if (message.address != null &&
          message.body != null &&
          message.date != null) {
        final receivedDate = DateTime.fromMillisecondsSinceEpoch(message.date!);

        // First check if it's an IPO mandate SMS
        final ipoMandate = IpoMandateParser.parseIpoMandate(
          message.body!,
          receivedDate,
          message.address!,
        );

        if (ipoMandate != null) {
          // Handle IPO mandate
          final now = DateTime.now().toIso8601String();
          final mandateMap = ipoMandate.toMap();
          mandateMap['created_at'] = now;
          mandateMap['updated_at'] = now;

          // Check if this is a revocation of an existing mandate
          if (ipoMandate.status == 'REVOKED') {
            final existing = await DatabaseHelper.instance.findActiveMandate(
              ipoMandate.companyName,
              ipoMandate.amount,
            );

            if (existing != null) {
              // Update existing mandate to REVOKED (can't use batch for complex query)
              await DatabaseHelper.instance.updateMandateStatus(
                existing['id'] as int,
                'REVOKED',
                ipoMandate.revokedDate?.toIso8601String(),
              );
              count++;
              continue;
            }
          }

          // Insert new mandate
          batch.insert(
            'ipo_mandates',
            mandateMap,
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
          count++;
          continue;
        }

        // Not an IPO mandate, process as regular transaction
        final result = parser.parse(
          message.address!,
          message.body!,
          message.date!,
        );

        if (result.transaction != null) {
          batch.insert(
            'transactions',
            result.transaction!.toMap(),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
          count++;
        } else if (!result.isIgnored) {
          // Check if already exists to avoid dupes?
          // Unrecognized table doesn't have unique constraint on body usually, but should.
          // Let's assume we insert.
          batch.insert('unrecognized_sms', {
            'sender': message.address,
            'body': message.body,
            'reason': result.failureReason ?? 'Unknown',
            'received_at': DateTime.fromMillisecondsSinceEpoch(
              message.date!,
            ).toIso8601String(),
            'is_processed': 0,
            'created_at': DateTime.now().toIso8601String(),
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
      }
    }

    await batch.commit(noResult: true);
    return count;
  }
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
