import '../models/transaction_model.dart';

/// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
/// Financial Health Score Engine
/// Like CIBIL for personal spending habits (0-100)
/// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

class HealthScoreResult {
  final int overallScore; // 0-100
  final int savingsScore;
  final int consistencyScore;
  final int diversityScore;
  final int impulseScore;
  final int emergencyFundScore;
  final String grade; // A+, A, B+, B, C+, C, D, F
  final String gradeLabel;
  final List<HealthInsight> insights;
  final List<HealthTrend> trends;

  HealthScoreResult({
    required this.overallScore,
    required this.savingsScore,
    required this.consistencyScore,
    required this.diversityScore,
    required this.impulseScore,
    required this.emergencyFundScore,
    required this.grade,
    required this.gradeLabel,
    required this.insights,
    required this.trends,
  });
}

class HealthInsight {
  final String title;
  final String description;
  final InsightType type;
  final String emoji;

  HealthInsight({
    required this.title,
    required this.description,
    required this.type,
    required this.emoji,
  });
}

enum InsightType { positive, warning, critical, tip }

class HealthTrend {
  final String month;
  final int score;

  HealthTrend({required this.month, required this.score});
}

class FinancialHealthEngine {
  /// Calculate comprehensive financial health score
  static HealthScoreResult calculate(List<Transaction> transactions) {
    if (transactions.isEmpty) {
      return HealthScoreResult(
        overallScore: 50,
        savingsScore: 50,
        consistencyScore: 50,
        diversityScore: 50,
        impulseScore: 50,
        emergencyFundScore: 50,
        grade: 'N/A',
        gradeLabel: 'Not enough data',
        insights: [
          HealthInsight(
            title: 'Start tracking',
            description: 'Add more transactions to get your health score',
            type: InsightType.tip,
            emoji: '📊',
          ),
        ],
        trends: [],
      );
    }

    final now = DateTime.now();
    final last90Days = now.subtract(const Duration(days: 90));
    final recent = transactions
        .where((t) => t.date.isAfter(last90Days))
        .toList();
    final last30 = transactions
        .where((t) => t.date.isAfter(now.subtract(const Duration(days: 30))))
        .toList();

    // 1. Savings Ratio Score (0-25 points)
    final savingsScore = _calculateSavingsScore(recent);

    // 2. Spending Consistency Score (0-25 points)
    final consistencyScore = _calculateConsistencyScore(recent);

    // 3. Expense Diversity Score (0-20 points)
    final diversityScore = _calculateDiversityScore(recent);

    // 4. Impulse Control Score (0-15 points)
    final impulseScore = _calculateImpulseScore(last30);

    // 5. Emergency Fund Readiness (0-15 points)
    final emergencyScore = _calculateEmergencyFundScore(recent);

    final total =
        (savingsScore +
                consistencyScore +
                diversityScore +
                impulseScore +
                emergencyScore)
            .clamp(0, 100);

    final grade = _getGrade(total);
    final insights = _generateInsights(
      recent,
      savingsScore: savingsScore,
      consistencyScore: consistencyScore,
      diversityScore: diversityScore,
      impulseScore: impulseScore,
      emergencyScore: emergencyScore,
    );

    final trends = _calculateTrends(transactions);

    return HealthScoreResult(
      overallScore: total,
      savingsScore: (savingsScore * 4).clamp(0, 100), // Normalize to 0-100
      consistencyScore: (consistencyScore * 4).clamp(0, 100),
      diversityScore: (diversityScore * 5).clamp(0, 100),
      impulseScore: (impulseScore * 6.67).round().clamp(0, 100),
      emergencyFundScore: (emergencyScore * 6.67).round().clamp(0, 100),
      grade: grade,
      gradeLabel: _getGradeLabel(grade),
      insights: insights,
      trends: trends,
    );
  }

  static int _calculateSavingsScore(List<Transaction> txns) {
    double totalIncome = 0;
    double totalExpense = 0;

    for (final t in txns) {
      if (t.type == TransactionType.income ||
          t.type == TransactionType.credit) {
        totalIncome += t.amount;
      } else if (t.type == TransactionType.expense) {
        totalExpense += t.amount;
      }
    }

    if (totalIncome <= 0) return 12; // Median if no income data

    final savingsRatio = (totalIncome - totalExpense) / totalIncome;

    // 30%+ savings = perfect, 0% = zero, negative = zero
    if (savingsRatio >= 0.30) return 25;
    if (savingsRatio >= 0.20) return 20;
    if (savingsRatio >= 0.10) return 15;
    if (savingsRatio >= 0.0) return 8;
    return 0; // Spending more than earning
  }

  static int _calculateConsistencyScore(List<Transaction> txns) {
    if (txns.length < 7) return 12;

    final expenses = txns
        .where((t) => t.type == TransactionType.expense)
        .toList();
    if (expenses.isEmpty) return 25;

    // Group by week and check variance
    final Map<int, double> weeklySpending = {};
    for (final t in expenses) {
      final weekKey =
          t.date.difference(DateTime(t.date.year, 1, 1)).inDays ~/ 7;
      weeklySpending[weekKey] = (weeklySpending[weekKey] ?? 0) + t.amount;
    }

    if (weeklySpending.length < 2) return 12;

    final values = weeklySpending.values.toList();
    final mean = values.reduce((a, b) => a + b) / values.length;
    if (mean == 0) return 25;

    final variance =
        values.map((v) => (v - mean) * (v - mean)).reduce((a, b) => a + b) /
        values.length;
    final cv =
        (variance > 0 ? variance : 0.0) /
        (mean * mean); // coefficient of variation squared

    // Low variance = consistent = good
    if (cv < 0.1) return 25;
    if (cv < 0.3) return 20;
    if (cv < 0.5) return 15;
    if (cv < 1.0) return 10;
    return 5;
  }

  static int _calculateDiversityScore(List<Transaction> txns) {
    final expenses = txns
        .where((t) => t.type == TransactionType.expense)
        .toList();
    if (expenses.isEmpty) return 10;

    final categories = expenses.map((t) => t.category).toSet();
    final totalExpense = expenses.fold<double>(0, (sum, t) => sum + t.amount);

    // Check if spending is overly concentrated in one category
    final Map<String, double> categorySpending = {};
    for (final t in expenses) {
      categorySpending[t.category] =
          (categorySpending[t.category] ?? 0) + t.amount;
    }

    final maxCategoryShare = categorySpending.values
        .map((v) => v / totalExpense)
        .reduce((a, b) => a > b ? a : b);

    // Diverse spending (no category > 40%) = good
    int score = 0;
    if (categories.length >= 5)
      score += 10;
    else if (categories.length >= 3)
      score += 6;
    else
      score += 3;

    if (maxCategoryShare < 0.4)
      score += 10;
    else if (maxCategoryShare < 0.6)
      score += 6;
    else
      score += 2;

    return score.clamp(0, 20);
  }

  static int _calculateImpulseScore(List<Transaction> txns) {
    final expenses = txns
        .where((t) => t.type == TransactionType.expense)
        .toList();
    if (expenses.isEmpty) return 8;

    int impulseCount = 0;
    final avgAmount =
        expenses.fold<double>(0, (s, t) => s + t.amount) / expenses.length;

    for (final t in expenses) {
      final hour = t.date.hour;
      final isLateNight = hour >= 23 || hour <= 4;
      final isWeekend = t.date.weekday >= 6;
      final isAboveAvg = t.amount > avgAmount * 1.5;

      // Count as impulse if late night + above average, or weekend + 2x average
      if ((isLateNight && isAboveAvg) ||
          (isWeekend && t.amount > avgAmount * 2)) {
        impulseCount++;
      }
    }

    final impulseRatio = impulseCount / expenses.length;

    if (impulseRatio < 0.05) return 15;
    if (impulseRatio < 0.10) return 12;
    if (impulseRatio < 0.20) return 8;
    if (impulseRatio < 0.30) return 4;
    return 2;
  }

  static int _calculateEmergencyFundScore(List<Transaction> txns) {
    // Estimate monthly expenses
    final expenses = txns
        .where((t) => t.type == TransactionType.expense)
        .toList();
    final income = txns
        .where(
          (t) =>
              t.type == TransactionType.income ||
              t.type == TransactionType.credit,
        )
        .toList();

    if (expenses.isEmpty || income.isEmpty) return 8;

    final monthlyExpense =
        expenses.fold<double>(0, (s, t) => s + t.amount) / 3; // 90-day / 3
    final monthlyIncome = income.fold<double>(0, (s, t) => s + t.amount) / 3;

    final monthlySavings = monthlyIncome - monthlyExpense;

    // Can they save 3 months of expenses in a year?
    if (monthlySavings <= 0) return 2;

    final monthsToSave3x = (monthlyExpense * 3) / monthlySavings;

    if (monthsToSave3x <= 6) return 15;
    if (monthsToSave3x <= 12) return 12;
    if (monthsToSave3x <= 18) return 8;
    return 4;
  }

  static String _getGrade(int score) {
    if (score >= 90) return 'A+';
    if (score >= 80) return 'A';
    if (score >= 70) return 'B+';
    if (score >= 60) return 'B';
    if (score >= 50) return 'C+';
    if (score >= 40) return 'C';
    if (score >= 30) return 'D';
    return 'F';
  }

  static String _getGradeLabel(String grade) {
    switch (grade) {
      case 'A+':
        return 'Exceptional';
      case 'A':
        return 'Excellent';
      case 'B+':
        return 'Very Good';
      case 'B':
        return 'Good';
      case 'C+':
        return 'Fair';
      case 'C':
        return 'Needs Work';
      case 'D':
        return 'Poor';
      case 'F':
        return 'Critical';
      default:
        return 'Unknown';
    }
  }

  static List<HealthInsight> _generateInsights(
    List<Transaction> txns, {
    required int savingsScore,
    required int consistencyScore,
    required int diversityScore,
    required int impulseScore,
    required int emergencyScore,
  }) {
    final insights = <HealthInsight>[];

    // Savings insights
    if (savingsScore >= 20) {
      insights.add(
        HealthInsight(
          title: 'Great saver!',
          description: 'You\'re saving 20%+ of your income — keep it up!',
          type: InsightType.positive,
          emoji: '💰',
        ),
      );
    } else if (savingsScore < 10) {
      insights.add(
        HealthInsight(
          title: 'Savings below 10%',
          description:
              'Try the 50/30/20 rule: 50% needs, 30% wants, 20% savings',
          type: InsightType.critical,
          emoji: '⚠️',
        ),
      );
    }

    // Consistency
    if (consistencyScore >= 20) {
      insights.add(
        HealthInsight(
          title: 'Consistent spender',
          description:
              'Your weekly spending is predictable — great discipline!',
          type: InsightType.positive,
          emoji: '📈',
        ),
      );
    } else if (consistencyScore < 10) {
      insights.add(
        HealthInsight(
          title: 'Erratic spending',
          description:
              'Your spending swings wildly week-to-week. Set weekly limits.',
          type: InsightType.warning,
          emoji: '📉',
        ),
      );
    }

    // Impulse
    if (impulseScore < 8) {
      insights.add(
        HealthInsight(
          title: 'Impulse buying detected',
          description:
              'Multiple late-night/weekend big purchases found. Sleep on it!',
          type: InsightType.warning,
          emoji: '🛒',
        ),
      );
    }

    // Diversity
    if (diversityScore >= 15) {
      insights.add(
        HealthInsight(
          title: 'Well-balanced spending',
          description: 'No single category dominates your expenses',
          type: InsightType.positive,
          emoji: '⚖️',
        ),
      );
    } else if (diversityScore < 8) {
      final expenses = txns
          .where((t) => t.type == TransactionType.expense)
          .toList();
      final cats = <String, double>{};
      for (final t in expenses) {
        cats[t.category] = (cats[t.category] ?? 0) + t.amount;
      }
      if (cats.isNotEmpty) {
        final topCat = cats.entries.reduce((a, b) => a.value > b.value ? a : b);
        insights.add(
          HealthInsight(
            title: 'Over-concentrated spending',
            description:
                '"${topCat.key}" takes up most of your budget. Diversify.',
            type: InsightType.warning,
            emoji: '🎯',
          ),
        );
      }
    }

    // Emergency fund
    if (emergencyScore < 8) {
      insights.add(
        HealthInsight(
          title: 'Build emergency fund',
          description:
              'You can\'t save 3 months of expenses within a year. Cut non-essentials.',
          type: InsightType.critical,
          emoji: '🆘',
        ),
      );
    }

    // Always add a tip
    insights.add(
      HealthInsight(
        title: 'Pro tip',
        description:
            'Review your top 3 expenses every Sunday — awareness cuts spending 15%',
        type: InsightType.tip,
        emoji: '💡',
      ),
    );

    return insights;
  }

  static List<HealthTrend> _calculateTrends(List<Transaction> allTxns) {
    final now = DateTime.now();
    final trends = <HealthTrend>[];

    for (int i = 5; i >= 0; i--) {
      final monthStart = DateTime(now.year, now.month - i, 1);
      final monthEnd = DateTime(now.year, now.month - i + 1, 0);
      final monthLabel = _monthName(monthStart.month);

      final monthTxns = allTxns
          .where((t) => t.date.isAfter(monthStart) && t.date.isBefore(monthEnd))
          .toList();

      if (monthTxns.isEmpty) {
        trends.add(HealthTrend(month: monthLabel, score: 0));
        continue;
      }

      // Quick score for the month (simplified)
      double income = 0, expense = 0;
      for (final t in monthTxns) {
        if (t.type == TransactionType.income ||
            t.type == TransactionType.credit) {
          income += t.amount;
        } else if (t.type == TransactionType.expense) {
          expense += t.amount;
        }
      }

      final savingsRatio = income > 0 ? (income - expense) / income : 0.0;
      final score = (50 + savingsRatio * 50).clamp(0, 100).round();
      trends.add(HealthTrend(month: monthLabel, score: score));
    }

    return trends;
  }

  static String _monthName(int month) {
    const names = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return names[((month - 1) % 12).clamp(0, 11)];
  }
}
