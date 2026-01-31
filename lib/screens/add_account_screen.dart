import 'package:flutter/material.dart';
import '../services/database_helper.dart';

class AddAccountScreen extends StatefulWidget {
  final Map<String, dynamic>? account;

  const AddAccountScreen({super.key, this.account});

  @override
  State<AddAccountScreen> createState() => _AddAccountScreenState();
}

class _AddAccountScreenState extends State<AddAccountScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _bankNameController;
  late TextEditingController _accountNumberController;
  late TextEditingController _balanceController;
  String _accountType = 'SAVINGS';
  String _color = '#1E88E5'; // Default Blue

  final List<String> _accountTypes = [
    'SAVINGS',
    'CURRENT',
    'CREDIT CARD',
    'WALLET',
    'INVESTMENT',
  ];
  final List<String> _colors = [
    '#1E88E5',
    '#43A047',
    '#E53935',
    '#FB8C00',
    '#8E24AA',
    '#546E7A',
  ];

  @override
  void initState() {
    super.initState();
    _bankNameController = TextEditingController(
      text: widget.account?['bank_name'],
    );
    _accountNumberController = TextEditingController(
      text: widget.account?['account_number'],
    );
    _balanceController = TextEditingController(
      text: widget.account?['current_balance']?.toString(),
    );
    if (widget.account != null) {
      _accountType = widget.account!['account_type'] ?? 'SAVINGS';
      _color = widget.account!['color'] ?? '#1E88E5';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.account == null ? 'Add Account' : 'Edit Account'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                controller: _bankNameController,
                decoration: const InputDecoration(
                  labelText: 'Bank / Wallet Name',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.account_balance),
                ),
                validator: (val) =>
                    val == null || val.isEmpty ? 'Required' : null,
              ),
              const SizedBox(height: 16),

              TextFormField(
                controller: _accountNumberController,
                decoration: const InputDecoration(
                  labelText: 'Account Number (Last 4 digits)',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.pin),
                  counterText: '',
                ),
                keyboardType: TextInputType.number,
                maxLength: 4,
                validator: (val) => val == null || val.length < 4
                    ? 'Enter last 4 digits'
                    : null,
              ),
              const SizedBox(height: 16),

              TextFormField(
                controller: _balanceController,
                decoration: const InputDecoration(
                  labelText: 'Current Balance',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.currency_rupee),
                ),
                keyboardType: TextInputType.number,
                validator: (val) =>
                    val == null || val.isEmpty ? 'Required' : null,
              ),
              const SizedBox(height: 24),

              const Text(
                'Account Type',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: _accountTypes.map((type) {
                  final isSelected = _accountType == type;
                  return ChoiceChip(
                    label: Text(type),
                    selected: isSelected,
                    onSelected: (selected) {
                      if (selected) setState(() => _accountType = type);
                    },
                  );
                }).toList(),
              ),

              const SizedBox(height: 24),
              const Text(
                'Color',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: _colors.map((c) {
                  final color = Color(int.parse(c.replaceAll('#', '0xFF')));
                  final isSelected = _color == c;
                  return InkWell(
                    onTap: () => setState(() => _color = c),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: isSelected
                            ? Border.all(color: Colors.black, width: 2)
                            : null,
                      ),
                      child: isSelected
                          ? const Icon(Icons.check, color: Colors.white)
                          : null,
                    ),
                  );
                }).toList(),
              ),

              const SizedBox(height: 40),

              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: _saveAccount,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).primaryColor,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text(
                    'Save Account',
                    style: TextStyle(fontSize: 16),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _saveAccount() async {
    if (_formKey.currentState!.validate()) {
      final balance = double.tryParse(_balanceController.text);
      if (balance == null && _balanceController.text.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please enter a valid balance amount')),
        );
        return;
      }

      final db = await DatabaseHelper.instance.database;
      final accountData = {
        'bank_name': _bankNameController.text,
        'account_number': _accountNumberController.text,
        'current_balance': balance ?? 0.0,
        'account_type': _accountType,
        'is_active': 1,
        // 'color': _color, // Need to add color column if not exists or handle separately
      };

      if (widget.account == null) {
        await db.insert('accounts', accountData);
      } else {
        await db.update(
          'accounts',
          accountData,
          where: 'id = ?',
          whereArgs: [widget.account!['id']],
        );
      }

      if (mounted) Navigator.pop(context);
    }
  }
}
