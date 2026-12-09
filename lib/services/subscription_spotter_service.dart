import 'dart:math';
import 'package:sqflite/sqflite.dart' hide Transaction;
import '../core/categories.dart';
import '../models/transaction_model.dart';
import 'database_helper.dart';
import 'smart_ledger_service.dart';

enum SubscriptionCadence { weekly, monthly, quarterly, annual }

class DetectedSubscription {
  final String merchantName;
  final String category;
  final SubscriptionCadence cadence;
  final double averageAmount;
  final double latestAmount;
  final double? previousAmount;
  final DateTime lastChargedDate;
  final DateTime nextExpectedDate;
  final int occurrenceCount;
  final bool isUpiAutopay;

  const DetectedSubscription({
    required this.merchantName,
    required this.category,
    required this.cadence,
    required this.averageAmount,
    required this.latestAmount,
    this.previousAmount,
    required this.lastChargedDate,
    required this.nextExpectedDate,
    required this.occurrenceCount,
    required this.isUpiAutopay,
  });

  double? get priceDelta =>
      previousAmount != null ? latestAmount - previousAmount! : null;

  bool get hasPriceHike => (priceDelta ?? 0.0) > 1.0;

  double get monthlyEquivalent {
    switch (cadence) {
      case SubscriptionCadence.weekly:
        return latestAmount * 4.33;
      case SubscriptionCadence.monthly:
        return latestAmount;
      case SubscriptionCadence.quarterly:
        return latestAmount / 3.0;
      case SubscriptionCadence.annual:
        return latestAmount / 12.0;
    }
  }

  String get cadenceLabel {
    switch (cadence) {
      case SubscriptionCadence.weekly:
        return 'Weekly';
      case SubscriptionCadence.monthly:
        return 'Monthly';
      case SubscriptionCadence.quarterly:
        return 'Quarterly';
      case SubscriptionCadence.annual:
        return 'Annual';
    }
  }
}

class SubscriptionSpotterService {
  static String normalizeMerchantKey(String raw) {
    return raw
        .toLowerCase()
        .replaceAll(RegExp(r'\b(upi|mandate|autopay|si|ecs)\b'), ' ')
        .replaceAll(RegExp(r'[\d\-_@#]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Analyzes historical transactions to detect recurring subscriptions across
  /// Weekly, Monthly, Quarterly, and Annual cadences + flags price hikes.
  static List<DetectedSubscription> detectFromTransactions(
    List<Transaction> transactions, {
    DateTime? now,
  }) {
    final refNow = now ?? DateTime.now();
    final cutoff = refNow.subtract(const Duration(days: 400));

    final grouped = <String, List<Transaction>>{};
    for (final t in transactions) {
      if (!SmartLedgerService.countsInAnalytics(t)) continue;
      if (t.type != TransactionType.expense &&
          t.type != TransactionType.credit) {
        continue;
      }
      if (t.date.isBefore(cutoff)) continue;
      final key = normalizeMerchantKey(t.merchantName);
      if (key.length < 3) continue;
      grouped.putIfAbsent(key, () => []).add(t);
    }

    final results = <DetectedSubscription>[];
    for (final entry in grouped.entries) {
      final list = entry.value..sort((a, b) => a.date.compareTo(b.date));
      if (list.length < 2) continue;

      final gaps = <int>[];
      for (int i = 1; i < list.length; i++) {
        final d = list[i].date.difference(list[i - 1].date).inDays;
        if (d > 0) gaps.add(d);
      }
      if (gaps.isEmpty) continue;

      final avgGap = gaps.reduce((a, b) => a + b) / gaps.length;
      final cadence = _classifyCadence(avgGap);
      if (cadence == null) continue;

      // Require cadence intervals to stay consistent (reject random erratic dates)
      final tolerance = switch (cadence) {
        SubscriptionCadence.weekly => 3,
        SubscriptionCadence.monthly => 8,
        SubscriptionCadence.quarterly => 16,
        SubscriptionCadence.annual => 25,
      };
      final consistent = gaps.every((g) => (g - avgGap).abs() <= tolerance);
      if (!consistent) continue;

      // Also verify amounts stay in a recognizable band (tolerance 60% for minor tax/plan tweaks)
      final latest = list.last;
      final prev = list[list.length - 2];
      final avgAmt =
          list.fold(0.0, (s, t) => s + t.amount) / max(1, list.length);
      final maxDiffRatio = list
          .map((t) => (t.amount - avgAmt).abs() / max(1.0, avgAmt))
          .reduce(max);
      if (maxDiffRatio > 0.6) continue;

      final nextDue = switch (cadence) {
        SubscriptionCadence.weekly => latest.date.add(const Duration(days: 7)),
        SubscriptionCadence.monthly => DateTime(
          latest.date.year,
          latest.date.month + 1,
          latest.date.day,
        ),
        SubscriptionCadence.quarterly => DateTime(
          latest.date.year,
          latest.date.month + 3,
          latest.date.day,
        ),
        SubscriptionCadence.annual => DateTime(
          latest.date.year + 1,
          latest.date.month,
          latest.date.day,
        ),
      };

      final isMandate = list.any((t) {
        final combined = '${t.merchantName} ${t.smsBody ?? ''} ${t.description ?? ''}'
            .toLowerCase();
        return t.isRecurring ||
            combined.contains('mandate') ||
            combined.contains('autopay') ||
            combined.contains('auto-debit') ||
            combined.contains('si ');
      });

      results.add(
        DetectedSubscription(
          merchantName: latest.merchantName,
          category: Categories.normalize(latest.category),
          cadence: cadence,
          averageAmount: avgAmt,
          latestAmount: latest.amount,
          previousAmount: prev.amount,
          lastChargedDate: latest.date,
          nextExpectedDate: nextDue,
          occurrenceCount: list.length,
          isUpiAutopay: isMandate,
        ),
      );
    }

    results.sort((a, b) => b.monthlyEquivalent.compareTo(a.monthlyEquivalent));
    return results;
  }

  static SubscriptionCadence? _classifyCadence(double avgDays) {
    if (avgDays >= 5 && avgDays <= 9) return SubscriptionCadence.weekly;
    if (avgDays >= 24 && avgDays <= 36) return SubscriptionCadence.monthly;
    if (avgDays >= 82 && avgDays <= 102) return SubscriptionCadence.quarterly;
    if (avgDays >= 345 && avgDays <= 385) return SubscriptionCadence.annual;
    return null;
  }

  Future<List<DetectedSubscription>> spotSubscriptions({DateTime? now}) async {
    final txns = await DatabaseHelper.instance.readAllTransactions();
    return detectFromTransactions(txns, now: now);
  }

  /// Promotes a spotted subscription into `recurring_bills` & `subscriptions`
  /// so Safe-to-Spend and due reminders include it automatically.
  Future<void> saveAsRecurringBill(DetectedSubscription sub) async {
    final db = await DatabaseHelper.instance.database;
    final now = DateTime.now().toIso8601String();
    await db.insert('recurring_bills', {
      'name': sub.merchantName,
      'amount': sub.latestAmount,
      'category': sub.category,
      'day_of_month': sub.nextExpectedDate.day.clamp(1, 28),
      'is_active': 1,
      'last_paid': sub.lastChargedDate.toIso8601String(),
      'created_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.replace);

    await db.insert('subscriptions', {
      'merchant_name': sub.merchantName,
      'amount': sub.latestAmount,
      'next_payment_date': sub.nextExpectedDate.toIso8601String(),
      'state': 'active',
      'category': sub.category,
      'created_at': now,
      'updated_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }
}
