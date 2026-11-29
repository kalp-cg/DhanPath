import 'package:flutter/material.dart';
import '../models/account_model.dart';
import '../services/database_helper.dart';

class ManageAccountsScreen extends StatefulWidget {
  const ManageAccountsScreen({super.key});

  @override
  State<ManageAccountsScreen> createState() => _ManageAccountsScreenState();
}

class _ManageAccountsScreenState extends State<ManageAccountsScreen> {
  List<Account> _accounts = [];
  bool _isLoading = true;

  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);
  static const sageTint = Color(0xFFDEE7DF);

  @override
  void initState() {
    super.initState();
    _loadAccounts();
  }

  Future<void> _loadAccounts() async {
    setState(() => _isLoading = true);
    final accountsData = await DatabaseHelper.instance.readAllAccounts();
    setState(() {
      _accounts = accountsData.map((a) => Account.fromMap(a)).toList();
      _isLoading = false;
    });
  }

  void _addAccount() {
    showDialog(
      context: context,
      builder: (context) => AddAccountDialog(onAccountAdded: _loadAccounts),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        title: const Text(
          'Manage Accounts',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: textDark,
          ),
        ),
        backgroundColor: canvasBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: textDark),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded, color: heroGreen, size: 26),
            onPressed: _addAccount,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: heroGreen))
          : _accounts.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.account_balance_outlined,
                    size: 54,
                    color: textMuted,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'No accounts added yet',
                    style: TextStyle(fontSize: 15, color: textMuted, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: _addAccount,
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('ADD BANK ACCOUNT'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: heroGreen,
                      foregroundColor: Colors.white,
                      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
                    ),
                  ),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              itemCount: _accounts.length,
              itemBuilder: (context, index) {
                final account = _accounts[index];
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: cardBg,
                    border: Border.all(color: borderColor, width: 1.0),
                  ),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    leading: Container(
                      width: 40,
                      height: 40,
                      color: sageTint,
                      child: const Icon(
                        Icons.account_balance_outlined,
                        color: heroGreen,
                        size: 20,
                      ),
                    ),
                    title: Text(
                      account.bankName,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: textDark),
                    ),
                    subtitle: Text(
                      '${account.accountType} • XX${account.accountNumber}',
                      style: const TextStyle(color: textMuted, fontSize: 12),
                    ),
                    trailing: account.currentBalance != null
                        ? Text(
                            '₹${account.currentBalance!.toStringAsFixed(2)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                              color: textDark,
                            ),
                          )
                        : null,
                  ),
                );
              },
            ),
    );
  }
}

class AddAccountDialog extends StatefulWidget {
  final VoidCallback onAccountAdded;

  const AddAccountDialog({super.key, required this.onAccountAdded});

  @override
  State<AddAccountDialog> createState() => _AddAccountDialogState();
}

class _AddAccountDialogState extends State<AddAccountDialog> {
  final _formKey = GlobalKey<FormState>();
  final _bankNameController = TextEditingController();
  final _accountNumberController = TextEditingController();
  final _balanceController = TextEditingController();
  String _accountType = 'Savings';

  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      backgroundColor: cardBg,
      title: const Text(
        'ADD BANK ACCOUNT',
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
          color: heroGreen,
        ),
      ),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _bankNameController,
                style: const TextStyle(color: textDark),
                decoration: const InputDecoration(
                  labelText: 'Bank Name',
                  hintText: 'e.g., HDFC Bank',
                  labelStyle: TextStyle(color: textMuted),
                  border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.zero,
                    borderSide: BorderSide(color: heroGreen),
                  ),
                ),
                validator: (v) => v?.isEmpty ?? true ? 'Required' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _accountNumberController,
                style: const TextStyle(color: textDark),
                decoration: const InputDecoration(
                  labelText: 'Last 4 Digits',
                  hintText: 'e.g., 1234',
                  labelStyle: TextStyle(color: textMuted),
                  border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.zero,
                    borderSide: BorderSide(color: heroGreen),
                  ),
                ),
                keyboardType: TextInputType.number,
                maxLength: 4,
                validator: (v) => v?.length != 4 ? 'Enter 4 digits' : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: _accountType,
                dropdownColor: cardBg,
                decoration: const InputDecoration(
                  labelText: 'Account Type',
                  labelStyle: TextStyle(color: textMuted),
                  border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.zero,
                    borderSide: BorderSide(color: heroGreen),
                  ),
                ),
                items: ['Savings', 'Current', 'Credit Card'].map((type) {
                  return DropdownMenuItem(value: type, child: Text(type, style: const TextStyle(color: textDark)));
                }).toList(),
                onChanged: (value) => setState(() => _accountType = value!),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _balanceController,
                style: const TextStyle(color: textDark),
                decoration: const InputDecoration(
                  labelText: 'Current Balance (Optional)',
                  prefixText: '₹ ',
                  labelStyle: TextStyle(color: textMuted),
                  border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.zero,
                    borderSide: BorderSide(color: heroGreen),
                  ),
                ),
                keyboardType: TextInputType.number,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('CANCEL', style: TextStyle(color: textMuted, fontWeight: FontWeight.w700)),
        ),
        ElevatedButton(
          onPressed: () async {
            if (_formKey.currentState!.validate()) {
              final account = Account(
                bankName: _bankNameController.text,
                accountNumber: _accountNumberController.text,
                accountType: _accountType,
                currentBalance: _balanceController.text.isNotEmpty
                    ? double.tryParse(_balanceController.text)
                    : null,
              );
              await DatabaseHelper.instance.createAccount(account.toMap());
              widget.onAccountAdded();
              if (context.mounted) Navigator.pop(context);
            }
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: heroGreen,
            foregroundColor: Colors.white,
            shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
          ),
          child: const Text('ADD ACCOUNT', style: TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _bankNameController.dispose();
    _accountNumberController.dispose();
    _balanceController.dispose();
    super.dispose();
  }
}
