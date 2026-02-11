import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:fl_chart/fl_chart.dart';
import '../services/database_helper.dart';
import '../services/user_preferences_service.dart';

class SplitBillsScreen extends StatefulWidget {
  const SplitBillsScreen({super.key});

  @override
  State<SplitBillsScreen> createState() => _SplitBillsScreenState();
}

class _SplitBillsScreenState extends State<SplitBillsScreen> {
  late Future<List<Map<String, dynamic>>> _splitBills;
  late Future<Map<String, dynamic>> _splitStats;

  @override
  void initState() {
    super.initState();
    _splitBills = _getSplitBills();
    _splitStats = _getStats();
  }

  void _loadData() {
    setState(() {
      _splitBills = _getSplitBills();
      _splitStats = _getStats();
    });
  }

  Future<List<Map<String, dynamic>>> _getSplitBills() async {
    final db = await DatabaseHelper.instance.database;
    return await db.query('split_bills', orderBy: 'created_at DESC');
  }

  Future<Map<String, dynamic>> _getStats() async {
    final db = await DatabaseHelper.instance.database;

    final totalResult = await db.rawQuery(
      'SELECT COUNT(*) as count, SUM(total_amount) as total FROM split_bills',
    );
    final pendingResult = await db.query(
      'split_bills',
      where: 'status = ?',
      whereArgs: ['pending'],
    );
    final settledResult = await db.query(
      'split_bills',
      where: 'status = ?',
      whereArgs: ['settled'],
    );

    final count = (totalResult.first['count'] as int?) ?? 0;
    final total = (totalResult.first['total'] as num?)?.toDouble() ?? 0.0;
    final pending = pendingResult.length;
    final settled = settledResult.length;

    return {
      'total': total,
      'count': count,
      'pending': pending,
      'settled': settled,
    };
  }

  Future<void> _markAsSettled(int billId) async {
    final db = await DatabaseHelper.instance.database;
    await db.update(
      'split_bills',
      {'status': 'settled', 'updated_at': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: [billId],
    );
    // Mark all persons as paid
    await db.update(
      'split_persons',
      {'is_paid': 1, 'paid_date': DateTime.now().toIso8601String()},
      where: 'split_bill_id = ?',
      whereArgs: [billId],
    );
    setState(() => _loadData());
  }

  Future<List<Map<String, dynamic>>> _getSplitPersons(int billId) async {
    final db = await DatabaseHelper.instance.database;
    return await db.query(
      'split_persons',
      where: 'split_bill_id = ?',
      whereArgs: [billId],
      orderBy: 'person_name ASC',
    );
  }

  Future<void> _markPersonAsPaid(int personId, int billId) async {
    final db = await DatabaseHelper.instance.database;
    await db.update(
      'split_persons',
      {'is_paid': 1, 'paid_date': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: [personId],
    );

    // Check if all persons are paid, then settle the bill
    final persons = await _getSplitPersons(billId);
    final allPaid = persons.every((p) => p['is_paid'] == 1);
    if (allPaid) {
      await _markAsSettled(billId);
    }
    setState(() => _loadData());
  }

  Future<void> _deleteSplitBill(int billId) async {
    final db = await DatabaseHelper.instance.database;
    // Delete split persons first
    await db.delete(
      'split_persons',
      where: 'split_bill_id = ?',
      whereArgs: [billId],
    );
    // Delete split bill
    await db.delete('split_bills', where: 'id = ?', whereArgs: [billId]);
    setState(() => _loadData());
  }

  Future<void> _showAddSplitBillDialog() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => const _AddSplitBillDialog(),
    );

    if (result == true) {
      _loadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Split Bills'), elevation: 1),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _splitStats,
        builder: (context, statsSnapshot) {
          if (!statsSnapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final stats = statsSnapshot.data!;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Stats Cards
              Row(
                children: [
                  Expanded(
                    child: _buildStatCard(
                      'Total Bills',
                      '${stats['count']}',
                      '${CurrencyHelper.symbol}${(stats['total'] as double).toStringAsFixed(0)}',
                      Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildStatCard(
                      'Pending',
                      '${stats['pending']}',
                      'To Settle',
                      Colors.orange,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildStatCard(
                      'Settled',
                      '${stats['settled']}',
                      'Completed',
                      Colors.green,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              // Split Bills List
              FutureBuilder<List<Map<String, dynamic>>>(
                future: _splitBills,
                builder: (context, snapshot) {
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final bills = snapshot.data!;

                  if (bills.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.groups,
                              size: 64,
                              color: Colors.grey[300],
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'No split bills yet',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Add a bill or receive SMS to auto-detect',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  return Column(
                    children: bills.map((bill) {
                      final isPending = bill['status'] == 'pending';
                      return FutureBuilder<List<Map<String, dynamic>>>(
                        future: _getSplitPersons(bill['id']),
                        builder: (context, personSnapshot) {
                          final friendCount = personSnapshot.data?.length ?? 0;
                          final totalPeople = friendCount + 1; // +1 for me

                          return Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            elevation: 1,
                            child: ListTile(
                              leading: Container(
                                width: 50,
                                height: 50,
                                decoration: BoxDecoration(
                                  color: isPending
                                      ? Colors.orange[100]
                                      : Colors.green[100],
                                  borderRadius: BorderRadius.circular(25),
                                ),
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    Icon(
                                      Icons.people,
                                      color: isPending
                                          ? Colors.orange
                                          : Colors.green,
                                    ),
                                    if (friendCount > 0)
                                      Positioned(
                                        bottom: 2,
                                        right: 2,
                                        child: Container(
                                          padding: const EdgeInsets.all(2),
                                          decoration: BoxDecoration(
                                            color: isPending
                                                ? Colors.orange
                                                : Colors.green,
                                            shape: BoxShape.circle,
                                          ),
                                          child: Text(
                                            '$totalPeople',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 8,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              title: Text(
                                bill['bill_name'] ?? 'Split Bill',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              subtitle: Text(
                                'Split among $totalPeople • Paid by ${bill['is_paid_by_me'] == 1 ? 'ME' : 'FRIEND'}',
                              ),
                              trailing: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '${CurrencyHelper.symbol}${(bill['total_amount'] as num).toStringAsFixed(0)}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                                  Text(
                                    isPending ? 'Pending' : 'Settled',
                                    style: TextStyle(
                                      color: isPending
                                          ? Colors.orange
                                          : Colors.green,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                              onTap: () => _showBillDetails(bill),
                              onLongPress: () {
                                showModalBottomSheet(
                                  context: context,
                                  builder: (context) => Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (isPending)
                                        ListTile(
                                          leading: const Icon(Icons.check),
                                          title: const Text('Mark as Settled'),
                                          onTap: () {
                                            _markAsSettled(bill['id']);
                                            Navigator.pop(context);
                                          },
                                        ),
                                      ListTile(
                                        leading: const Icon(
                                          Icons.delete,
                                          color: Colors.red,
                                        ),
                                        title: const Text('Delete'),
                                        textColor: Colors.red,
                                        onTap: () {
                                          _deleteSplitBill(bill['id']);
                                          Navigator.pop(context);
                                        },
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          );
                        },
                      );
                    }).toList(),
                  );
                },
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddSplitBillDialog,
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildStatCard(
    String label,
    String value1,
    String value2,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey[600],
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            value1,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(value2, style: TextStyle(fontSize: 11, color: Colors.grey[700])),
        ],
      ),
    );
  }

  void _showBillDetails(Map<String, dynamic> bill) async {
    final persons = await _getSplitPersons(bill['id']);
    final totalPeople = persons.length + 1; // +1 for me
    final sharePerPerson = (bill['total_amount'] as num) / totalPeople;

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, dialogSetState) => AlertDialog(
          title: Text(bill['bill_name'] ?? 'Split Bill'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _detailRow(
                  'Total Amount',
                  '${CurrencyHelper.symbol}${(bill['total_amount'] as num).toStringAsFixed(0)}',
                ),
                _detailRow(
                  'Status',
                  bill['status']?.toString().toUpperCase() ?? '-',
                ),
                _detailRow(
                  'Paid By',
                  bill['is_paid_by_me'] == 1 ? 'ME' : 'FRIEND',
                ),
                _detailRow(
                  'Date',
                  DateFormat(
                    'MMM dd, yyyy',
                  ).format(DateTime.parse(bill['created_at'])),
                ),
                const SizedBox(height: 16),
                const Divider(),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Split Among:',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text(
                      '$totalPeople people',
                      style: TextStyle(color: Colors.grey[600], fontSize: 12),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // My share
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Theme.of(
                        context,
                      ).colorScheme.primary.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      const CircleAvatar(
                        radius: 16,
                        child: Icon(Icons.person, size: 16),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Me',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            Text(
                              'Share: ${CurrencyHelper.symbol}${sharePerPerson.toStringAsFixed(0)}',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      Chip(
                        label: const Text(
                          'You',
                          style: TextStyle(fontSize: 10),
                        ),
                        backgroundColor: Theme.of(context).colorScheme.primary,
                        labelStyle: const TextStyle(color: Colors.white),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                // Friends list
                ...persons.map((person) {
                  final isPaid = person['is_paid'] == 1;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isPaid
                          ? Colors.green.withOpacity(0.1)
                          : Colors.orange.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isPaid
                            ? Colors.green.withOpacity(0.3)
                            : Colors.orange.withOpacity(0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 16,
                          backgroundColor: isPaid
                              ? Colors.green
                              : Colors.orange,
                          child: Icon(
                            isPaid ? Icons.check : Icons.person,
                            size: 16,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                person['person_name'] ?? 'Unknown',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                'Share: ${CurrencyHelper.symbol}${(person['share_amount'] as num).toStringAsFixed(0)}',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        if (!isPaid && bill['status'] == 'pending')
                          TextButton(
                            onPressed: () async {
                              await _markPersonAsPaid(person['id'], bill['id']);
                              if (mounted) {
                                Navigator.pop(context);
                                _showBillDetails(bill);
                              }
                            },
                            child: const Text('Mark Paid'),
                          )
                        else if (isPaid)
                          Chip(
                            label: const Text(
                              'Paid',
                              style: TextStyle(fontSize: 10),
                            ),
                            backgroundColor: Colors.green,
                            labelStyle: const TextStyle(color: Colors.white),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                      ],
                    ),
                  );
                }).toList(),
              ],
            ),
          ),
          actions: [
            if (bill['status'] == 'pending')
              TextButton.icon(
                onPressed: () async {
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('Close Bill?'),
                      content: const Text(
                        'This will mark the bill as settled and all friends as paid. Continue?',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text('Cancel'),
                        ),
                        ElevatedButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('Close Bill'),
                        ),
                      ],
                    ),
                  );

                  if (confirm == true) {
                    await _markAsSettled(bill['id']);
                    if (mounted) Navigator.pop(context);
                  }
                },
                icon: const Icon(Icons.check_circle),
                label: const Text('Close Bill'),
                style: TextButton.styleFrom(foregroundColor: Colors.green),
              ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.grey)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

class _AddSplitBillDialog extends StatefulWidget {
  const _AddSplitBillDialog();

  @override
  State<_AddSplitBillDialog> createState() => _AddSplitBillDialogState();
}

class _AddSplitBillDialogState extends State<_AddSplitBillDialog> {
  final _formKey = GlobalKey<FormState>();
  String billName = '';
  double totalAmount = 0;
  String paidBy = 'me';
  List<Map<String, dynamic>> friends = [];

  @override
  void initState() {
    super.initState();
    // Initialize with 1 friend
    friends.add({'name': '', 'controller': TextEditingController()});
  }

  @override
  void dispose() {
    for (var friend in friends) {
      if (friend['controller'] is TextEditingController) {
        (friend['controller'] as TextEditingController).dispose();
      }
    }
    super.dispose();
  }

  void _addFriend() {
    setState(() {
      friends.add({'name': '', 'controller': TextEditingController()});
    });
  }

  void _removeFriend(int index) {
    if (friends.length > 1) {
      final controller = friends[index]['controller'] as TextEditingController;
      // We can dispose this controller immediately as it's removed from UI
      controller.dispose();
      setState(() {
        friends.removeAt(index);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add Split Bill'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                decoration: const InputDecoration(
                  labelText: 'Bill Name (e.g., Lunch, Movie)',
                  border: OutlineInputBorder(),
                ),
                validator: (value) =>
                    value?.isEmpty ?? true ? 'Required' : null,
                onSaved: (value) => billName = value ?? '',
              ),
              const SizedBox(height: 12),
              TextFormField(
                decoration: InputDecoration(
                  labelText: 'Total Amount',
                  border: OutlineInputBorder(),
                  prefixText: CurrencyHelper.symbol,
                ),
                keyboardType: TextInputType.number,
                validator: (value) =>
                    value?.isEmpty ?? true ? 'Required' : null,
                onSaved: (value) =>
                    totalAmount = double.tryParse(value ?? '0') ?? 0,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: paidBy,
                decoration: const InputDecoration(
                  labelText: 'Paid By',
                  border: OutlineInputBorder(),
                ),
                items: [
                  const DropdownMenuItem(value: 'me', child: Text('Me')),
                  const DropdownMenuItem(
                    value: 'friend',
                    child: Text('Friend'),
                  ),
                ],
                onChanged: (value) => paidBy = value ?? 'me',
              ),
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Friends to Split With:',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    '${friends.length} ${friends.length == 1 ? 'friend' : 'friends'}',
                    style: TextStyle(color: Colors.grey[600]),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ...List.generate(friends.length, (index) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller:
                              friends[index]['controller']
                                  as TextEditingController,
                          decoration: InputDecoration(
                            labelText: 'Friend ${index + 1} Name',
                            border: const OutlineInputBorder(),
                            prefixIcon: const Icon(Icons.person),
                          ),
                          validator: (value) =>
                              value?.isEmpty ?? true ? 'Required' : null,
                          onChanged: (value) => friends[index]['name'] = value,
                        ),
                      ),
                      if (friends.length > 1)
                        IconButton(
                          icon: const Icon(
                            Icons.remove_circle,
                            color: Colors.red,
                          ),
                          onPressed: () => _removeFriend(index),
                        ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _addFriend,
                icon: const Icon(Icons.add),
                label: const Text('Add Another Friend'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.pop(context, false);
          },
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () async {
            if (_formKey.currentState!.validate()) {
              _formKey.currentState!.save();

              final db = await DatabaseHelper.instance.database;
              final now = DateTime.now().toIso8601String();

              // Calculate share per person (including me)
              final totalPeople = friends.length + 1; // +1 for me
              final sharePerPerson = totalAmount / totalPeople;

              // Insert split bill
              final billId = await db.insert('split_bills', {
                'bill_name': billName,
                'total_amount': totalAmount,
                'transaction_id': 0,
                'bill_date': now,
                'is_paid_by_me': paidBy == 'me' ? 1 : 0,
                'status': 'pending',
                'created_at': now,
                'updated_at': now,
              });

              // Insert split persons for each friend
              for (var friend in friends) {
                await db.insert('split_persons', {
                  'split_bill_id': billId,
                  'person_name': friend['name'],
                  'share_amount': sharePerPerson,
                  'is_paid': 0,
                  'created_at': now,
                });
              }

              if (mounted) Navigator.pop(context, true);
            }
          },
          child: const Text('Create Split'),
        ),
      ],
    );
  }
}
