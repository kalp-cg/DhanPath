import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/database_helper.dart';
import '../services/user_preferences_service.dart';

class RecurringExpenseScreen extends StatefulWidget {
  const RecurringExpenseScreen({super.key});

  @override
  State<RecurringExpenseScreen> createState() => _RecurringExpenseScreenState();
}

class _RecurringExpenseScreenState extends State<RecurringExpenseScreen> {
  late Future<List<Map<String, dynamic>>> _recurringExpenses;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  void _loadData() {
    setState(() {
      _recurringExpenses = _findRecurringExpenses();
    });
  }

  Future<List<Map<String, dynamic>>> _findRecurringExpenses() async {
    final db = await DatabaseHelper.instance.database;

    // Find transactions that occur multiple times (same description)
    final results = await db.rawQuery('''
      SELECT 
        description,
        category,
        COUNT(*) as occurrence_count,
        SUM(amount) as total_spent,
        AVG(amount) as avg_amount,
        MIN(date) as first_date,
        MAX(date) as last_date,
        GROUP_CONCAT(date) as all_dates
      FROM transactions
      WHERE type = 'expense' 
      AND description IS NOT NULL 
      AND description != ''
      AND date >= date('now', '-180 days')
      GROUP BY description
      HAVING occurrence_count >= 2
      ORDER BY occurrence_count DESC, total_spent DESC
    ''');

    // Calculate frequency for each recurring expense
    for (var expense in results) {
      final dates =
          (expense['all_dates'] as String)
              .split(',')
              .map((d) => DateTime.parse(d))
              .toList()
            ..sort();

      // Calculate average days between transactions
      if (dates.length > 1) {
        int totalDays = 0;
        for (int i = 1; i < dates.length; i++) {
          totalDays += dates[i].difference(dates[i - 1]).inDays;
        }
        final avgDays = totalDays / (dates.length - 1);
        expense['frequency_days'] = avgDays.round();

        // Determine frequency type
        if (avgDays <= 35 && avgDays >= 25) {
          expense['frequency_type'] = 'Monthly';
        } else if (avgDays <= 10 && avgDays >= 5) {
          expense['frequency_type'] = 'Weekly';
        } else if (avgDays <= 95 && avgDays >= 85) {
          expense['frequency_type'] = 'Quarterly';
        } else {
          expense['frequency_type'] = 'Every ${avgDays.round()} days';
        }

        // Predict next occurrence
        final lastDate = dates.last;
        final nextDate = lastDate.add(Duration(days: avgDays.round()));
        expense['next_expected'] = nextDate.toIso8601String();
      }
    }

    return results;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Recurring Expenses')),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _recurringExpenses,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final expenses = snapshot.data!;

          if (expenses.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.repeat, size: 64, color: Colors.grey[400]),
                  const SizedBox(height: 16),
                  const Text('No recurring expenses detected'),
                  const SizedBox(height: 8),
                  Text(
                    'Expenses that occur regularly will appear here',
                    style: TextStyle(color: Colors.grey[600]),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: expenses.length,
            itemBuilder: (context, index) {
              final expense = expenses[index];
              final count = expense['occurrence_count'] as int;
              final totalSpent = (expense['total_spent'] as num).toDouble();
              final avgAmount = (expense['avg_amount'] as num).toDouble();
              final frequencyType = expense['frequency_type'] ?? 'Irregular';
              final frequencyDays = expense['frequency_days'] ?? 0;

              // Check if it's due soon (within next 7 days)
              final nextExpected = expense['next_expected'] != null
                  ? DateTime.parse(expense['next_expected'])
                  : null;
              final isDueSoon =
                  nextExpected != null &&
                  nextExpected.difference(DateTime.now()).inDays <= 7 &&
                  nextExpected.isAfter(DateTime.now());

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                color: isDueSoon ? Colors.orange.shade50 : null,
                child: ExpansionTile(
                  leading: CircleAvatar(
                    backgroundColor: isDueSoon
                        ? Colors.orange
                        : Theme.of(context).colorScheme.primary,
                    child: Icon(
                      frequencyType.contains('Monthly')
                          ? Icons.calendar_month
                          : frequencyType.contains('Weekly')
                          ? Icons.calendar_view_week
                          : Icons.repeat,
                      color: Colors.white,
                    ),
                  ),
                  title: Text(
                    expense['description'],
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 4),
                      Text('$frequencyType • $count times'),
                      if (isDueSoon)
                        Container(
                          margin: const EdgeInsets.only(top: 4),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.orange,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            '⚠️ Due Soon',
                            style: TextStyle(color: Colors.white, fontSize: 11),
                          ),
                        ),
                    ],
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${CurrencyHelper.symbol}${avgAmount.toStringAsFixed(0)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        'per time',
                        style: TextStyle(color: Colors.grey[600], fontSize: 11),
                      ),
                    ],
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildDetailRow(
                            'Total Spent',
                            '${CurrencyHelper.symbol}${totalSpent.toStringAsFixed(0)}',
                          ),
                          _buildDetailRow('Occurrences', '$count times'),
                          _buildDetailRow(
                            'Average Amount',
                            '${CurrencyHelper.symbol}${avgAmount.toStringAsFixed(0)}',
                          ),
                          _buildDetailRow('Frequency', frequencyType),
                          _buildDetailRow(
                            'Category',
                            expense['category'] ?? 'Unknown',
                          ),
                          _buildDetailRow(
                            'First Seen',
                            DateFormat(
                              'MMM dd, yyyy',
                            ).format(DateTime.parse(expense['first_date'])),
                          ),
                          _buildDetailRow(
                            'Last Seen',
                            DateFormat(
                              'MMM dd, yyyy',
                            ).format(DateTime.parse(expense['last_date'])),
                          ),
                          if (nextExpected != null)
                            _buildDetailRow(
                              'Next Expected',
                              '${DateFormat('MMM dd, yyyy').format(nextExpected)} (${nextExpected.difference(DateTime.now()).inDays} days)',
                            ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Theme.of(
                                context,
                              ).colorScheme.primary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.info,
                                  size: 16,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'You spend ${CurrencyHelper.symbol}${totalSpent.toStringAsFixed(0)} every ${frequencyDays > 0 ? "$frequencyDays days" : "period"} on average',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: Colors.grey[600])),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}
