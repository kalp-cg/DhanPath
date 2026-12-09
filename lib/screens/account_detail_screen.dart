import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/account_model.dart';
import '../models/transaction_model.dart';
import '../services/database_helper.dart';
import '../services/smart_ledger_service.dart';
import 'transaction_detail_screen.dart';

class AccountDetailScreen extends StatefulWidget {
  final Account account;

  const AccountDetailScreen({super.key, required this.account});

  @override
  State<AccountDetailScreen> createState() => _AccountDetailScreenState();
}

class _AccountDetailScreenState extends State<AccountDetailScreen> {
  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const saffron = Color(0xFFD97706);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);
  static const sageTint = Color(0xFFDEE7DF);

  final _ledger = SmartLedgerService();
  late Account _account;
  AccountLedgerSummary? _summary;
  List<Account> _otherAccounts = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _account = widget.account;
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final allAccountsRaw = await _ledger.getAllAccountsRaw(includeHidden: true);
    final accounts = allAccountsRaw.map(Account.fromMap).toList();
    final matched = accounts.where((a) => a.id == _account.id).firstOrNull;
    if (matched != null) _account = matched;

    final allTxns = await DatabaseHelper.instance.readAllTransactions();
    final summary = SmartLedgerService.computeLedgerTimeline(
      allTransactions: allTxns,
      accountNumber: _account.accountNumber,
      bankName: _account.bankName,
      currentStoredBalance: _account.currentBalance,
    );

    if (mounted) {
      setState(() {
        _summary = summary;
        _otherAccounts = accounts.where((a) => a.id != _account.id).toList();
        _loading = false;
      });
    }
  }

  String _fmt(double? value) {
    if (value == null) return 'Not set';
    return '₹${NumberFormat('#,##,##0.##').format(value)}';
  }

  Future<void> _editBalance() async {
    if (_account.id == null) return;
    final ctrl = TextEditingController(
      text: _account.currentBalance?.toStringAsFixed(2) ?? '',
    );
    final saved = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        backgroundColor: cardBg,
        title: const Text(
          'UPDATE BALANCE',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: heroGreen,
          ),
        ),
        content: TextField(
          controller: ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Current Balance (₹)',
            border: OutlineInputBorder(borderRadius: BorderRadius.zero),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: heroGreen,
              foregroundColor: Colors.white,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.zero,
              ),
            ),
            onPressed: () {
              final val = double.tryParse(ctrl.text.trim());
              if (val != null) Navigator.pop(ctx, val);
            },
            child: const Text('SAVE'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (saved != null) {
      await _ledger.setAccountBalance(_account.id!, saved);
      await _load();
    }
  }

  Future<void> _mergeIntoAnother() async {
    if (_account.id == null || _otherAccounts.isEmpty) return;
    final target = await showDialog<Account>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        backgroundColor: cardBg,
        title: const Text(
          'MERGE ACCOUNT INTO...',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: heroGreen,
          ),
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: _otherAccounts.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (_, i) {
              final targetAcc = _otherAccounts[i];
              return InkWell(
                onTap: () => Navigator.pop(ctx, targetAcc),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: canvasBg,
                    border: Border.all(color: borderColor),
                  ),
                  child: Text(
                    '${targetAcc.bankName} · XX${targetAcc.accountNumber}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: textDark,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('CANCEL'),
          ),
        ],
      ),
    );

    if (target != null && target.id != null) {
      await _ledger.mergeAccounts(
        sourceAccountId: _account.id!,
        targetAccountId: target.id!,
      );
      if (mounted) Navigator.pop(context, true);
    }
  }

  Future<void> _toggleVisibility() async {
    if (_account.id == null) return;
    await _ledger.setAccountActive(_account.id!, _account.isActive == 0);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final summary = _summary;
    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        title: Text(
          _account.bankName,
          style: const TextStyle(
            color: textDark,
            fontSize: 19,
            fontWeight: FontWeight.w800,
          ),
        ),
        backgroundColor: canvasBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: textDark),
          onPressed: () => Navigator.pop(context, true),
        ),
        actions: [
          PopupMenuButton<String>(
            iconColor: textDark,
            color: cardBg,
            onSelected: (v) {
              if (v == 'balance') _editBalance();
              if (v == 'visibility') _toggleVisibility();
              if (v == 'merge') _mergeIntoAnother();
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'balance',
                child: Text('Set Opening / Current Balance'),
              ),
              PopupMenuItem(
                value: 'visibility',
                child: Text(
                  _account.isActive == 1 ? 'Hide Account' : 'Show Account',
                ),
              ),
              if (_otherAccounts.isNotEmpty)
                const PopupMenuItem(
                  value: 'merge',
                  child: Text('Merge into Another Account'),
                ),
            ],
          ),
        ],
      ),
      body: _loading || summary == null
          ? const Center(child: CircularProgressIndicator(color: heroGreen))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // ── Hero Card ──
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: cardBg,
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            color: sageTint,
                            child: Text(
                              '${_account.accountType.toUpperCase()} · XX${_account.accountNumber}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: heroGreen,
                              ),
                            ),
                          ),
                          if (_account.isActive == 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              color: const Color(0xFFFEE2E2),
                              child: const Text(
                                'HIDDEN',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFFDC2626),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'CURRENT BALANCE',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.7,
                          color: textMuted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _fmt(
                          summary.latestReportedBalance ??
                              summary.computedBalance ??
                              _account.currentBalance,
                        ),
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: textDark,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _metricCell(
                              'OPENING EST.',
                              _fmt(summary.openingBalance),
                            ),
                          ),
                          Expanded(
                            child: _metricCell(
                              'LEDGER CALC.',
                              _fmt(summary.computedBalance),
                            ),
                          ),
                          Expanded(
                            child: _metricCell(
                              'TXN COUNT',
                              '${summary.transactions.length}',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 14),

                // ── Balance Discrepancy Check ──
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: summary.discrepancies.isEmpty
                        ? cardBg
                        : const Color(0xFFFFFBEB),
                    border: Border.all(
                      color: summary.discrepancies.isEmpty
                          ? borderColor
                          : saffron,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        summary.discrepancies.isEmpty
                            ? 'BALANCE RECONCILIATION · IN SYNC'
                            : 'BALANCE DISCREPANCIES (${summary.discrepancies.length})',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.7,
                          color: summary.discrepancies.isEmpty
                              ? heroGreen
                              : saffron,
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (summary.discrepancies.isEmpty)
                        const Text(
                          'All SMS-reported balances match your running ledger within ₹1.',
                          style: TextStyle(fontSize: 12, color: textMuted),
                        )
                      else
                        ...summary.discrepancies
                            .take(5)
                            .map(
                              (d) => Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  '${DateFormat('dd MMM').format(d.transaction.date)} · ${d.transaction.merchantName}: '
                                  'Expected ${_fmt(d.expectedBalance)}, Bank reported ${_fmt(d.reportedBalance)} '
                                  '(${d.delta >= 0 ? '+' : ''}${d.delta.toStringAsFixed(0)})',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: textDark,
                                  ),
                                ),
                              ),
                            ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // ── Balance History Timeline ──
                if (summary.history.isNotEmpty) ...[
                  const Text(
                    'BALANCE TIMELINE',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                      color: textMuted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cardBg,
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      children: summary.history.reversed.take(8).map((pt) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${DateFormat('dd MMM').format(pt.date)} · ${pt.label}',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: textDark,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${_fmt(pt.balance)}${pt.isReported ? ' ✓' : ''}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: pt.isReported ? heroGreen : textDark,
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // ── Account Transactions ──
                const Text(
                  'ACCOUNT LEDGER',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: textMuted,
                  ),
                ),
                const SizedBox(height: 8),
                if (summary.transactions.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: cardBg,
                      border: Border.all(color: borderColor),
                    ),
                    child: const Text(
                      'No transactions linked to this account yet.',
                      style: TextStyle(fontSize: 13, color: textMuted),
                    ),
                  )
                else
                  ...summary.transactions.map((t) {
                    final isCredit =
                        t.type == TransactionType.income ||
                        (t.type == TransactionType.transfer &&
                            t.toAccount == _account.accountNumber);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Material(
                        color: cardBg,
                        shape: const Border.fromBorderSide(
                          BorderSide(color: borderColor),
                        ),
                        child: ListTile(
                          dense: true,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  TransactionDetailScreen(transaction: t),
                            ),
                          ).then((_) => _load()),
                          title: Text(
                            t.merchantName,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              color: textDark,
                            ),
                          ),
                          subtitle: Text(
                            '${DateFormat('dd MMM yyyy').format(t.date)} · ${t.category}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: textMuted,
                            ),
                          ),
                          trailing: Text(
                            '${isCredit ? '+' : '-'}${_fmt(t.amount)}',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                              color: isCredit ? heroGreen : textDark,
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            ),
    );
  }

  Widget _metricCell(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w800,
            color: textMuted,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: textDark,
          ),
        ),
      ],
    );
  }
}
