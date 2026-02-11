import '../models/transaction_model.dart';
import 'package:intl/intl.dart';
import 'user_preferences_service.dart';

/// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
/// Smart Prediction Engine
/// Predicts upcoming bills, detects impulse buys,
/// finds ghost subscriptions, analyzes money flow
/// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

// ────────── Bill Prediction ──────────

class PredictedBill {
  final String merchant;
  final double estimatedAmount;
  final DateTime predictedDate;
  final int confidence; // 0-100
  final String frequency; // Monthly, Weekly, etc.
  final double avgAmount;
  final int occurrences;

  PredictedBill({
    required this.merchant,
    required this.estimatedAmount,
    required this.predictedDate,
    required this.confidence,
    required this.frequency,
    required this.avgAmount,
    required this.occurrences,
  });
}

class BillPredictionEngine {
  static List<PredictedBill> predict(List<Transaction> transactions) {
    final expenses = transactions
        .where((t) => t.type == TransactionType.expense && !t.isDeleted)
        .toList();

    if (expenses.isEmpty) return [];

    // Group by merchant
    final Map<String, List<Transaction>> byMerchant = {};
    for (final t in expenses) {
      final key = t.merchantName.toLowerCase().trim();
      byMerchant.putIfAbsent(key, () => []).add(t);
    }

    final predictions = <PredictedBill>[];
    final now = DateTime.now();

    for (final entry in byMerchant.entries) {
      final txns = entry.value;
      if (txns.length < 2) continue;

      txns.sort((a, b) => a.date.compareTo(b.date));

      // Calculate intervals between transactions
      final intervals = <int>[];
      for (int i = 1; i < txns.length; i++) {
        intervals.add(txns[i].date.difference(txns[i - 1].date).inDays);
      }

      if (intervals.isEmpty) continue;

      final avgInterval = intervals.reduce((a, b) => a + b) / intervals.length;

      // Skip if too irregular (interval variance too high)
      if (avgInterval < 5 || avgInterval > 95) continue;

      final variance =
          intervals
              .map((i) => (i - avgInterval) * (i - avgInterval))
              .reduce((a, b) => a + b) /
          intervals.length;
      final stdDev = variance > 0 ? _sqrt(variance) : 0.0;

      // Confidence based on regularity
      final regularity = avgInterval > 0
          ? (1 - (stdDev / avgInterval)).clamp(0.0, 1.0)
          : 0.0;
      final confidence =
          (regularity * 80 + (txns.length.clamp(0, 10) / 10) * 20).round();

      if (confidence < 30) continue;

      // Predict next date
      final lastDate = txns.last.date;
      final predictedDate = lastDate.add(Duration(days: avgInterval.round()));

      // Only show upcoming predictions (next 45 days)
      if (predictedDate.isBefore(now.subtract(const Duration(days: 5))) ||
          predictedDate.isAfter(now.add(const Duration(days: 45)))) {
        continue;
      }

      final avgAmount =
          txns.fold<double>(0, (s, t) => s + t.amount) / txns.length;

      // Determine frequency label
      String frequency;
      if (avgInterval >= 25 && avgInterval <= 35) {
        frequency = 'Monthly';
      } else if (avgInterval >= 12 && avgInterval <= 17) {
        frequency = 'Bi-weekly';
      } else if (avgInterval >= 5 && avgInterval <= 9) {
        frequency = 'Weekly';
      } else if (avgInterval >= 80 && avgInterval <= 100) {
        frequency = 'Quarterly';
      } else {
        frequency = 'Every ${avgInterval.round()} days';
      }

      predictions.add(
        PredictedBill(
          merchant: txns.first.merchantName,
          estimatedAmount: avgAmount,
          predictedDate: predictedDate,
          confidence: confidence,
          frequency: frequency,
          avgAmount: avgAmount,
          occurrences: txns.length,
        ),
      );
    }

    // Sort by predicted date
    predictions.sort((a, b) => a.predictedDate.compareTo(b.predictedDate));
    return predictions;
  }

  static double _sqrt(double value) {
    if (value <= 0) return 0;
    double guess = value / 2;
    for (int i = 0; i < 20; i++) {
      guess = (guess + value / guess) / 2;
    }
    return guess;
  }
}

// ────────── Impulse Buy Detector ──────────

class ImpulseBuy {
  final Transaction transaction;
  final List<String> reasons;
  final int riskScore; // 0-100

  ImpulseBuy({
    required this.transaction,
    required this.reasons,
    required this.riskScore,
  });
}

class ImpulseBuyResult {
  final List<ImpulseBuy> impulsebuys;
  final double totalImpulseAmount;
  final double percentOfSpending;
  final int impulseCount;
  final String worstTime; // e.g. "Late Night (11PM-4AM)"
  final String worstDay; // e.g. "Saturday"

  ImpulseBuyResult({
    required this.impulsebuys,
    required this.totalImpulseAmount,
    required this.percentOfSpending,
    required this.impulseCount,
    required this.worstTime,
    required this.worstDay,
  });
}

class ImpulseBuyDetector {
  static ImpulseBuyResult detect(List<Transaction> transactions) {
    final now = DateTime.now();
    final last30 = transactions
        .where(
          (t) =>
              t.type == TransactionType.expense &&
              !t.isDeleted &&
              t.date.isAfter(now.subtract(const Duration(days: 30))),
        )
        .toList();

    if (last30.isEmpty) {
      return ImpulseBuyResult(
        impulsebuys: [],
        totalImpulseAmount: 0,
        percentOfSpending: 0,
        impulseCount: 0,
        worstTime: 'N/A',
        worstDay: 'N/A',
      );
    }

    final avgAmount =
        last30.fold<double>(0, (s, t) => s + t.amount) / last30.length;
    final totalSpending = last30.fold<double>(0, (s, t) => s + t.amount);

    // Track time/day patterns
    final Map<int, int> hourCounts = {};
    final Map<int, int> dayCounts = {};

    final impulseList = <ImpulseBuy>[];

    for (final t in last30) {
      final reasons = <String>[];
      int riskScore = 0;

      final hour = t.date.hour;
      final weekday = t.date.weekday;

      hourCounts[hour] = (hourCounts[hour] ?? 0) + 1;
      dayCounts[weekday] = (dayCounts[weekday] ?? 0) + 1;

      // Late night (11PM - 4AM)
      if (hour >= 23 || hour <= 4) {
        reasons.add('Late-night purchase (${_formatHour(hour)})');
        riskScore += 30;
      }

      // Weekend splurge
      if (weekday >= 6) {
        reasons.add('Weekend spending');
        riskScore += 15;
      }

      // Significantly above average
      if (t.amount > avgAmount * 2) {
        reasons.add(
          '${(t.amount / avgAmount).toStringAsFixed(1)}x your average',
        );
        riskScore += 25;
      } else if (t.amount > avgAmount * 1.5) {
        reasons.add(
          '${(t.amount / avgAmount).toStringAsFixed(1)}x your average',
        );
        riskScore += 15;
      }

      // Multiple purchases same day
      final sameDayCount = last30
          .where(
            (other) =>
                other.date.year == t.date.year &&
                other.date.month == t.date.month &&
                other.date.day == t.date.day,
          )
          .length;
      if (sameDayCount >= 3) {
        reasons.add('$sameDayCount purchases in one day');
        riskScore += 20;
      }

      // Non-essential categories
      final impulseCategories = [
        'shopping',
        'entertainment',
        'food',
        'dining',
        'online',
        'gaming',
        'alcohol',
        'fashion',
      ];
      if (impulseCategories.any((c) => t.category.toLowerCase().contains(c))) {
        reasons.add('Non-essential category');
        riskScore += 10;
      }

      if (riskScore >= 30 && reasons.isNotEmpty) {
        impulseList.add(
          ImpulseBuy(
            transaction: t,
            reasons: reasons,
            riskScore: riskScore.clamp(0, 100),
          ),
        );
      }
    }

    impulseList.sort((a, b) => b.riskScore.compareTo(a.riskScore));

    final totalImpulse = impulseList.fold<double>(
      0,
      (s, ib) => s + ib.transaction.amount,
    );

    // Find worst time
    String worstTime = 'N/A';
    if (hourCounts.isNotEmpty) {
      final worstHour = hourCounts.entries
          .reduce((a, b) => a.value > b.value ? a : b)
          .key;
      worstTime = _formatHour(worstHour);
    }

    // Find worst day
    String worstDay = 'N/A';
    if (dayCounts.isNotEmpty) {
      final worstDayNum = dayCounts.entries
          .reduce((a, b) => a.value > b.value ? a : b)
          .key;
      worstDay = _dayName(worstDayNum);
    }

    return ImpulseBuyResult(
      impulsebuys: impulseList,
      totalImpulseAmount: totalImpulse,
      percentOfSpending: totalSpending > 0
          ? (totalImpulse / totalSpending * 100)
          : 0,
      impulseCount: impulseList.length,
      worstTime: worstTime,
      worstDay: worstDay,
    );
  }

  static String _formatHour(int hour) {
    if (hour == 0) return '12 AM';
    if (hour < 12) return '$hour AM';
    if (hour == 12) return '12 PM';
    return '${hour - 12} PM';
  }

  static String _dayName(int weekday) {
    const names = [
      '',
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    return names[weekday.clamp(1, 7)];
  }
}

// ────────── Ghost Subscription Finder ──────────

class GhostSubscription {
  final String merchant;
  final double amount;
  final String frequency;
  final DateTime lastCharged;
  final int totalCharges;
  final double totalSpent;
  final String reason;

  GhostSubscription({
    required this.merchant,
    required this.amount,
    required this.frequency,
    required this.lastCharged,
    required this.totalCharges,
    required this.totalSpent,
    required this.reason,
  });
}

class GhostSubscriptionFinder {
  static List<GhostSubscription> find(List<Transaction> transactions) {
    final expenses = transactions
        .where((t) => t.type == TransactionType.expense && !t.isDeleted)
        .toList();

    if (expenses.isEmpty) return [];

    // Group by merchant
    final Map<String, List<Transaction>> byMerchant = {};
    for (final t in expenses) {
      final key = t.merchantName.toLowerCase().trim();
      byMerchant.putIfAbsent(key, () => []).add(t);
    }

    final ghosts = <GhostSubscription>[];

    for (final entry in byMerchant.entries) {
      final txns = entry.value;
      if (txns.length < 3) continue;

      txns.sort((a, b) => a.date.compareTo(b.date));

      // Check for consistent small amounts (under ₹2000)
      final amounts = txns.map((t) => t.amount).toList();
      final avgAmount = amounts.reduce((a, b) => a + b) / amounts.length;
      if (avgAmount > 2000) continue; // Skip large payments

      // Check amount consistency (within 20%)
      final amountVariance = amounts.any(
        (a) => (a - avgAmount).abs() / avgAmount > 0.2,
      );
      if (amountVariance) continue; // Amounts inconsistent, not a subscription

      // Calculate intervals
      final intervals = <int>[];
      for (int i = 1; i < txns.length; i++) {
        intervals.add(txns[i].date.difference(txns[i - 1].date).inDays);
      }
      final avgInterval = intervals.reduce((a, b) => a + b) / intervals.length;

      if (avgInterval < 5 || avgInterval > 95) continue;

      // Determine reason it might be a ghost
      final String reason;
      final now = DateTime.now();
      final daysSinceLastCharge = now.difference(txns.last.date).inDays;

      // Subscription-like keywords
      final subKeywords = [
        'netflix',
        'spotify',
        'amazon',
        'prime',
        'hotstar',
        'disney',
        'youtube',
        'google',
        'apple',
        'icloud',
        'microsoft',
        'adobe',
        'subscription',
        'premium',
        'membership',
        'plan',
        'cloud',
        'jio',
        'airtel',
        'vi ',
        'bsnl',
        'autopay',
        'recurring',
        'gym',
        'ott',
        'zee',
        'sonyliv',
        'mubi',
        'crunchyroll',
      ];

      final merchantLower = entry.key;
      final isLikelySubscription = subKeywords.any(
        (kw) => merchantLower.contains(kw),
      );

      if (!isLikelySubscription && txns.length < 4) continue;

      if (daysSinceLastCharge > avgInterval * 2) {
        reason =
            'Still being charged — last seen ${daysSinceLastCharge} days ago';
      } else if (avgAmount < 100) {
        reason =
            'Micro-charge you might not notice (${CurrencyHelper.symbol}${avgAmount.toStringAsFixed(0)}/charge)';
      } else if (txns.length >= 6) {
        reason = 'Recurring for ${txns.length} months — still need it?';
      } else {
        reason = 'Regular recurring charge detected';
      }

      String frequency;
      if (avgInterval >= 25 && avgInterval <= 35) {
        frequency = 'Monthly';
      } else if (avgInterval >= 80 && avgInterval <= 100) {
        frequency = 'Quarterly';
      } else if (avgInterval >= 350 && avgInterval <= 380) {
        frequency = 'Yearly';
      } else {
        frequency = 'Every ${avgInterval.round()} days';
      }

      ghosts.add(
        GhostSubscription(
          merchant: txns.first.merchantName,
          amount: avgAmount,
          frequency: frequency,
          lastCharged: txns.last.date,
          totalCharges: txns.length,
          totalSpent: txns.fold<double>(0, (s, t) => s + t.amount),
          reason: reason,
        ),
      );
    }

    // Sort by total spent (most wasteful first)
    ghosts.sort((a, b) => b.totalSpent.compareTo(a.totalSpent));
    return ghosts;
  }
}

// ────────── Money Flow Analysis ──────────

class MoneyFlowNode {
  final String name;
  final double amount;
  final bool isSource; // true = income, false = expense category

  MoneyFlowNode({
    required this.name,
    required this.amount,
    required this.isSource,
  });
}

class MoneyFlowLink {
  final String from;
  final String to;
  final double amount;

  MoneyFlowLink({required this.from, required this.to, required this.amount});
}

class MoneyFlowData {
  final List<MoneyFlowNode> nodes;
  final List<MoneyFlowLink> links;
  final double totalIncome;
  final double totalExpense;
  final double savings;

  MoneyFlowData({
    required this.nodes,
    required this.links,
    required this.totalIncome,
    required this.totalExpense,
    required this.savings,
  });
}

class MoneyFlowAnalyzer {
  static MoneyFlowData analyze(List<Transaction> transactions) {
    final now = DateTime.now();
    final thisMonth = transactions
        .where(
          (t) =>
              t.date.month == now.month &&
              t.date.year == now.year &&
              !t.isDeleted,
        )
        .toList();

    // Income sources
    final Map<String, double> incomeSources = {};
    for (final t in thisMonth) {
      if (t.type == TransactionType.income ||
          t.type == TransactionType.credit) {
        final source = t.category.isNotEmpty ? t.category : 'Other Income';
        incomeSources[source] = (incomeSources[source] ?? 0) + t.amount;
      }
    }

    // Expense categories
    final Map<String, double> expenseCategories = {};
    for (final t in thisMonth) {
      if (t.type == TransactionType.expense) {
        final cat = t.category.isNotEmpty ? t.category : 'Uncategorized';
        expenseCategories[cat] = (expenseCategories[cat] ?? 0) + t.amount;
      }
    }

    final totalIncome = incomeSources.values.fold<double>(0, (s, v) => s + v);
    final totalExpense = expenseCategories.values.fold<double>(
      0,
      (s, v) => s + v,
    );

    // Build nodes
    final nodes = <MoneyFlowNode>[];
    for (final entry in incomeSources.entries) {
      nodes.add(
        MoneyFlowNode(name: entry.key, amount: entry.value, isSource: true),
      );
    }
    // Center node: "You"
    nodes.add(MoneyFlowNode(name: 'You', amount: totalIncome, isSource: true));
    for (final entry in expenseCategories.entries) {
      nodes.add(
        MoneyFlowNode(name: entry.key, amount: entry.value, isSource: false),
      );
    }
    if (totalIncome > totalExpense) {
      nodes.add(
        MoneyFlowNode(
          name: 'Savings',
          amount: totalIncome - totalExpense,
          isSource: false,
        ),
      );
    }

    // Build links
    final links = <MoneyFlowLink>[];
    for (final entry in incomeSources.entries) {
      links.add(MoneyFlowLink(from: entry.key, to: 'You', amount: entry.value));
    }
    for (final entry in expenseCategories.entries) {
      links.add(MoneyFlowLink(from: 'You', to: entry.key, amount: entry.value));
    }
    if (totalIncome > totalExpense) {
      links.add(
        MoneyFlowLink(
          from: 'You',
          to: 'Savings',
          amount: totalIncome - totalExpense,
        ),
      );
    }

    return MoneyFlowData(
      nodes: nodes,
      links: links,
      totalIncome: totalIncome,
      totalExpense: totalExpense,
      savings: totalIncome - totalExpense,
    );
  }
}
