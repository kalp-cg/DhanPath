import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/database_helper.dart';
import '../services/user_preferences_service.dart';

class MerchantAnalyticsScreen extends StatefulWidget {
  const MerchantAnalyticsScreen({super.key});

  @override
  State<MerchantAnalyticsScreen> createState() =>
      _MerchantAnalyticsScreenState();
}

class _MerchantAnalyticsScreenState extends State<MerchantAnalyticsScreen> {
  late Future<List<Map<String, dynamic>>> _merchants;
  String _selectedPeriod = 'month';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  void _loadData() {
    setState(() {
      _merchants = _getMerchants();
    });
  }

  Future<List<Map<String, dynamic>>> _getMerchants() async {
    final db = await DatabaseHelper.instance.database;

    String dateFilter = '';
    switch (_selectedPeriod) {
      case 'week':
        dateFilter = "AND date >= date('now', '-7 days')";
        break;
      case 'month':
        dateFilter = "AND date >= date('now', '-30 days')";
        break;
      case 'year':
        dateFilter = "AND date >= date('now', '-365 days')";
        break;
      case 'all':
        dateFilter = '';
        break;
    }

    final results = await db.rawQuery('''
      SELECT 
        description as merchant,
        COUNT(*) as transaction_count,
        SUM(amount) as total_spent,
        AVG(amount) as avg_spent,
        MIN(date) as first_transaction,
        MAX(date) as last_transaction,
        category
      FROM transactions
      WHERE type = 'expense' 
      AND description IS NOT NULL 
      AND description != ''
      $dateFilter
      GROUP BY description
      ORDER BY total_spent DESC
      LIMIT 50
    ''');

    return results;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Merchant Analytics')),
      body: Column(
        children: [
          // Period selector
          Container(
            padding: const EdgeInsets.all(16),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'week', label: Text('Week')),
                ButtonSegment(value: 'month', label: Text('Month')),
                ButtonSegment(value: 'year', label: Text('Year')),
                ButtonSegment(value: 'all', label: Text('All')),
              ],
              selected: {_selectedPeriod},
              onSelectionChanged: (Set<String> selection) {
                setState(() {
                  _selectedPeriod = selection.first;
                  _loadData();
                });
              },
            ),
          ),
          // Merchant list
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _merchants,
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final merchants = snapshot.data!;

                if (merchants.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.store, size: 64, color: Colors.grey[400]),
                        const SizedBox(height: 16),
                        const Text('No merchant data available'),
                      ],
                    ),
                  );
                }

                final totalSpent = merchants.fold<double>(
                  0,
                  (sum, m) => sum + (m['total_spent'] as num).toDouble(),
                );

                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: merchants.length,
                  itemBuilder: (context, index) {
                    final merchant = merchants[index];
                    final spent = (merchant['total_spent'] as num).toDouble();
                    final percentage = (spent / totalSpent) * 100;
                    final count = merchant['transaction_count'] as int;
                    final avgSpent = (merchant['avg_spent'] as num).toDouble();

                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: ExpansionTile(
                        leading: CircleAvatar(
                          backgroundColor:
                              Colors.primaries[index % Colors.primaries.length],
                          child: Text(
                            merchant['merchant'].toString()[0].toUpperCase(),
                            style: const TextStyle(color: Colors.white),
                          ),
                        ),
                        title: Text(
                          merchant['merchant'],
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          '${CurrencyHelper.symbol}${spent.toStringAsFixed(0)} • $count transactions',
                        ),
                        trailing: Text(
                          '${percentage.toStringAsFixed(1)}%',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _buildDetailRow(
                                  'Total Spent',
                                  '${CurrencyHelper.symbol}${spent.toStringAsFixed(0)}',
                                ),
                                _buildDetailRow('Transactions', '$count times'),
                                _buildDetailRow(
                                  'Average',
                                  '${CurrencyHelper.symbol}${avgSpent.toStringAsFixed(0)} per transaction',
                                ),
                                _buildDetailRow(
                                  'Category',
                                  merchant['category'] ?? 'Unknown',
                                ),
                                _buildDetailRow(
                                  'First Transaction',
                                  DateFormat('MMM dd, yyyy').format(
                                    DateTime.parse(
                                      merchant['first_transaction'],
                                    ),
                                  ),
                                ),
                                _buildDetailRow(
                                  'Last Transaction',
                                  DateFormat('MMM dd, yyyy').format(
                                    DateTime.parse(
                                      merchant['last_transaction'],
                                    ),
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
          ),
        ],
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
