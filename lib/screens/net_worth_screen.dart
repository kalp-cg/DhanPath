import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:fl_chart/fl_chart.dart';
import '../services/database_helper.dart';
import '../services/user_preferences_service.dart';

class NetWorthScreen extends StatefulWidget {
  const NetWorthScreen({super.key});

  @override
  State<NetWorthScreen> createState() => _NetWorthScreenState();
}

class _NetWorthScreenState extends State<NetWorthScreen> {
  late Future<Map<String, dynamic>> _netWorthData;
  late Future<List<Map<String, dynamic>>> _assets;
  late Future<List<Map<String, dynamic>>> _liabilities;

  @override
  void initState() {
    super.initState();
    _netWorthData = _getNetWorth();
    _assets = _getAssets();
    _liabilities = _getLiabilities();
  }

  void _loadData() {
    setState(() {
      _netWorthData = _getNetWorth();
      _assets = _getAssets();
      _liabilities = _getLiabilities();
    });
  }

  Future<Map<String, dynamic>> _getNetWorth() async {
    final db = await DatabaseHelper.instance.database;

    final assetsResult = await db.rawQuery(
      'SELECT COUNT(*) as count, SUM(amount) as total FROM assets WHERE status = "active"',
    );
    final liabilitiesResult = await db.rawQuery(
      'SELECT COUNT(*) as count, SUM(amount) as total FROM liabilities WHERE status = "active"',
    );

    final totalAssets =
        (assetsResult.first['total'] as num?)?.toDouble() ?? 0.0;
    final totalLiabilities =
        (liabilitiesResult.first['total'] as num?)?.toDouble() ?? 0.0;
    final netWorth = totalAssets - totalLiabilities;

    return {
      'assets': totalAssets,
      'liabilities': totalLiabilities,
      'netWorth': netWorth,
      'assetsCount': (assetsResult.first['count'] as int?) ?? 0,
      'liabilitiesCount': (liabilitiesResult.first['count'] as int?) ?? 0,
    };
  }

  Future<List<Map<String, dynamic>>> _getAssets() async {
    final db = await DatabaseHelper.instance.database;
    return await db.query(
      'assets',
      where: 'status = ?',
      whereArgs: ['active'],
      orderBy: 'amount DESC',
    );
  }

  Future<List<Map<String, dynamic>>> _getLiabilities() async {
    final db = await DatabaseHelper.instance.database;
    return await db.query(
      'liabilities',
      where: 'status = ?',
      whereArgs: ['active'],
      orderBy: 'amount DESC',
    );
  }

  Future<void> _deleteAsset(int assetId) async {
    final db = await DatabaseHelper.instance.database;
    await db.delete('assets', where: 'id = ?', whereArgs: [assetId]);
    setState(() => _loadData());
  }

  Future<void> _deleteLiability(int liabilityId) async {
    final db = await DatabaseHelper.instance.database;
    await db.delete('liabilities', where: 'id = ?', whereArgs: [liabilityId]);
    setState(() => _loadData());
  }

  Future<void> _showAddAssetDialog() async {
    final formKey = GlobalKey<FormState>();
    String assetType = 'Bank Account';
    double amount = 0;
    String description = '';

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add Asset'),
        content: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: assetType,
                  decoration: const InputDecoration(
                    labelText: 'Asset Type',
                    border: OutlineInputBorder(),
                  ),
                  items:
                      [
                            'Bank Account',
                            'Savings',
                            'Investment',
                            'Property',
                            'Vehicle',
                            'Other',
                          ]
                          .map(
                            (type) => DropdownMenuItem(
                              value: type,
                              child: Text(type),
                            ),
                          )
                          .toList(),
                  onChanged: (value) => assetType = value ?? 'Bank Account',
                ),
                const SizedBox(height: 12),
                TextFormField(
                  decoration: InputDecoration(
                    labelText: 'Amount',
                    border: OutlineInputBorder(),
                    prefixText: CurrencyHelper.symbol,
                  ),
                  keyboardType: TextInputType.number,
                  validator: (value) =>
                      value?.isEmpty ?? true ? 'Required' : null,
                  onSaved: (value) =>
                      amount = double.tryParse(value ?? '0') ?? 0,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  decoration: const InputDecoration(
                    labelText: 'Description (Optional)',
                    border: OutlineInputBorder(),
                  ),
                  onSaved: (value) => description = value ?? '',
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (formKey.currentState!.validate()) {
                formKey.currentState!.save();

                final db = await DatabaseHelper.instance.database;
                final now = DateTime.now().toIso8601String();

                await db.insert('assets', {
                  'asset_type': assetType,
                  'amount': amount,
                  'description': description,
                  'status': 'active',
                  'created_at': now,
                  'updated_at': now,
                });

                // Create net worth snapshot
                await _createNetWorthSnapshot();
                setState(() => _loadData());
                if (mounted) Navigator.pop(context);
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  Future<void> _showAddLiabilityDialog() async {
    final formKey = GlobalKey<FormState>();
    String liabilityType = 'Loan';
    double amount = 0;
    String description = '';

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add Liability'),
        content: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: liabilityType,
                  decoration: const InputDecoration(
                    labelText: 'Liability Type',
                    border: OutlineInputBorder(),
                  ),
                  items: ['Loan', 'Debt', 'Credit Card', 'Mortgage', 'Other']
                      .map(
                        (type) =>
                            DropdownMenuItem(value: type, child: Text(type)),
                      )
                      .toList(),
                  onChanged: (value) => liabilityType = value ?? 'Loan',
                ),
                const SizedBox(height: 12),
                TextFormField(
                  decoration: InputDecoration(
                    labelText: 'Amount',
                    border: OutlineInputBorder(),
                    prefixText: CurrencyHelper.symbol,
                  ),
                  keyboardType: TextInputType.number,
                  validator: (value) =>
                      value?.isEmpty ?? true ? 'Required' : null,
                  onSaved: (value) =>
                      amount = double.tryParse(value ?? '0') ?? 0,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  decoration: const InputDecoration(
                    labelText: 'Description (Optional)',
                    border: OutlineInputBorder(),
                  ),
                  onSaved: (value) => description = value ?? '',
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (formKey.currentState!.validate()) {
                formKey.currentState!.save();

                final db = await DatabaseHelper.instance.database;
                final now = DateTime.now().toIso8601String();

                await db.insert('liabilities', {
                  'liability_type': liabilityType,
                  'amount': amount,
                  'description': description,
                  'status': 'active',
                  'created_at': now,
                  'updated_at': now,
                });

                // Create net worth snapshot
                await _createNetWorthSnapshot();
                setState(() => _loadData());
                if (mounted) Navigator.pop(context);
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  Future<void> _createNetWorthSnapshot() async {
    final db = await DatabaseHelper.instance.database;

    final assetsResult = await db.rawQuery(
      'SELECT SUM(amount) as total FROM assets WHERE status = "active"',
    );
    final liabilitiesResult = await db.rawQuery(
      'SELECT SUM(amount) as total FROM liabilities WHERE status = "active"',
    );

    final totalAssets =
        (assetsResult.first['total'] as num?)?.toDouble() ?? 0.0;
    final totalLiabilities =
        (liabilitiesResult.first['total'] as num?)?.toDouble() ?? 0.0;
    final netWorth = totalAssets - totalLiabilities;

    await db.insert('net_worth_snapshots', {
      'total_assets': totalAssets,
      'total_liabilities': totalLiabilities,
      'net_worth': netWorth,
      'snapshot_date': DateTime.now().toIso8601String(),
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Net Worth Tracker'), elevation: 1),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _netWorthData,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final data = snapshot.data!;
          final netWorth = data['netWorth'] as double;
          final totalAssets = data['assets'] as double;
          final totalLiabilities = data['liabilities'] as double;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Net Worth Card
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.green[600]!, Colors.green[400]!],
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Your Net Worth',
                      style: Theme.of(
                        context,
                      ).textTheme.titleMedium?.copyWith(color: Colors.white70),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${CurrencyHelper.symbol}${netWorth.toStringAsFixed(0)}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _buildNetWorthSubCard(
                          'Assets',
                          '${CurrencyHelper.symbol}${totalAssets.toStringAsFixed(0)}',
                          Colors.white,
                          Colors.white30,
                        ),
                        _buildNetWorthSubCard(
                          'Liabilities',
                          '${CurrencyHelper.symbol}${totalLiabilities.toStringAsFixed(0)}',
                          Colors.white,
                          Colors.white30,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              // Assets Section
              Text(
                'Assets (${data['assetsCount']})',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              FutureBuilder<List<Map<String, dynamic>>>(
                future: _assets,
                builder: (context, assetSnapshot) {
                  if (!assetSnapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final assets = assetSnapshot.data!;

                  if (assets.isEmpty) {
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'No assets added',
                          style: TextStyle(color: Colors.grey[600]),
                        ),
                      ),
                    );
                  }

                  return Column(
                    children: assets.map((asset) {
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        elevation: 1,
                        child: ListTile(
                          leading: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: Colors.green[100],
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              Icons.trending_up,
                              color: Colors.green[600],
                            ),
                          ),
                          title: Text(asset['asset_type'] ?? 'Asset'),
                          subtitle: asset['description'] != null
                              ? Text(asset['description'])
                              : null,
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '${CurrencyHelper.symbol}${(asset['amount'] as num).toStringAsFixed(0)}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                              Text(
                                DateFormat(
                                  'MMM dd',
                                ).format(DateTime.parse(asset['created_at'])),
                                style: const TextStyle(fontSize: 11),
                              ),
                            ],
                          ),
                          onLongPress: () => _deleteAsset(asset['id']),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
              const SizedBox(height: 24),
              // Liabilities Section
              Text(
                'Liabilities (${data['liabilitiesCount']})',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              FutureBuilder<List<Map<String, dynamic>>>(
                future: _liabilities,
                builder: (context, liabilitySnapshot) {
                  if (!liabilitySnapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final liabilities = liabilitySnapshot.data!;

                  if (liabilities.isEmpty) {
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'No liabilities added',
                          style: TextStyle(color: Colors.grey[600]),
                        ),
                      ),
                    );
                  }

                  return Column(
                    children: liabilities.map((liability) {
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        elevation: 1,
                        child: ListTile(
                          leading: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: Colors.red[100],
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              Icons.trending_down,
                              color: Colors.red[600],
                            ),
                          ),
                          title: Text(
                            liability['liability_type'] ?? 'Liability',
                          ),
                          subtitle: liability['description'] != null
                              ? Text(liability['description'])
                              : null,
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '${CurrencyHelper.symbol}${(liability['amount'] as num).toStringAsFixed(0)}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                              Text(
                                DateFormat('MMM dd').format(
                                  DateTime.parse(liability['created_at']),
                                ),
                                style: const TextStyle(fontSize: 11),
                              ),
                            ],
                          ),
                          onLongPress: () => _deleteLiability(liability['id']),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ],
          );
        },
      ),
      floatingActionButton: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          FloatingActionButton(
            heroTag: 'asset',
            onPressed: _showAddAssetDialog,
            child: const Icon(Icons.trending_up),
          ),
          const SizedBox(height: 16),
          FloatingActionButton(
            heroTag: 'liability',
            onPressed: _showAddLiabilityDialog,
            child: const Icon(Icons.trending_down),
          ),
        ],
      ),
    );
  }

  Widget _buildNetWorthSubCard(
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
