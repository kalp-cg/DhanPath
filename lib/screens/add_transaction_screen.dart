import '../utils/amount_expression.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/categories.dart';
import '../models/transaction_model.dart';
import '../providers/transaction_provider.dart';
import '../services/user_preferences_service.dart';
import '../utils/category_icons.dart';

class AddTransactionScreen extends StatefulWidget {
  final String? prefilledDescription;
  final double? initialAmount;
  final String? initialMerchant;
  final String? initialCategory;
  final TransactionType? initialType;
  final String? initialBank;

  const AddTransactionScreen({
    super.key,
    this.prefilledDescription,
    this.initialAmount,
    this.initialMerchant,
    this.initialCategory,
    this.initialType,
    this.initialBank,
  });

  @override
  State<AddTransactionScreen> createState() => _AddTransactionScreenState();
}

class _AddTransactionScreenState extends State<AddTransactionScreen> {
  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const saffronAccent = Color(0xFFD97706);
  static const borderColor = Color(0xFFD9D3C5);

  final TextEditingController _merchantController = TextEditingController();
  late final String? _initialNote;

  final AmountExpression _amount = AmountExpression();
  TransactionType _type = TransactionType.expense;
  int _selectedMode = 0; // 0: UPI, 1: Cash, 2: Card
  String _selectedCategory = 'Food & Dining';
  DateTime _selectedDate = DateTime.now();
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialAmount != null && widget.initialAmount! > 0) {
      _amount.text = widget.initialAmount!.toStringAsFixed(
        widget.initialAmount == widget.initialAmount!.roundToDouble() ? 0 : 2,
      );
    }
    if (widget.initialMerchant != null &&
        widget.initialMerchant!.trim().isNotEmpty) {
      _merchantController.text = widget.initialMerchant!.trim();
    }
    final note = widget.prefilledDescription?.trim();
    _initialNote = (note != null && note.isNotEmpty) ? note : null;

    if (widget.initialType != null) {
      _type = widget.initialType!;
    }
    if (widget.initialBank != null) {
      final b = widget.initialBank!.trim().toLowerCase();
      if (b.contains('cash')) {
        _selectedMode = 1;
      } else if (b.contains('card') || b.contains('credit')) {
        _selectedMode = 2;
      } else {
        _selectedMode = 0;
      }
    }
    if (widget.initialCategory != null &&
        widget.initialCategory!.trim().isNotEmpty) {
      final normalized = Categories.normalize(widget.initialCategory!);
      if (normalized == Categories.income) {
        _type = TransactionType.income;
      } else if (Categories.expense.contains(normalized)) {
        _selectedCategory = normalized;
      }
    }
  }

  @override
  void dispose() {
    _merchantController.dispose();
    super.dispose();
  }

  void _onKeyPress(String key) {
    if (_isSaving) return;
    HapticFeedback.lightImpact();
    setState(() => _amount.press(key));
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      builder: (context, child) => Theme(
        data: Theme.of(
          context,
        ).copyWith(colorScheme: const ColorScheme.light(primary: heroGreen)),
        child: child!,
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedDate = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _selectedDate.hour,
          _selectedDate.minute,
          _selectedDate.second,
        );
      });
    }
  }

  String _dateLabel() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final selectedDay = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
    );
    if (selectedDay == today) return 'Today';
    if (selectedDay == today.subtract(const Duration(days: 1))) {
      return 'Yesterday';
    }
    return DateFormat('d MMM').format(_selectedDate);
  }

  Future<void> _saveTransaction() async {
    if (_isSaving) return;
    final amount = _amount.evaluate() ?? 0.0;
    if (amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid amount')),
      );
      return;
    }
    // Show the computed total before saving, so the record matches the screen.
    if (_amount.hasOperator) {
      setState(() => _amount.text = _formatResult(amount));
    }

    final modeName = _selectedMode == 0
        ? 'UPI'
        : (_selectedMode == 1 ? 'Cash' : 'Card');
    final isIncome = _type == TransactionType.income;
    final category = isIncome ? Categories.income : _selectedCategory;
    final typedMerchant = _merchantController.text.trim();
    final merchant = typedMerchant.isNotEmpty
        ? typedMerchant
        : (isIncome ? 'Income' : category);

    setState(() => _isSaving = true);

    // Keep smsBody null for manual entries so repeated entries in the same
    // mode/category do not collide with the UNIQUE constraint on sms_body.
    final newTxn = Transaction(
      amount: amount,
      date: _selectedDate,
      type: _type,
      category: category,
      merchantName: merchant,
      bankName: modeName,
      description: _initialNote,
    );

    final provider = Provider.of<TransactionProvider>(context, listen: false);
    final saved = await provider.addTransaction(newTxn);

    if (!mounted) return;
    setState(() => _isSaving = false);

    if (saved) {
      HapticFeedback.mediumImpact();
      Navigator.pop(context, true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            provider.errorMessage ?? 'Could not save entry. Please try again.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isIncome = _type == TransactionType.income;
    final symbol = CurrencyHelper.symbol;

    return Scaffold(
      backgroundColor: canvasBg,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ─── Top Bar ───
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      isIncome ? 'Add income' : 'Add expense',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        color: textDark,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: _isSaving ? null : () => Navigator.pop(context),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                      child: Text(
                        'Close',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: textDark,
                        ),
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 10),

              // ─── Expense / Income Switcher ───
              Container(
                decoration: BoxDecoration(
                  border: Border.all(color: borderColor, width: 1.0),
                ),
                child: Row(
                  children: [
                    _buildTypeTab('Expense', TransactionType.expense),
                    _buildTypeTab('Income', TransactionType.income),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // ─── Amount Display + Date Chip ───
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const Flexible(
                    child: Text(
                      'AMOUNT',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: textMuted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: _isSaving ? null : _pickDate,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: cardBg,
                        border: Border.all(color: borderColor),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.calendar_today_outlined,
                            size: 13,
                            color: heroGreen,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            _dateLabel(),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: textDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '$symbol${_amount.text}',
                        style: TextStyle(
                          fontSize: 36,
                          fontWeight: FontWeight.w800,
                          color: isIncome ? heroGreen : textDark,
                          letterSpacing: -1.0,
                        ),
                      ),
                    ),
                  ),
                  // Live result of a calculation, beside the expression so
                  // the layout does not shift while typing.
                  if (_amount.hasOperator)
                    Padding(
                      padding: const EdgeInsets.only(left: 8, bottom: 6),
                      child: Text(
                        _amount.evaluate() == null
                            ? 'Can\'t ÷ 0'
                            : '= $symbol${_formatResult(_amount.evaluate()!)}',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: saffronAccent,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Container(height: 2.0, color: isIncome ? heroGreen : textDark),

              const SizedBox(height: 10),

              // ─── Payee / Item Field ───
              TextField(
                controller: _merchantController,
                textCapitalization: TextCapitalization.words,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: textDark,
                ),
                decoration: InputDecoration(
                  hintText: isIncome
                      ? 'From / source (e.g. Salary, Rahul)'
                      : 'Paid to / item (e.g. Chai, Auto, Swiggy)',
                  hintStyle: const TextStyle(color: textMuted, fontSize: 13.5),
                  filled: true,
                  fillColor: cardBg,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  border: const OutlineInputBorder(
                    borderRadius: BorderRadius.zero,
                    borderSide: BorderSide(color: borderColor),
                  ),
                  enabledBorder: const OutlineInputBorder(
                    borderRadius: BorderRadius.zero,
                    borderSide: BorderSide(color: borderColor),
                  ),
                  focusedBorder: const OutlineInputBorder(
                    borderRadius: BorderRadius.zero,
                    borderSide: BorderSide(color: heroGreen, width: 1.5),
                  ),
                ),
              ),

              if (_initialNote != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: cardBg,
                    border: Border.all(color: borderColor),
                  ),
                  child: Text(
                    'Note: $_initialNote',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: textMuted),
                  ),
                ),
              ],

              const SizedBox(height: 12),

              // ─── Payment Mode Selector (UPI / Cash / Card) ───
              Container(
                decoration: BoxDecoration(
                  border: Border.all(color: borderColor, width: 1.0),
                ),
                child: Row(
                  children: [
                    _buildModeTab('UPI', index: 0),
                    _buildModeTab('Cash', index: 1),
                    _buildModeTab('Card', index: 2),
                  ],
                ),
              ),

              if (!isIncome) ...[
                const SizedBox(height: 10),
                SizedBox(
                  height: 40,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: Categories.expense.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (ctx, i) {
                      final name = Categories.expense[i];
                      final icon = CategoryIcons.getIcon(name);
                      final isSelected = _selectedCategory == name;

                      return GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _selectedCategory = name);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected ? heroGreen : cardBg,
                            border: Border.all(
                              color: isSelected ? heroGreen : borderColor,
                              width: 1.0,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                icon,
                                color: isSelected ? Colors.white : heroGreen,
                                size: 16,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                name,
                                maxLines: 1,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: isSelected ? Colors.white : textDark,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],

              const SizedBox(height: 10),

              // ─── Number Pad with calculator operators (4x4) ───
              GridView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  mainAxisSpacing: 6,
                  crossAxisSpacing: 6,
                  // Bigger keys where the screen has room (most phones),
                  // compact on short screens and large text.
                  mainAxisExtent: switch (MediaQuery.sizeOf(context).height) {
                    >= 820 => 62,
                    >= 720 => 52,
                    _ => 44,
                  },
                ),
                children: [
                  _buildKeypadBtn('1'),
                  _buildKeypadBtn('2'),
                  _buildKeypadBtn('3'),
                  _buildKeypadBtn('÷', isOperator: true),
                  _buildKeypadBtn('4'),
                  _buildKeypadBtn('5'),
                  _buildKeypadBtn('6'),
                  _buildKeypadBtn('×', isOperator: true),
                  _buildKeypadBtn('7'),
                  _buildKeypadBtn('8'),
                  _buildKeypadBtn('9'),
                  _buildKeypadBtn('−', isOperator: true),
                  _buildKeypadBtn('.'),
                  _buildKeypadBtn('0'),
                  _buildBackspaceBtn(),
                  _buildKeypadBtn('+', isOperator: true),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 50,
                child: ElevatedButton(
                  onPressed: _isSaving ? null : _saveTransaction,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: heroGreen,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.zero,
                    ),
                  ),
                  child: _isSaving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          isIncome ? 'Save income' : 'Save expense',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTypeTab(String label, TransactionType type) {
    final isSelected = _type == type;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _type = type);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          color: isSelected ? heroGreen : cardBg,
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: isSelected ? Colors.white : textDark,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModeTab(String label, {required int index}) {
    final isSelected = _selectedMode == index;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _selectedMode = index);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          color: isSelected ? heroGreen : cardBg,
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: isSelected ? Colors.white : textDark,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildKeypadBtn(String digit, {bool isOperator = false}) {
    return Semantics(
      button: true,
      label: switch (digit) {
        '+' => 'plus',
        '−' => 'minus',
        '×' => 'times',
        '÷' => 'divide by',
        _ => digit,
      },
      excludeSemantics: true,
      child: Material(
        color: isOperator ? const Color(0xFFEFEADF) : cardBg,
        shape: const RoundedRectangleBorder(
          side: BorderSide(color: borderColor, width: 1.0),
        ),
        child: InkWell(
          onTap: () => _onKeyPress(digit),
          child: Center(
            child: Text(
              digit,
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w700,
                color: isOperator ? heroGreen : textDark,
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String _formatResult(double value) =>
      value.toStringAsFixed(value == value.roundToDouble() ? 0 : 2);

  Widget _buildBackspaceBtn() {
    return Semantics(
      button: true,
      label: 'Delete. Hold to clear',
      excludeSemantics: true,
      child: Material(
        color: cardBg,
        shape: const RoundedRectangleBorder(
          side: BorderSide(color: borderColor, width: 1.0),
        ),
        child: InkWell(
          onTap: () => _onKeyPress('backspace'),
          onLongPress: () => _onKeyPress('clear'),
          child: const Center(
            child: Icon(Icons.backspace_outlined, size: 20, color: textDark),
          ),
        ),
      ),
    );
  }
}
