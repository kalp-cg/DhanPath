import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/transaction_model.dart';
import '../providers/transaction_provider.dart';
import '../services/database_helper.dart';
import '../services/user_preferences_service.dart';
import '../theme/app_theme.dart';

class AddTransactionScreen extends StatefulWidget {
  final String? prefilledDescription;

  const AddTransactionScreen({super.key, this.prefilledDescription});

  @override
  State<AddTransactionScreen> createState() => _AddTransactionScreenState();
}

class _AddTransactionScreenState extends State<AddTransactionScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _merchantController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _amountFocus = FocusNode();

  TransactionType _selectedType = TransactionType.expense;
  String _selectedCategory = 'Uncategorized';
  DateTime _selectedDate = DateTime.now();

  @override
  void initState() {
    super.initState();
    if (widget.prefilledDescription != null &&
        widget.prefilledDescription!.isNotEmpty) {
      _descriptionController.text = widget.prefilledDescription!;
    }
    // Auto-focus amount field
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _amountFocus.requestFocus();
    });
  }

  final List<String> _categories = [
    'Uncategorized',
    'Food & Dining',
    'Transportation',
    'Shopping',
    'Entertainment',
    'Utilities',
    'Healthcare',
    'Education',
    'Fitness',
    'Banking',
    'Groceries',
    'Rent',
    'Salary',
    'Investment',
    'Transfer',
  ];

  // Type metadata
  static const _typeData = <TransactionType, ({String label, IconData icon})>{
    TransactionType.expense: (
      label: 'Expense',
      icon: Icons.arrow_upward_rounded,
    ),
    TransactionType.income: (
      label: 'Income',
      icon: Icons.arrow_downward_rounded,
    ),
    TransactionType.credit: (label: 'Credit', icon: Icons.credit_card_rounded),
    TransactionType.transfer: (
      label: 'Transfer',
      icon: Icons.swap_horiz_rounded,
    ),
    TransactionType.investment: (
      label: 'Invest',
      icon: Icons.show_chart_rounded,
    ),
  };

  Color _typeColor(ColorScheme cs, TransactionType type) {
    switch (type) {
      case TransactionType.income:
        return cs.income;
      case TransactionType.expense:
        return cs.expense;
      case TransactionType.credit:
        return cs.credit;
      case TransactionType.transfer:
        return cs.transfer;
      case TransactionType.investment:
        return cs.investment;
      default:
        return cs.outline;
    }
  }

  Future<void> _saveTransaction() async {
    if (!_formKey.currentState!.validate()) return;

    final uniqueSmsBody =
        'Manually added transaction at ${DateTime.now().toIso8601String()}';

    final transaction = Transaction(
      amount: double.parse(_amountController.text),
      merchantName: _merchantController.text,
      category: _selectedCategory,
      type: _selectedType,
      date: _selectedDate,
      description: _descriptionController.text.isEmpty
          ? null
          : _descriptionController.text,
      smsBody: uniqueSmsBody,
    );

    await DatabaseHelper.instance.create(transaction);

    if (mounted) {
      Provider.of<TransactionProvider>(
        context,
        listen: false,
      ).loadTransactions();
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Transaction added'),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          ),
        ),
      );
    }
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (date != null) {
      setState(() => _selectedDate = date);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Add Transaction'),
        actions: [
          FilledButton.icon(
            onPressed: _saveTransaction,
            icon: const Icon(Icons.check_rounded, size: 18),
            label: const Text('Save'),
            style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
          ),
          const SizedBox(width: AppTheme.spacingMd),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppTheme.spacingMd),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Transaction Type Chips ──
              SizedBox(
                height: 42,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _typeData.length,
                  separatorBuilder: (_, __) =>
                      const SizedBox(width: AppTheme.spacingSm),
                  itemBuilder: (context, index) {
                    final type = _typeData.keys.elementAt(index);
                    final data = _typeData[type]!;
                    final isSelected = _selectedType == type;
                    final color = _typeColor(cs, type);

                    return FilterChip(
                      selected: isSelected,
                      label: Text(data.label),
                      avatar: Icon(data.icon, size: 18),
                      selectedColor: color.withOpacity(0.2),
                      checkmarkColor: color,
                      labelStyle: TextStyle(
                        color: isSelected ? color : cs.onSurfaceVariant,
                        fontWeight: isSelected
                            ? FontWeight.w600
                            : FontWeight.normal,
                      ),
                      side: isSelected
                          ? BorderSide(color: color.withOpacity(0.5))
                          : BorderSide(color: cs.outlineVariant),
                      onSelected: (_) => setState(() => _selectedType = type),
                    );
                  },
                ),
              ),

              const SizedBox(height: AppTheme.spacingXl),

              // ── Amount Hero Field ──
              Center(
                child: Column(
                  children: [
                    Text(
                      _typeData[_selectedType]!.label,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: _typeColor(cs, _selectedType),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: AppTheme.spacingSm),
                    IntrinsicWidth(
                      child: TextFormField(
                        controller: _amountController,
                        focusNode: _amountFocus,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                            RegExp(r'^\d*\.?\d{0,2}'),
                          ),
                        ],
                        textAlign: TextAlign.center,
                        style: theme.textTheme.displaySmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: _typeColor(cs, _selectedType),
                        ),
                        decoration: InputDecoration(
                          prefixText: '${CurrencyHelper.symbol} ',
                          prefixStyle: theme.textTheme.displaySmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: _typeColor(cs, _selectedType),
                          ),
                          hintText: '0.00',
                          hintStyle: theme.textTheme.displaySmall?.copyWith(
                            color: cs.outlineVariant,
                          ),
                          border: InputBorder.none,
                          constraints: const BoxConstraints(minWidth: 120),
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return 'Enter amount';
                          }
                          if (double.tryParse(value) == null ||
                              double.parse(value) <= 0) {
                            return 'Enter valid amount';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: AppTheme.spacingSm),

              // ── Quick Amount Row ──
              Center(
                child: Wrap(
                  spacing: AppTheme.spacingSm,
                  children: [100, 200, 500, 1000, 2000, 5000].map((amount) {
                    return ActionChip(
                      label: Text(
                        amount >= 1000
                            ? '${CurrencyHelper.symbol}${(amount / 1000).toStringAsFixed(0)}K'
                            : '${CurrencyHelper.symbol}$amount',
                      ),
                      labelStyle: theme.textTheme.labelMedium,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppTheme.radiusXl),
                      ),
                      onPressed: () {
                        _amountController.text = amount.toString();
                      },
                    );
                  }).toList(),
                ),
              ),

              const SizedBox(height: AppTheme.spacingLg),
              Divider(color: cs.outlineVariant.withOpacity(0.5)),
              const SizedBox(height: AppTheme.spacingLg),

              // ── Form Fields ──
              _buildField(
                controller: _merchantController,
                label: 'Merchant / Description',
                hint: 'e.g., Swiggy, Uber, Grocery Store',
                icon: Icons.store_rounded,
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Enter merchant name';
                  }
                  return null;
                },
              ),

              const SizedBox(height: AppTheme.spacingMd),

              // Category
              DropdownButtonFormField<String>(
                value: _selectedCategory,
                decoration: InputDecoration(
                  labelText: 'Category',
                  prefixIcon: const Icon(Icons.category_rounded),
                  filled: true,
                  fillColor: cs.surfaceContainerHighest.withOpacity(0.4),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                    borderSide: BorderSide(color: cs.outlineVariant),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                    borderSide: BorderSide(color: cs.outlineVariant),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                    borderSide: BorderSide(color: cs.primary, width: 2),
                  ),
                ),
                items: _categories.map((cat) {
                  return DropdownMenuItem(value: cat, child: Text(cat));
                }).toList(),
                onChanged: (value) {
                  if (value != null) setState(() => _selectedCategory = value);
                },
              ),

              const SizedBox(height: AppTheme.spacingMd),

              // ── Date Row ──
              InkWell(
                onTap: _pickDate,
                borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: 'Date',
                    prefixIcon: const Icon(Icons.calendar_today_rounded),
                    suffixIcon: const Icon(
                      Icons.edit_calendar_rounded,
                      size: 20,
                    ),
                    filled: true,
                    fillColor: cs.surfaceContainerHighest.withOpacity(0.4),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                      borderSide: BorderSide(color: cs.outlineVariant),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                      borderSide: BorderSide(color: cs.outlineVariant),
                    ),
                  ),
                  child: Text(
                    DateFormat('EEE, dd MMM yyyy').format(_selectedDate),
                    style: theme.textTheme.bodyLarge,
                  ),
                ),
              ),

              const SizedBox(height: AppTheme.spacingMd),

              // Notes
              _buildField(
                controller: _descriptionController,
                label: 'Notes (Optional)',
                hint: 'Add any additional details...',
                icon: Icons.notes_rounded,
                maxLines: 3,
              ),

              const SizedBox(height: AppTheme.spacingXxl),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required String label,
    String? hint,
    required IconData icon,
    int maxLines = 1,
    String? Function(String?)? validator,
  }) {
    final cs = Theme.of(context).colorScheme;
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon),
        filled: true,
        fillColor: cs.surfaceContainerHighest.withOpacity(0.4),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          borderSide: BorderSide(color: cs.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          borderSide: BorderSide(color: cs.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          borderSide: BorderSide(color: cs.primary, width: 2),
        ),
      ),
      validator: validator,
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    _merchantController.dispose();
    _descriptionController.dispose();
    _amountFocus.dispose();
    super.dispose();
  }
}
