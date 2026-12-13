import 'package:intl/intl.dart';
import 'package:sqflite/sqflite.dart';

/// Decides whether an incoming transaction is a re-delivery of one already
/// stored. Candidates passed in must already match on amount, type and a
/// time window (the caller's SQL query).
///
/// The same payment often arrives twice (bank SMS + UPI app notification, or
/// a bank sending two SMS), but two genuine payments of the same amount close
/// together must both be kept.
class DuplicateDetector {
  /// Reference stamped on transactions captured from UPI app notifications.
  static const pushReference = 'UPI-NOTIF';

  /// Two push notifications further apart than this are separate payments.
  static const pushRepostWindow = Duration(seconds: 60);

  /// A reference is trusted only if it looks like a real bank/UPI id; the SMS
  /// extractor can also yield words such as "of" or "no".
  static String? strongReference(String? ref) {
    if (ref == null) return null;
    final r = ref.trim().toUpperCase();
    if (r == pushReference || r.length < 6) return null;
    if (!RegExp(r'\d').hasMatch(r)) return null;
    return r;
  }

  static bool isDuplicate({
    required String? reference,
    required DateTime date,
    required String? existingReference,
    required DateTime existingDate,
  }) {
    final a = strongReference(reference);
    final b = strongReference(existingReference);
    if (a != null && b != null) return a == b;

    final bothPush =
        reference == pushReference && existingReference == pushReference;
    if (bothPush) {
      return date.difference(existingDate).abs() <= pushRepostWindow;
    }

    // Cross-source (SMS vs notification) or reference-less SMS: the caller's
    // amount + type + time window match is the best evidence available.
    return true;
  }

  /// True if any of the window-matched rows is the same transaction.
  static bool matchesAny({
    required String? reference,
    required DateTime date,
    required Iterable<Map<String, Object?>> candidates,
  }) {
    for (final row in candidates) {
      final existingDate = DateTime.tryParse(row['date']?.toString() ?? '');
      if (existingDate == null) continue;
      if (isDuplicate(
        reference: reference,
        date: date,
        existingReference: row['reference'] as String?,
        existingDate: existingDate,
      )) {
        return true;
      }
    }
    return false;
  }

  /// The text to store with a live message, or null if this exact message is
  /// already in the ledger (also when the user deleted it since).
  ///
  /// `sms_body` is unique and inserts replace on conflict, so saving the same
  /// words twice deletes the first row. UPI alerts carry no date or reference:
  /// "Paid ₹20 to Sharma Tea Stall" reads the same every morning.
  static Future<String?> storableBody(
    DatabaseExecutor db, {
    required String body,
    required DateTime date,
  }) async {
    final dated = '$body [${DateFormat('d MMM yyyy, HH:mm:ss').format(date)}]';
    final rows = await db.query(
      'transactions',
      columns: ['sms_body', 'date'],
      where: 'sms_body IN (?, ?)',
      whereArgs: [body, dated],
    );
    if (rows.isEmpty) return body;
    for (final row in rows) {
      if (row['sms_body'] == dated) return null;
      final stored = DateTime.tryParse(row['date']?.toString() ?? '');
      if (stored != null && stored.difference(date).abs() <= pushRepostWindow) {
        return null;
      }
    }
    return dated;
  }
}
