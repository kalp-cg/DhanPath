import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:fl_chart/fl_chart.dart';
import '../services/database_helper.dart';
import '../services/user_preferences_service.dart';

class CashFlowScreen extends StatefulWidget {
  const CashFlowScreen({super.key});

  @override
  State<CashFlowScreen> createState() => _CashFlowScreenState();
}

class _CashFlowScreenState extends State<CashFlowScreen> {
  late Future<Map<String, dynamic>> _cashFlowData;
  late Future<List<Map<String, dynamic>>> _monthlyData;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  void _loadData() {
    _cashFlowData = _calculateCashFlow();
    _monthlyData = _getMonthlyData();
  }

  Future<Map<String, dynamic>> _calculateCashFlow() async {
    final db = await DatabaseHelper.instance.database;

    // Get current month income/expense
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month, 1);
    final monthEnd = DateTime(
      now.year,
      now.month + 1,
      0,
    ).add(const Duration(hours: 23));

    final transactionsResult = await db.rawQuery(
      '''
      SELECT 
        SUM(CASE WHEN type = "income" THEN amount ELSE 0 END) as income,
        SUM(CASE WHEN type = "expense" THEN amount ELSE 0 END) as expense
      FROM transactions 
      WHERE date BETWEEN ? AND ?
      ''',
      [monthStart.toIso8601String(), monthEnd.toIso8601String()],
    );

    final income =
        (transactionsResult.first['income'] as num?)?.toDouble() ?? 0.0;
    final expense =
        (transactionsResult.first['expense'] as num?)?.toDouble() ?? 0.0;

    // Get upcoming bills
    final billsResult = await db.rawQuery(
      '''
      SELECT SUM(amount) as total FROM bill_reminders 
      WHERE next_due_date >= ? AND status = "pending"
      ''',
      [now.toIso8601String()],
    );
    final upcomingBills =
        (billsResult.first['total'] as num?)?.toDouble() ?? 0.0;

    // Calculate projected cash position
    final projectedCash = income - expense - upcomingBills;

    return {
      'income': income,
      'expense': expense,
      'upcomingBills': upcomingBills,
      'netCash': income - expense,
      'projectedCash': projectedCash,
      'currentMonth': DateFormat('MMMM yyyy').format(now),
    };
  }

  Future<List<Map<String, dynamic>>> _getMonthlyData() async {
    final db = await DatabaseHelper.instance.database;
    final monthlyData = <Map<String, dynamic>>[];

    // Get data for last 6 months
    for (int i = 5; i >= 0; i--) {
      final monthDate = DateTime.now().subtract(Duration(days: 30 * i));
      final monthStart = DateTime(monthDate.year, monthDate.month, 1);
      final monthEnd = DateTime(
        monthDate.year,
        monthDate.month + 1,
        0,
      ).add(const Duration(hours: 23));

      final result = await db.rawQuery(
        '''
        SELECT 
          SUM(CASE WHEN type = "income" THEN amount ELSE 0 END) as income,
          SUM(CASE WHEN type = "expense" THEN amount ELSE 0 END) as expense
        FROM transactions 
        WHERE date BETWEEN ? AND ?
        ''',
        [monthStart.toIso8601String(), monthEnd.toIso8601String()],
      );

      final income = (result.first['income'] as num?)?.toDouble() ?? 0.0;
      final expense = (result.first['expense'] as num?)?.toDouble() ?? 0.0;

      monthlyData.add({
        'month': DateFormat('MMM').format(monthDate),
        'income': income,
        'expense': expense,
        'net': income - expense,
      });
    }

    return monthlyData;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cash Flow'), elevation: 1),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _cashFlowData,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final data = snapshot.data!;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Current Month Summary
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Theme.of(context).colorScheme.primary,
                      Theme.of(
                        context,
                      ).colorScheme.primary.withValues(alpha: 0.7),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      data['currentMonth'],
                      style: Theme.of(
                        context,
                      ).textTheme.titleMedium?.copyWith(color: Colors.white70),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _buildCashFlowSubCard(
                          'Income',
                          '${CurrencyHelper.symbol}${(data['income'] as double).toStringAsFixed(0)}',
                          Colors.white,
                          Colors.white30,
                        ),
                        _buildCashFlowSubCard(
                          'Expense',
                          '${CurrencyHelper.symbol}${(data['expense'] as double).toStringAsFixed(0)}',
                          Colors.white,
                          Colors.white30,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Divider(color: Colors.white30),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Net Cash',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${CurrencyHelper.symbol}${(data['netCash'] as double).toStringAsFixed(0)}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              'Projected Position',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${CurrencyHelper.symbol}${(data['projectedCash'] as double).toStringAsFixed(0)}',
                              style: TextStyle(
                                color: (data['projectedCash'] as double) > 0
                                    ? Colors.white
                                    : Colors.red[200],
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              // Cash Flow Chart
              Text(
                'Monthly Trend (Last 6 Months)',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 16),
              FutureBuilder<List<Map<String, dynamic>>>(
                future: _monthlyData,
                builder: (context, chartSnapshot) {
                  if (!chartSnapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final monthlyData = chartSnapshot.data!;

                  // Get max value for chart
                  final maxIncome = monthlyData.fold<double>(
                    0,
                    (max, m) => m['income'] > max ? m['income'] : max,
                  );
                  final maxExpense = monthlyData.fold<double>(
                    0,
                    (max, m) => m['expense'] > max ? m['expense'] : max,
                  );
                  final maxValue =
                      (maxIncome > maxExpense ? maxIncome : maxExpense) *
                      1.2; // 20% buffer

                  return SizedBox(
                    height: 250,
                    child: BarChart(
                      BarChartData(
                        alignment: BarChartAlignment.spaceEvenly,
                        maxY: maxValue,
                        borderData: FlBorderData(show: false),
                        gridData: const FlGridData(show: false),
                        titlesData: FlTitlesData(
                          rightTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          topTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              getTitlesWidget: (value, meta) {
                                final index = value.toInt();
                                if (index >= 0 && index < monthlyData.length) {
                                  return Text(
                                    monthlyData[index]['month'],
                                    style: const TextStyle(fontSize: 10),
                                  );
                                }
                                return const Text('');
                              },
                            ),
                          ),
                          leftTitles: const AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 40,
                            ),
                          ),
                        ),
                        barGroups: List.generate(monthlyData.length, (index) {
                          final month = monthlyData[index];
                          return BarChartGroupData(
                            x: index,
                            barRods: [
                              BarChartRodData(
                                toY: month['income'] as double,
                                color: Colors.green,
                                width: 6,
                              ),
                              BarChartRodData(
                                toY: month['expense'] as double,
                                color: Colors.red,
                                width: 6,
                              ),
                            ],
                          );
                        }),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 24),
              // Legend
              Row(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: Colors.green,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text('Income'),
                  const SizedBox(width: 24),
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: Colors.red,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text('Expense'),
                ],
              ),
              const SizedBox(height: 24),
              // Upcoming Bills
              Text(
                'Upcoming Bills',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.orange[50],
                  border: Border.all(color: Colors.orange[200]!),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Total Upcoming Bills',
                      style: TextStyle(color: Colors.grey[600], fontSize: 12),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${CurrencyHelper.symbol}${(data['upcomingBills'] as double).toStringAsFixed(0)}',
                      style: TextStyle(
                        color: Colors.orange[900],
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              // Cash Flow Tips
              Card(
                elevation: 0,
                color: Theme.of(
                  context,
                ).colorScheme.primary.withValues(alpha: 0.1),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '💡 Tips',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '• Monitor your monthly income vs expenses\n• Plan for upcoming bills in advance\n• Build an emergency fund\n• Track seasonal spending patterns',
                        style: TextStyle(color: Colors.grey[700], fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildCashFlowSubCard(
    String label,
    String value,
    Color textColor,
    Color bgColor,
  ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(color: textColor, fontSize: 12)),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                color: textColor,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
