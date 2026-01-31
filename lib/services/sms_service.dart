import 'package:telephony/telephony.dart';
import 'package:sqflite/sqflite.dart' hide Transaction;
import 'sms_parser.dart';
import 'database_helper.dart';

// Top-level function for background handling (must be outside any class)
@pragma('vm:entry-point')
void backgroundMessageHandler(SmsMessage message) async {
  String? sender = message.address;
  String? body = message.body;
  int? date = message.date;

  if (sender != null && body != null && date != null) {
    final parser = SmsParser();
    final result = parser.parse(sender, body, date);

    if (result.transaction != null) {
      // 1. Check for Rules
      // We need RuleService here but it might be heavy for background.
      // Let's assume we implement rule application later or now if simple.
      // For now, just save.
      await DatabaseHelper.instance.create(result.transaction!);
    } else if (!result.isIgnored) {
      // Save to Unrecognized SMS
      await DatabaseHelper.instance.insertUnrecognizedSms({
        'sender': sender,
        'body': body,
        'reason': result.failureReason ?? 'Unknown',
        'received_at': DateTime.fromMillisecondsSinceEpoch(
          date,
        ).toIso8601String(),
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
        final result = parser.parse(
          message.address!,
          message.body!,
          message.date!,
        );

        if (result.transaction != null) {
          // Apply rules here? Ideally yes.
          batch.insert(
            'transactions',
            result.transaction!.toMap(),
            conflictAlgorithm: ConflictAlgorithm.ignore,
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
            'is_processed': 0, // Default
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
      }
    }

    await batch.commit(noResult: true);
    return count;
  }
}
