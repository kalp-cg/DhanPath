import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/material.dart';
import 'database_helper.dart';
import 'sms_service.dart';
import '../core/utils/release_logging.dart';

/// Action IDs shared between NotificationService buttons and background handler.
class NotificationActionIds {
  static const markPaid = 'action_mark_paid';
  static const excludeTxn = 'action_exclude_txn';
  static const notExpense = 'action_not_expense';
}

/// Executes a background notification action against SQLite.
/// Separated from the Flutter entrypoint wrapper so unit/DB tests can verify
/// every action directly with `sqflite_common_ffi`.
Future<bool> handleNotificationActionResponse({
  required String? actionId,
  required String? payload,
  DateTime? now,
}) async {
  if (actionId == null || actionId.isEmpty || payload == null || payload.isEmpty) {
    return false;
  }

  final timestamp = (now ?? DateTime.now()).toIso8601String();
  final db = await DatabaseHelper.instance.database;

  if (actionId == NotificationActionIds.excludeTxn ||
      actionId == NotificationActionIds.notExpense) {
    final txnId = _parseTxnIdPayload(payload);
    if (txnId == null) return false;

    final updates = actionId == NotificationActionIds.notExpense
        ? {'is_deleted': 1, 'excluded_from_analytics': 1}
        : {'excluded_from_analytics': 1};

    final count = await db.update(
      'transactions',
      updates,
      where: 'id = ?',
      whereArgs: [txnId],
    );
    if (count > 0) {
      try {
        SmsService.notifyTransactionUpdated();
      } catch (_) {}
      return true;
    }
    return false;
  }

  if (actionId == NotificationActionIds.markPaid) {
    final parts = payload.split('_');
    if (parts.length < 2) return false;
    final type = parts[0];
    final id = int.tryParse(parts[1]);
    if (id == null) return false;

    if (type == 'emi') {
      final emiData = await db.query('emis', where: 'id = ?', whereArgs: [id]);
      if (emiData.isEmpty) return false;
      final emi = emiData.first;
      final paid = (emi['paid_months'] as num?)?.toInt() ?? 0;
      final tenure = (emi['tenure_months'] as num?)?.toInt() ?? 0;
      if (paid >= tenure) return false;
      await db.update(
        'emis',
        {'paid_months': paid + 1, 'updated_at': timestamp},
        where: 'id = ?',
        whereArgs: [id],
      );
      try {
        SmsService.notifyTransactionUpdated();
      } catch (_) {}
      return true;
    } else if (type == 'recurring') {
      final updated = await db.update(
        'recurring_bills',
        {'last_paid': timestamp},
        where: 'id = ?',
        whereArgs: [id],
      );
      if (updated > 0) {
        SmsService.notifyTransactionUpdated();
        return true;
      }
    } else if (type == 'bill') {
      final updated = await db.update(
        'bill_reminders',
        {
          'status': 'paid',
          'last_paid_date': timestamp,
          'updated_at': timestamp,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      if (updated > 0) {
        try {
          SmsService.notifyTransactionUpdated();
        } catch (_) {}
        return true;
      }
    }
  }

  return false;
}

int? _parseTxnIdPayload(String payload) {
  if (payload.startsWith('txn:')) {
    return int.tryParse(payload.substring(4));
  }
  return int.tryParse(payload);
}

@pragma('vm:entry-point')
void notificationTapBackground(NotificationResponse notificationResponse) async {
  silenceLogsInRelease();
  debugPrint(
    'Notification action triggered: ${notificationResponse.actionId} '
    'with payload: ${notificationResponse.payload}',
  );
  try {
    await handleNotificationActionResponse(
      actionId: notificationResponse.actionId,
      payload: notificationResponse.payload,
    );
  } catch (e) {
    debugPrint('Action Error: $e');
  }
}
