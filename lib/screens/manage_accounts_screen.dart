import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/account_model.dart';
import '../providers/transaction_provider.dart';
import '../services/database_helper.dart';
import '../services/smart_ledger_service.dart';
import 'account_detail_screen.dart';
import 'credit_cards_screen.dart';
import 'emi_tracker_screen.dart';
import 'loans_screen.dart';
import 'trips_screen.dart';

class ManageAccountsScreen extends StatefulWidget {
  const ManageAccountsScreen({super.key});

  @override
  State<ManageAccountsScreen> createState() => _ManageAccountsScreenState();
}

class _ManageAccountsScreenState extends State<ManageAccountsScreen> {
  final _ledger = SmartLedgerService();
  List<Account> _accounts = [];
  List<TransferPairCandidate> _pendingPairs = [];
  bool _showHidden = false;
  bool _isLoading = true;

  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const saffron = Color(0xFFD97706);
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
    final accountsData = await _ledger.getAllAccountsRaw(
      includeHidden: _showHidden,
    );
    final txns = await DatabaseHelper.instance.readAllTransactions();
    final pairs = SmartLedgerService.detectTransferCandidates(txns);
    if (!mounted) return;
    setState(() {
      _accounts = accountsData.map(Account.fromMap).toList();
      _pendingPairs = pairs;
      _isLoading = false;
    });
  }

  void _refreshProviderSafely() {
    try {
      context.read<TransactionProvider>().loadTransactions();
    } catch (_) {}
  }

  void _addAccount() {
    showDialog(
      context: context,
      builder: (context) => AddAccountDialog(onAccountAdded: _loadAccounts),
    );
  }

  Future<void> _autoLinkAllPairs() async {
    final linked = await _ledger.autoLinkDetectedTransfers();
    _refreshProviderSafely();
    await _loadAccounts();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: heroGreen,
        content: Text('Linked $linked transfer pair${linked == 1 ? '' : 's'}.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasCashWallet = _accounts.any(
      (a) => a.accountNumber.toUpperCase() == 'CASH',
    );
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
            tooltip: _showHidden
                ? 'Hide archived accounts'
                : 'Show hidden accounts',
            icon: Icon(
              _showHidden
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
              color: textDark,
            ),
            onPressed: () {
              setState(() => _showHidden = !_showHidden);
              _loadAccounts();
            },
          ),
          IconButton(
            icon: const Icon(Icons.add_rounded, color: heroGreen, size: 26),
            onPressed: _addAccount,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: heroGreen))
          : ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _navChip(
                      'CREDIT CARDS',
                      Icons.credit_card_outlined,
                      () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const CreditCardsScreen(),
                        ),
                      ),
                    ),
                    _navChip(
                      'EMIS',
                      Icons.payments_outlined,
                      () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const EmiTrackerScreen(),
                        ),
                      ),
                    ),
                    _navChip(
                      'LOANS',
                      Icons.handshake_outlined,
                      () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const LoansScreen()),
                      ),
                    ),
                    _navChip(
                      'TRIPS',
                      Icons.flight_takeoff_outlined,
                      () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const TripsScreen()),
                      ),
                    ),
                  ],
                ),
                if (_pendingPairs.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBEB),
                      border: Border.all(color: saffron),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_pendingPairs.length} SELF-TRANSFER PAIR${_pendingPairs.length == 1 ? '' : 'S'} DETECTED',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.7,
                            color: saffron,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Link matching bank transfers so they move balances without inflating income or spending.',
                          style: TextStyle(fontSize: 12, color: textDark),
                        ),
                        const SizedBox(height: 8),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: saffron,
                            foregroundColor: Colors.white,
                            shape: const RoundedRectangleBorder(
                              borderRadius: BorderRadius.zero,
                            ),
                          ),
                          onPressed: _autoLinkAllPairs,
                          child: const Text(
                            'AUTO-LINK TRANSFERS',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (!hasCashWallet) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      backgroundColor: cardBg,
                      side: const BorderSide(color: borderColor),
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.zero,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                    icon: const Icon(
                      Icons.account_balance_wallet_outlined,
                      size: 18,
                      color: heroGreen,
                    ),
                    label: const Text(
                      'ENABLE CASH WALLET (ATM ROUTING)',
                      style: TextStyle(
                        color: heroGreen,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                    onPressed: () async {
                      await _ledger.ensureCashWalletAccount();
                      await _loadAccounts();
                    },
                  ),
                ],
                const SizedBox(height: 14),
                if (_accounts.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: cardBg,
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.account_balance_outlined,
                          size: 48,
                          color: textMuted,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'No accounts added yet',
                          style: TextStyle(
                            fontSize: 15,
                            color: textMuted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 14),
                        ElevatedButton.icon(
                          onPressed: _addAccount,
                          icon: const Icon(Icons.add, size: 16),
                          label: const Text('ADD BANK ACCOUNT'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: heroGreen,
                            foregroundColor: Colors.white,
                            shape: const RoundedRectangleBorder(
                              borderRadius: BorderRadius.zero,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  ..._accounts.map((account) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Material(
                        color: cardBg,
                        shape: const Border.fromBorderSide(
                          BorderSide(color: borderColor, width: 1.0),
                        ),
                        child: ListTile(
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  AccountDetailScreen(account: account),
                            ),
                          ).then((_) => _loadAccounts()),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 4,
                          ),
                          leading: Container(
                            width: 40,
                            height: 40,
                            color: sageTint,
                            child: Icon(
                              account.accountType == 'Cash'
                                  ? Icons.wallet_outlined
                                  : account.accountType == 'Credit Card'
                                  ? Icons.credit_card_outlined
                                  : Icons.account_balance_outlined,
                              color: heroGreen,
                              size: 20,
                            ),
                          ),
                          title: Text(
                            account.bankName,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                              color: textDark,
                            ),
                          ),
                          subtitle: Text(
                            '${account.accountType} · XX${account.accountNumber}${account.isActive == 0 ? ' (Hidden)' : ''}',
                            style: const TextStyle(
                              color: textMuted,
                              fontSize: 12,
                            ),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (account.currentBalance != null)
                                Text(
                                  '₹${account.currentBalance!.toStringAsFixed(2)}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                    color: textDark,
                                  ),
                                ),
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.chevron_right,
                                color: textMuted,
                                size: 18,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            ),
    );
  }

  Widget _navChip(String label, IconData icon, VoidCallback onTap) {
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        backgroundColor: cardBg,
        side: const BorderSide(color: borderColor),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      onPressed: onTap,
      icon: Icon(icon, size: 15, color: heroGreen),
      label: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: textDark,
        ),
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
                initialValue: _accountType,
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
                items: ['Savings', 'Current', 'Credit Card', 'Cash'].map((
                  type,
                ) {
                  return DropdownMenuItem(
                    value: type,
                    child: Text(type, style: const TextStyle(color: textDark)),
                  );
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
          child: const Text(
            'CANCEL',
            style: TextStyle(color: textMuted, fontWeight: FontWeight.w700),
          ),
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
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.zero,
            ),
          ),
          child: const Text(
            'ADD ACCOUNT',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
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
