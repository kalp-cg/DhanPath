import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../providers/transaction_provider.dart';
import '../models/transaction_model.dart';

class AddTransactionScreen extends StatefulWidget {
  final String? prefilledDescription;
  final double? initialAmount;
  final String? initialMerchant;
  final String? initialCategory;

  const AddTransactionScreen({
    super.key,
    this.prefilledDescription,
    this.initialAmount,
    this.initialMerchant,
    this.initialCategory,
  });

  @override
  State<AddTransactionScreen> createState() => _AddTransactionScreenState();
}

class _AddTransactionScreenState extends State<AddTransactionScreen> {
  String _amountStr = '0';
  int _selectedMode = 0; // 0: UPI, 1: Cash, 2: Card
  String _selectedCategory = 'Food & Dining';

  final List<Map<String, dynamic>> _categories = [
    {'name': 'Food & Dining', 'icon': Icons.restaurant_rounded},
    {'name': 'Transportation', 'icon': Icons.local_gas_station_rounded},
    {'name': 'Groceries', 'icon': Icons.shopping_cart_rounded},
    {'name': 'Bills & Utilities', 'icon': Icons.receipt_long_rounded},
    {'name': 'Shopping', 'icon': Icons.shopping_bag_rounded},
    {'name': 'Others', 'icon': Icons.more_horiz_rounded},
  ];

  @override
  void initState() {
    super.initState();
    if (widget.initialAmount != null && widget.initialAmount! > 0) {
      _amountStr = widget.initialAmount!.toStringAsFixed(
        widget.initialAmount == widget.initialAmount!.roundToDouble() ? 0 : 2,
      );
    }
    if (widget.initialCategory != null && widget.initialCategory!.isNotEmpty) {
      _selectedCategory = widget.initialCategory!;
    }
  }

  void _onKeyPress(String key) {
    HapticFeedback.lightImpact();
    setState(() {
      if (key == 'backspace') {
        if (_amountStr.length > 1) {
          _amountStr = _amountStr.substring(0, _amountStr.length - 1);
        } else {
          _amountStr = '0';
        }
      } else if (key == '.') {
        if (!_amountStr.contains('.')) {
          _amountStr += '.';
        }
      } else {
        if (_amountStr == '0') {
          _amountStr = key;
        } else {
          if (_amountStr.length < 9) {
            _amountStr += key;
          }
        }
      }
    });
  }

  Future<void> _saveExpense() async {
    final amount = double.tryParse(_amountStr) ?? 0.0;
    if (amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid amount')),
      );
      return;
    }

    final modeName = _selectedMode == 0 ? 'UPI' : (_selectedMode == 1 ? 'Cash' : 'Card');
    final merchant = widget.initialMerchant ?? _selectedCategory;

    final newTxn = Transaction(
      amount: amount,
      date: DateTime.now(),
      type: TransactionType.expense,
      category: _selectedCategory,
      merchantName: merchant,
      bankName: modeName,
      smsBody: 'Manual: $modeName - $_selectedCategory',
    );

    await Provider.of<TransactionProvider>(context, listen: false).addTransaction(newTxn);

    if (mounted) {
      HapticFeedback.mediumImpact();
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    const canvasBg = Color(0xFFF5F2EB);
    const cardBg = Color(0xFFFBFAF6);
    const heroGreen = Color(0xFF14532D);
    const textDark = Color(0xFF1C1917);
    const textMuted = Color(0xFF66605B);
    const borderColor = Color(0xFFD9D3C5);

    return Scaffold(
      backgroundColor: canvasBg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ─── Top Bar: Add expense & Close ───
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Add expense',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: textDark,
                    ),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: const Text(
                      'Close',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: textDark,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // ─── Amount Display with Black Underline ───
              const Text(
                'AMOUNT',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: textMuted,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '₹$_amountStr',
                style: const TextStyle(
                  fontSize: 44,
                  fontWeight: FontWeight.w800,
                  color: textDark,
                  letterSpacing: -1.0,
                ),
              ),
              const SizedBox(height: 4),
              Container(height: 2.0, color: textDark),

              const SizedBox(height: 20),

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

              const SizedBox(height: 16),

              // ─── Category Grid (2x3) ───
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 1.35,
                ),
                itemCount: _categories.length,
                itemBuilder: (ctx, i) {
                  final cat = _categories[i];
                  final name = cat['name'] as String;
                  final icon = cat['icon'] as IconData;
                  final isSelected = _selectedCategory == name;

                  return GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _selectedCategory = name);
                    },
                    child: Container(
                      decoration: BoxDecoration(
                        color: isSelected ? heroGreen : cardBg,
                        border: Border.all(
                          color: isSelected ? heroGreen : borderColor,
                          width: 1.0,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            icon,
                            color: isSelected ? Colors.white : heroGreen,
                            size: 22,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            name,
                            maxLines: 2,
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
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

              const SizedBox(height: 16),

              // ─── Number Pad (4x3) ───
              Expanded(
                child: GridView.count(
                  crossAxisCount: 3,
                  mainAxisSpacing: 6,
                  crossAxisSpacing: 6,
                  childAspectRatio: 1.8,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _buildKeypadBtn('1'),
                    _buildKeypadBtn('2'),
                    _buildKeypadBtn('3'),
                    _buildKeypadBtn('4'),
                    _buildKeypadBtn('5'),
                    _buildKeypadBtn('6'),
                    _buildKeypadBtn('7'),
                    _buildKeypadBtn('8'),
                    _buildKeypadBtn('9'),
                    _buildKeypadBtn('.'),
                    _buildKeypadBtn('0'),
                    _buildBackspaceBtn(),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // ─── Save Expense Button ───
              GestureDetector(
                onTap: _saveExpense,
                child: Container(
                  height: 52,
                  color: heroGreen,
                  child: const Center(
                    child: Text(
                      'Save expense',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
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

  Widget _buildModeTab(String label, {required int index}) {
    final isSelected = _selectedMode == index;
    const heroGreen = Color(0xFF14532D);
    const cardBg = Color(0xFFFBFAF6);
    const textDark = Color(0xFF1C1917);

    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _selectedMode = index);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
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

  Widget _buildKeypadBtn(String digit) {
    const cardBg = Color(0xFFFBFAF6);
    const textDark = Color(0xFF1C1917);
    const borderColor = Color(0xFFD9D3C5);

    return GestureDetector(
      onTap: () => _onKeyPress(digit),
      child: Container(
        decoration: BoxDecoration(
          color: cardBg,
          border: Border.all(color: borderColor, width: 1.0),
        ),
        child: Center(
          child: Text(
            digit,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: textDark,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBackspaceBtn() {
    const cardBg = Color(0xFFFBFAF6);
    const textDark = Color(0xFF1C1917);
    const borderColor = Color(0xFFD9D3C5);

    return GestureDetector(
      onTap: () => _onKeyPress('backspace'),
      child: Container(
        decoration: BoxDecoration(
          color: cardBg,
          border: Border.all(color: borderColor, width: 1.0),
        ),
        child: const Center(
          child: Icon(Icons.backspace_outlined, size: 20, color: textDark),
        ),
      ),
    );
  }
}
