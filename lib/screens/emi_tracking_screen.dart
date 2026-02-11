import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/emi_model.dart';
import '../services/database_helper.dart';
import '../services/user_preferences_service.dart';

class EmiTrackingScreen extends StatefulWidget {
  const EmiTrackingScreen({super.key});

  @override
  State<EmiTrackingScreen> createState() => _EmiTrackingScreenState();
}

class _EmiTrackingScreenState extends State<EmiTrackingScreen> {
  List<Emi> _emis = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadEmis();
  }

  Future<void> _loadEmis() async {
    setState(() => _isLoading = true);
    final results = await DatabaseHelper.instance.getAllEmis();
    setState(() {
      _emis = results.map((e) => Emi.fromMap(e)).toList();
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final totalEmi = _emis.fold<double>(0, (sum, e) => sum + e.emiAmount);
    final totalOutstanding = _emis.fold<double>(
      0,
      (sum, e) => sum + e.remainingPrincipal,
    );
    final totalInterestPaid = _emis.fold<double>(
      0,
      (sum, e) => sum + e.interestPaidSoFar,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('EMI Tracking'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: () => _showAddEmiDialog(),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _emis.isEmpty
          ? _buildEmptyState()
          : Column(
              children: [
                _buildSummaryCards(
                  totalEmi,
                  totalOutstanding,
                  totalInterestPaid,
                ),
                Expanded(child: _buildEmiList()),
              ],
            ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.account_balance, size: 80, color: Colors.grey[400]),
          const SizedBox(height: 16),
          Text(
            'No EMIs',
            style: TextStyle(fontSize: 20, color: Colors.grey[600]),
          ),
          const SizedBox(height: 8),
          Text(
            'Track your loans and EMI payments',
            style: TextStyle(color: Colors.grey[500]),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () => _showAddEmiDialog(),
            icon: const Icon(Icons.add),
            label: const Text('Add First EMI'),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCards(
    double totalEmi,
    double totalOutstanding,
    double totalInterestPaid,
  ) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(
            child: Card(
              color: Colors.red[50],
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text(
                      'Monthly EMI',
                      style: TextStyle(color: Colors.grey[700]),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${CurrencyHelper.symbol}${totalEmi.toStringAsFixed(0)}',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.red,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Card(
              color: Colors.orange[50],
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text(
                      'Outstanding',
                      style: TextStyle(color: Colors.grey[700]),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${CurrencyHelper.symbol}${(totalOutstanding / 100000).toStringAsFixed(1)}L',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.orange,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Card(
              color: Theme.of(
                context,
              ).colorScheme.primary.withValues(alpha: 0.1),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text(
                      'Interest Paid',
                      style: TextStyle(color: Colors.grey[700]),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${CurrencyHelper.symbol}${(totalInterestPaid / 1000).toStringAsFixed(0)}k',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmiList() {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: _emis.length,
      itemBuilder: (context, index) {
        final emi = _emis[index];
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            emi.lenderName,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            emi.type.toString().split('.').last,
                            style: TextStyle(
                              color: Colors.grey[600],
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${CurrencyHelper.symbol}${emi.emiAmount.toStringAsFixed(0)}/mo',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '${emi.interestRate}% • ${emi.remainingMonths}m left',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: emi.progressPercentage / 100,
                    minHeight: 20,
                    backgroundColor: Colors.grey[200],
                    valueColor: AlwaysStoppedAnimation<Color>(
                      emi.progressPercentage > 75
                          ? Colors.green
                          : Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${emi.paidMonths}/${emi.tenureMonths} months (${emi.progressPercentage.toStringAsFixed(0)}%)',
                      style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                    ),
                    Text(
                      '${CurrencyHelper.symbol}${(emi.remainingPrincipal / 1000).toStringAsFixed(0)}k remaining',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Interest Paid: ${CurrencyHelper.symbol}${(emi.interestPaidSoFar / 1000).toStringAsFixed(1)}k',
                      style: TextStyle(fontSize: 11, color: Colors.grey[600]),
                    ),
                    Text(
                      'Total Interest: ${CurrencyHelper.symbol}${(emi.totalInterest / 1000).toStringAsFixed(1)}k',
                      style: TextStyle(fontSize: 11, color: Colors.grey[600]),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton.icon(
                      onPressed: () => _markEmiPaid(emi),
                      icon: const Icon(Icons.check_circle, size: 18),
                      label: const Text('Mark Paid'),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () => _showEmiDetails(emi),
                      icon: const Icon(Icons.info, size: 18),
                      label: const Text('Details'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showAddEmiDialog() {
    // Similar to bills - show dialog to add EMI
    final lenderController = TextEditingController();
    final amountController = TextEditingController();
    final emiController = TextEditingController();
    final rateController = TextEditingController();
    final tenureController = TextEditingController();
    EmiType type = EmiType.homeLoan;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Add EMI'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: lenderController,
                  decoration: const InputDecoration(labelText: 'Lender Name'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<EmiType>(
                  value: type,
                  decoration: const InputDecoration(labelText: 'Loan Type'),
                  items: EmiType.values
                      .map(
                        (t) => DropdownMenuItem(
                          value: t,
                          child: Text(t.toString().split('.').last),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setDialogState(() => type = v!),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Principal Amount',
                    prefixText: CurrencyHelper.symbol,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: emiController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Monthly EMI',
                    prefixText: CurrencyHelper.symbol,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: rateController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Interest Rate',
                    suffixText: '%',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: tenureController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Tenure (months)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                if (lenderController.text.isEmpty) return;
                final now = DateTime.now();
                final emi = Emi(
                  lenderName: lenderController.text,
                  type: type,
                  principalAmount: double.tryParse(amountController.text) ?? 0,
                  emiAmount: double.tryParse(emiController.text) ?? 0,
                  interestRate: double.tryParse(rateController.text) ?? 0,
                  tenureMonths: int.tryParse(tenureController.text) ?? 0,
                  startDate: now,
                  createdAt: now,
                  updatedAt: now,
                );
                await DatabaseHelper.instance.insertEmi(emi.toMap());
                if (context.mounted) {
                  Navigator.pop(context);
                  _loadEmis();
                }
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
  }

  void _markEmiPaid(Emi emi) async {
    // Check if already completed
    if (emi.paidMonths >= emi.tenureMonths) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('EMI already completed!')));
      }
      return;
    }

    final newPaidMonths = emi.paidMonths + 1;
    final isCompleted = newPaidMonths >= emi.tenureMonths;

    // Calculate new outstanding - ensure it doesn't go negative
    final principalAmount = emi.principalAmount;
    final newOutstanding = isCompleted
        ? 0.0
        : principalAmount -
              (principalAmount / emi.tenureMonths) * newPaidMonths;

    final updated = emi.copyWith(
      paidMonths: newPaidMonths,
      currentOutstanding: newOutstanding,
      isActive: !isCompleted,
      updatedAt: DateTime.now(),
    );

    await DatabaseHelper.instance.updateEmi(emi.id!, updated.toMap());
    _loadEmis();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isCompleted
                ? '🎉 EMI Completed! All payments done.'
                : 'EMI marked as paid - ${newPaidMonths}/${emi.tenureMonths}',
          ),
        ),
      );
    }
  }

  void _showEmiDetails(Emi emi) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(emi.lenderName),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _DetailRow('Loan Type', emi.type.toString().split('.').last),
              _DetailRow(
                'Principal',
                '${CurrencyHelper.symbol}${emi.principalAmount.toStringAsFixed(0)}',
              ),
              _DetailRow(
                'Monthly EMI',
                '${CurrencyHelper.symbol}${emi.emiAmount.toStringAsFixed(0)}',
              ),
              _DetailRow('Interest Rate', '${emi.interestRate}%'),
              _DetailRow('Tenure', '${emi.tenureMonths} months'),
              _DetailRow('Paid', '${emi.paidMonths} months'),
              _DetailRow('Remaining', '${emi.remainingMonths} months'),
              _DetailRow(
                'Progress',
                '${emi.progressPercentage.toStringAsFixed(1)}%',
              ),
              _DetailRow(
                'Outstanding',
                '${CurrencyHelper.symbol}${emi.remainingPrincipal.toStringAsFixed(0)}',
              ),
              _DetailRow(
                'Interest Paid',
                '${CurrencyHelper.symbol}${emi.interestPaidSoFar.toStringAsFixed(0)}',
              ),
              _DetailRow(
                'Total Interest',
                '${CurrencyHelper.symbol}${emi.totalInterest.toStringAsFixed(0)}',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _DetailRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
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
