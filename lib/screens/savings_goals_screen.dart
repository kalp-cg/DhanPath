import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:fl_chart/fl_chart.dart';
import '../services/database_helper.dart';
import '../services/user_preferences_service.dart';

class SavingsGoalsScreen extends StatefulWidget {
  const SavingsGoalsScreen({super.key});

  @override
  State<SavingsGoalsScreen> createState() => _SavingsGoalsScreenState();
}

class _SavingsGoalsScreenState extends State<SavingsGoalsScreen> {
  late Future<List<Map<String, dynamic>>> _goals;
  late Future<Map<String, dynamic>> _goalStats;

  @override
  void initState() {
    super.initState();
    _goals = _getGoals();
    _goalStats = _getStats();
  }

  void _loadData() {
    setState(() {
      _goals = _getGoals();
      _goalStats = _getStats();
    });
  }

  Future<List<Map<String, dynamic>>> _getGoals() async {
    final db = await DatabaseHelper.instance.database;
    return await db.query('savings_goals', orderBy: 'target_date ASC');
  }

  Future<Map<String, dynamic>> _getStats() async {
    final db = await DatabaseHelper.instance.database;

    final result = await db.rawQuery(
      'SELECT COUNT(*) as count, SUM(target_amount) as total_target, SUM(current_amount) as total_saved FROM savings_goals',
    );

    final count = (result.first['count'] as int?) ?? 0;
    final totalTarget =
        (result.first['total_target'] as num?)?.toDouble() ?? 0.0;
    final totalSaved = (result.first['total_saved'] as num?)?.toDouble() ?? 0.0;

    return {
      'count': count,
      'totalTarget': totalTarget,
      'totalSaved': totalSaved,
      'totalProgress': totalTarget > 0 ? (totalSaved / totalTarget * 100) : 0.0,
    };
  }

  Future<void> _updateGoal(int goalId, double newAmount) async {
    final db = await DatabaseHelper.instance.database;
    await db.update(
      'savings_goals',
      {
        'current_amount': newAmount,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [goalId],
    );
    setState(() => _loadData());
  }

  Future<void> _deleteGoal(int goalId) async {
    final db = await DatabaseHelper.instance.database;
    await db.delete('savings_goals', where: 'id = ?', whereArgs: [goalId]);
    setState(() => _loadData());
  }

  Future<void> _showAddGoalDialog() async {
    final formKey = GlobalKey<FormState>();
    String goalName = '';
    double targetAmount = 0;
    DateTime targetDate = DateTime.now().add(const Duration(days: 365));

    await showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, dialogSetState) => AlertDialog(
          title: const Text('Add Savings Goal'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    decoration: const InputDecoration(
                      labelText: 'Goal Name',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) =>
                        value?.isEmpty ?? true ? 'Required' : null,
                    onSaved: (value) => goalName = value ?? '',
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    decoration: InputDecoration(
                      labelText: 'Target Amount',
                      border: OutlineInputBorder(),
                      prefixText: CurrencyHelper.symbol,
                    ),
                    keyboardType: TextInputType.number,
                    validator: (value) =>
                        value?.isEmpty ?? true ? 'Required' : null,
                    onSaved: (value) =>
                        targetAmount = double.tryParse(value ?? '0') ?? 0,
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: targetDate,
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now().add(
                          const Duration(days: 3650),
                        ),
                      );
                      if (picked != null) {
                        dialogSetState(() {
                          targetDate = picked;
                        });
                      }
                    },
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Target Date',
                        border: OutlineInputBorder(),
                        suffixIcon: Icon(Icons.calendar_today),
                      ),
                      child: Text(
                        DateFormat('MMM dd, yyyy').format(targetDate),
                      ),
                    ),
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

                  await db.insert('savings_goals', {
                    'goal_name': goalName,
                    'target_amount': targetAmount,
                    'current_amount': 0.0,
                    'target_date': targetDate.toIso8601String(),
                    'created_at': now,
                    'updated_at': now,
                  });

                  _loadData();
                  if (mounted) Navigator.pop(context);
                }
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Savings Goals'), elevation: 1),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _goalStats,
        builder: (context, statsSnapshot) {
          if (!statsSnapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final stats = statsSnapshot.data!;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Overall Progress Card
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
                      'Overall Progress',
                      style: Theme.of(
                        context,
                      ).textTheme.titleMedium?.copyWith(color: Colors.white),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${CurrencyHelper.symbol}${(stats['totalSaved'] as double).toStringAsFixed(0)}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'of ${CurrencyHelper.symbol}${(stats['totalTarget'] as double).toStringAsFixed(0)}',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '${(stats['totalProgress'] as double).toStringAsFixed(1)}%',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${stats['count']} goals',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: (stats['totalProgress'] as double) / 100,
                        minHeight: 8,
                        backgroundColor: Colors.white30,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              // Goals List
              FutureBuilder<List<Map<String, dynamic>>>(
                future: _goals,
                builder: (context, snapshot) {
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final goals = snapshot.data!;

                  if (goals.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.savings,
                              size: 64,
                              color: Colors.grey[300],
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'No savings goals yet',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Create a goal to start saving',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  return Column(
                    children: goals.map((goal) {
                      final targetAmount = goal['target_amount'] as double;
                      final currentAmount = goal['current_amount'] as double;
                      final progress = targetAmount > 0
                          ? (currentAmount / targetAmount)
                          : 0.0;
                      final daysLeft = DateTime.parse(
                        goal['target_date'],
                      ).difference(DateTime.now()).inDays;

                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        elevation: 1,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          goal['goal_name'] ?? 'Goal',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'Target: ${DateFormat('MMM yyyy').format(DateTime.parse(goal['target_date']))} • $daysLeft days left',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: Colors.grey[600],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.more_vert),
                                    onPressed: () => _showGoalOptions(goal),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    '${CurrencyHelper.symbol}${currentAmount.toStringAsFixed(0)}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                                  Text(
                                    '${CurrencyHelper.symbol}${targetAmount.toStringAsFixed(0)}',
                                    style: TextStyle(
                                      color: Colors.grey[600],
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: LinearProgressIndicator(
                                  value: progress,
                                  minHeight: 6,
                                  backgroundColor: Colors.grey[200],
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    progress >= 1.0
                                        ? Colors.green
                                        : Theme.of(context).colorScheme.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '${(progress * 100).toStringAsFixed(1)}% complete',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey[600],
                                ),
                              ),
                            ],
                          ),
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
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddGoalDialog,
        child: const Icon(Icons.add),
      ),
    );
  }

  void _showGoalOptions(Map<String, dynamic> goal) {
    final formKey = GlobalKey<FormState>();
    double newAmount = goal['current_amount'] as double;

    showModalBottomSheet(
      context: context,
      builder: (context) => SingleChildScrollView(
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom + 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Update Progress',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Form(
                  key: formKey,
                  child: TextFormField(
                    initialValue: newAmount.toStringAsFixed(0),
                    decoration: InputDecoration(
                      labelText: 'Current Amount',
                      border: OutlineInputBorder(),
                      prefixText: CurrencyHelper.symbol,
                    ),
                    keyboardType: TextInputType.number,
                    onSaved: (value) =>
                        newAmount = double.tryParse(value ?? '0') ?? 0,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          _deleteGoal(goal['id']);
                          Navigator.pop(context);
                        },
                        icon: const Icon(Icons.delete),
                        label: const Text('Delete'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          formKey.currentState!.save();
                          _updateGoal(goal['id'], newAmount);
                          Navigator.pop(context);
                        },
                        icon: const Icon(Icons.check),
                        label: const Text('Update'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}
