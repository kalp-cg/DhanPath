import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/credit_card_model.dart';
import '../repositories/credit_card_repository.dart';

class AddCreditCardScreen extends StatefulWidget {
  final CreditCard? card;

  const AddCreditCardScreen({super.key, this.card});

  @override
  State<AddCreditCardScreen> createState() => _AddCreditCardScreenState();
}

class _AddCreditCardScreenState extends State<AddCreditCardScreen> {
  final _formKey = GlobalKey<FormState>();
  final CreditCardRepository _repository = CreditCardRepository();

  late TextEditingController _cardNameController;
  late TextEditingController _bankNameController;
  late TextEditingController _last4Controller;
  late TextEditingController _creditLimitController;
  late TextEditingController _currentBalanceController;
  late TextEditingController _rewardPointsController;

  String _selectedCardType = 'Visa';
  DateTime? _statementDate;
  DateTime? _dueDate;
  bool _isLoading = false;

  final List<String> _cardTypes = ['Visa', 'MasterCard', 'Amex', 'Rupay'];

  @override
  void initState() {
    super.initState();
    final card = widget.card;
    _cardNameController = TextEditingController(text: card?.cardName ?? '');
    _bankNameController = TextEditingController(text: card?.bankName ?? '');
    _last4Controller = TextEditingController(text: card?.last4Digits ?? '');
    _creditLimitController = TextEditingController(
      text: card?.creditLimit.toString() ?? '',
    );
    _currentBalanceController = TextEditingController(
      text: card?.currentBalance.toString() ?? '0',
    );
    _rewardPointsController = TextEditingController(
      text: card?.rewardPoints?.toString() ?? '0',
    );
    _selectedCardType = card?.cardType ?? 'Visa';
    _statementDate = card?.statementDate;
    _dueDate = card?.dueDate;
  }

  @override
  void dispose() {
    _cardNameController.dispose();
    _bankNameController.dispose();
    _last4Controller.dispose();
    _creditLimitController.dispose();
    _currentBalanceController.dispose();
    _rewardPointsController.dispose();
    super.dispose();
  }

  Future<void> _saveCard() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    final card = CreditCard(
      id: widget.card?.id,
      cardName: _cardNameController.text.trim(),
      bankName: _bankNameController.text.trim(),
      last4Digits: _last4Controller.text.trim(),
      cardType: _selectedCardType,
      creditLimit: double.parse(_creditLimitController.text),
      currentBalance: double.parse(_currentBalanceController.text),
      statementDate: _statementDate,
      dueDate: _dueDate,
      rewardPoints: double.tryParse(_rewardPointsController.text),
      createdAt: widget.card?.createdAt,
      updatedAt: DateTime.now(),
    );

    final result = widget.card == null
        ? await _repository.addCreditCard(card)
        : await _repository.updateCreditCard(card);

    setState(() => _isLoading = false);

    result.fold(
      (failure) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(failure.message)));
      },
      (_) {
        Navigator.pop(context, true);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.card == null ? 'Add Credit Card' : 'Edit Credit Card',
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildTextField(
              controller: _cardNameController,
              label: 'Card Name',
              hint: 'e.g., My HDFC Card',
              icon: Icons.credit_card,
              validator: (val) =>
                  val?.isEmpty ?? true ? 'Please enter card name' : null,
            ),
            const SizedBox(height: 16),
            _buildTextField(
              controller: _bankNameController,
              label: 'Bank Name',
              hint: 'e.g., HDFC Bank',
              icon: Icons.account_balance,
              validator: (val) =>
                  val?.isEmpty ?? true ? 'Please enter bank name' : null,
            ),
            const SizedBox(height: 16),
            _buildTextField(
              controller: _last4Controller,
              label: 'Last 4 Digits',
              hint: '1234',
              icon: Icons.dialpad,
              keyboardType: TextInputType.number,
              maxLength: 4,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              validator: (val) {
                if (val?.isEmpty ?? true) return 'Please enter last 4 digits';
                if (val!.length != 4) return 'Must be 4 digits';
                return null;
              },
            ),
            const SizedBox(height: 16),
            _buildCardTypeDropdown(),
            const SizedBox(height: 16),
            _buildTextField(
              controller: _creditLimitController,
              label: 'Credit Limit',
              hint: '100000',
              icon: Icons.attach_money,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              validator: (val) {
                if (val?.isEmpty ?? true) return 'Please enter credit limit';
                if (double.tryParse(val!) == null) return 'Invalid amount';
                return null;
              },
            ),
            const SizedBox(height: 16),
            _buildTextField(
              controller: _currentBalanceController,
              label: 'Current Balance',
              hint: '0',
              icon: Icons.account_balance_wallet,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            ),
            const SizedBox(height: 16),
            _buildDateField(
              label: 'Statement Date',
              value: _statementDate,
              onTap: () async {
                final date = await showDatePicker(
                  context: context,
                  initialDate: _statementDate ?? DateTime.now(),
                  firstDate: DateTime(2020),
                  lastDate: DateTime(2030),
                );
                if (date != null) {
                  setState(() => _statementDate = date);
                }
              },
            ),
            const SizedBox(height: 16),
            _buildDateField(
              label: 'Payment Due Date',
              value: _dueDate,
              onTap: () async {
                final date = await showDatePicker(
                  context: context,
                  initialDate: _dueDate ?? DateTime.now(),
                  firstDate: DateTime(2020),
                  lastDate: DateTime(2030),
                );
                if (date != null) {
                  setState(() => _dueDate = date);
                }
              },
            ),
            const SizedBox(height: 16),
            _buildTextField(
              controller: _rewardPointsController,
              label: 'Reward Points (Optional)',
              hint: '0',
              icon: Icons.stars,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            ),
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: _isLoading ? null : _saveCard,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: _isLoading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : Text(
                      widget.card == null ? 'Add Card' : 'Update Card',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    String? Function(String?)? validator,
    int? maxLength,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      maxLength: maxLength,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        counterText: '',
      ),
      validator: validator,
    );
  }

  Widget _buildCardTypeDropdown() {
    return DropdownButtonFormField<String>(
      value: _selectedCardType,
      decoration: InputDecoration(
        labelText: 'Card Type',
        prefixIcon: const Icon(Icons.category),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
      items: _cardTypes.map((type) {
        return DropdownMenuItem(value: type, child: Text(type));
      }).toList(),
      onChanged: (value) {
        setState(() => _selectedCardType = value!);
      },
    );
  }

  Widget _buildDateField({
    required String label,
    required DateTime? value,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: const Icon(Icons.calendar_today),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: Text(
          value != null
              ? '${value.day}/${value.month}/${value.year}'
              : 'Select date',
          style: TextStyle(color: value != null ? Colors.black87 : Colors.grey),
        ),
      ),
    );
  }
}
