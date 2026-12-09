import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/categories.dart';
import '../models/transaction_model.dart';
import '../providers/transaction_provider.dart';
import '../services/database_helper.dart';
import '../services/taught_sms_service.dart';
import 'add_rule_screen.dart';
import 'add_transaction_screen.dart';

class UnrecognizedSmsScreen extends StatefulWidget {
  const UnrecognizedSmsScreen({super.key});

  @override
  State<UnrecognizedSmsScreen> createState() => _UnrecognizedSmsScreenState();
}

class _UnrecognizedSmsScreenState extends State<UnrecognizedSmsScreen> {
  List<Map<String, dynamic>> _messages = [];
  List<TaughtSmsTemplate> _templates = [];
  bool _isLoading = true;
  final _taughtService = TaughtSmsService();

  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const saffron = Color(0xFFD97706);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final db = await DatabaseHelper.instance.database;
    final list = await db.query(
      'unrecognized_sms',
      where: 'is_processed = 0',
      orderBy: 'received_at DESC',
    );
    final templates = await _taughtService.getTemplates(db: db);
    if (mounted) {
      setState(() {
        _messages = list;
        _templates = templates;
        _isLoading = false;
      });
    }
  }

  void _refreshProviderSafely() {
    try {
      context.read<TransactionProvider>().loadTransactions();
    } catch (_) {}
  }

  Future<void> _openTeachSheet(Map<String, dynamic> msg) async {
    final imported = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: cardBg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      builder: (_) => _TeachSmsBottomSheet(
        rowId: (msg['id'] as num?)?.toInt(),
        sender: (msg['sender'] ?? 'UNKNOWN').toString(),
        body: (msg['body'] ?? '').toString(),
        taughtService: _taughtService,
      ),
    );
    if (imported != null && mounted) {
      _refreshProviderSafely();
      await _loadData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: heroGreen,
          content: Text(
            imported > 0
                ? 'Pattern saved — imported $imported matching transaction${imported == 1 ? '' : 's'}.'
                : 'Pattern saved for future SMS messages.',
          ),
        ),
      );
    }
  }

  Future<void> _openTemplatesManager() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: cardBg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'TAUGHT SMS PATTERNS',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: textDark,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, color: textDark),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const Divider(color: borderColor, height: 1),
                    const SizedBox(height: 12),
                    if (_templates.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Center(
                          child: Text(
                            'No custom SMS patterns yet. Tap TEACH PARSER on any unrecognized SMS.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: textMuted, fontSize: 13),
                          ),
                        ),
                      )
                    else
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 360),
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: _templates.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (_, i) {
                            final t = _templates[i];
                            return Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: canvasBg,
                                border: Border.all(color: borderColor),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${t.name} (${t.senderPattern})',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 13,
                                            color: textDark,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${t.transactionType.name.toUpperCase()} · ${t.category}',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Switch(
                                    value: t.isActive,
                                    activeThumbColor: heroGreen,
                                    onChanged: (val) async {
                                      if (t.id == null) return;
                                      await _taughtService.toggleTemplate(
                                        t.id!,
                                        val,
                                      );
                                      await _loadData();
                                      setSheetState(() {});
                                    },
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      color: Color(0xFFDC2626),
                                      size: 20,
                                    ),
                                    onPressed: () async {
                                      if (t.id == null) return;
                                      await _taughtService.deleteTemplate(
                                        t.id!,
                                      );
                                      await _loadData();
                                      setSheetState(() {});
                                    },
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        title: const Text(
          'Unrecognized SMS',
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
          TextButton.icon(
            onPressed: _openTemplatesManager,
            icon: const Icon(
              Icons.auto_fix_high_outlined,
              size: 18,
              color: heroGreen,
            ),
            label: Text(
              'PATTERNS (${_templates.length})',
              style: const TextStyle(
                color: heroGreen,
                fontWeight: FontWeight.w800,
                fontSize: 11,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: heroGreen),
            onPressed: _loadData,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: heroGreen))
          : _messages.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.mark_email_read_outlined,
                      size: 54,
                      color: textMuted,
                    ),
                    SizedBox(height: 16),
                    Text(
                      'No unrecognized messages',
                      style: TextStyle(
                        color: textMuted,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              itemCount: _messages.length,
              itemBuilder: (context, index) {
                final msg = _messages[index];
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: cardBg,
                    border: Border.all(color: borderColor, width: 1.0),
                  ),
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            msg['sender'] ?? 'Unknown',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              color: textDark,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            color: const Color(0xFFFEE2E2),
                            child: Text(
                              msg['reason'] ?? 'Failed parsing',
                              style: const TextStyle(
                                color: Color(0xFFDC2626),
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        msg['body'] ?? '',
                        style: const TextStyle(
                          fontSize: 13,
                          color: textDark,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Divider(color: borderColor, height: 1),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.end,
                        children: [
                          TextButton(
                            child: const Text(
                              'IGNORE',
                              style: TextStyle(
                                color: textMuted,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                            onPressed: () => _deleteMessage(msg['id']),
                          ),
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: saffron),
                              shape: const RoundedRectangleBorder(
                                borderRadius: BorderRadius.zero,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                            ),
                            child: const Text(
                              'TEACH PARSER',
                              style: TextStyle(
                                color: saffron,
                                fontWeight: FontWeight.w800,
                                fontSize: 11,
                              ),
                            ),
                            onPressed: () => _openTeachSheet(msg),
                          ),
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: borderColor),
                              shape: const RoundedRectangleBorder(
                                borderRadius: BorderRadius.zero,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                            ),
                            child: const Text(
                              'ADD RULE',
                              style: TextStyle(
                                color: heroGreen,
                                fontWeight: FontWeight.w800,
                                fontSize: 11,
                              ),
                            ),
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const AddRuleScreen(),
                                ),
                              );
                            },
                          ),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: heroGreen,
                              foregroundColor: Colors.white,
                              shape: const RoundedRectangleBorder(
                                borderRadius: BorderRadius.zero,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                            ),
                            child: const Text(
                              'ADD EXPENSE',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 11,
                              ),
                            ),
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => AddTransactionScreen(
                                    prefilledDescription: msg['body'] ?? '',
                                  ),
                                ),
                              ).then((_) {
                                _deleteMessage(msg['id']);
                              });
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }

  Future<void> _deleteMessage(int id) async {
    final db = await DatabaseHelper.instance.database;
    await db.delete('unrecognized_sms', where: 'id = ?', whereArgs: [id]);
    _loadData();
  }
}

enum _TeachFieldTarget { amount, merchant, account }

class _TeachSmsBottomSheet extends StatefulWidget {
  final int? rowId;
  final String sender;
  final String body;
  final TaughtSmsService taughtService;

  const _TeachSmsBottomSheet({
    required this.rowId,
    required this.sender,
    required this.body,
    required this.taughtService,
  });

  @override
  State<_TeachSmsBottomSheet> createState() => _TeachSmsBottomSheetState();
}

class _TeachSmsBottomSheetState extends State<_TeachSmsBottomSheet> {
  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const saffron = Color(0xFFD97706);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);

  late final List<SmsToken> _tokens;
  late final TextEditingController _nameController;

  _TeachFieldTarget _activeTarget = _TeachFieldTarget.amount;
  int? _amountIdx;
  int? _merchantStartIdx;
  int? _merchantEndIdx;
  int? _accountIdx;
  TransactionType _type = TransactionType.expense;
  String _category = Categories.others;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _tokens = TaughtSmsService.tokenize(widget.body);
    final senderHint = TaughtSmsTemplate.normalizeSenderPattern(widget.sender);
    _nameController = TextEditingController(
      text: senderHint.isEmpty ? 'Custom Bank' : senderHint,
    );
    // Helpful default: pick the first obvious amount token if any.
    for (final t in _tokens) {
      if (t.looksLikeAmount) {
        _amountIdx = t.index;
        _activeTarget = _TeachFieldTarget.merchant;
        break;
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  GeneratedSmsRuleResult? get _previewResult {
    if (_amountIdx == null) return null;
    return TaughtSmsService.buildTemplateFromTokens(
      body: widget.body,
      sender: widget.sender,
      templateName: _nameController.text,
      amountTokenIndex: _amountIdx!,
      merchantStartIndex: _merchantStartIdx,
      merchantEndIndex: _merchantEndIdx,
      accountTokenIndex: _accountIdx,
      transactionType: _type,
      category: _category,
    );
  }

  void _onTokenTap(int idx) {
    setState(() {
      switch (_activeTarget) {
        case _TeachFieldTarget.amount:
          _amountIdx = _amountIdx == idx ? null : idx;
          if (_amountIdx == _accountIdx) _accountIdx = null;
          if (_merchantStartIdx == idx) _merchantStartIdx = null;
        case _TeachFieldTarget.merchant:
          if (_merchantStartIdx == null) {
            _merchantStartIdx = idx;
            _merchantEndIdx = idx;
          } else if (idx == _merchantStartIdx && idx == _merchantEndIdx) {
            _merchantStartIdx = null;
            _merchantEndIdx = null;
          } else if (idx > _merchantStartIdx! &&
              idx <= _merchantStartIdx! + 3) {
            _merchantEndIdx = idx;
          } else {
            _merchantStartIdx = idx;
            _merchantEndIdx = idx;
          }
        case _TeachFieldTarget.account:
          _accountIdx = _accountIdx == idx ? null : idx;
          if (_accountIdx == _amountIdx) _amountIdx = null;
      }
    });
  }

  bool _isMerchantToken(int idx) {
    if (_merchantStartIdx == null) return false;
    final end = _merchantEndIdx ?? _merchantStartIdx!;
    return idx >= _merchantStartIdx! && idx <= end;
  }

  Future<void> _saveAndImport() async {
    final res = _previewResult;
    if (res == null || res.previewMatch == null || _saving) return;
    setState(() => _saving = true);
    try {
      final id = await widget.taughtService.saveTemplate(res.template);
      final saved = res.template.copyWith(id: id);
      final imported = await widget.taughtService
          .applyTemplateToPendingUnrecognizedSms(
            saved,
            prioritizeRowId: widget.rowId,
          );
      if (mounted) Navigator.pop(context, imported);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = _previewResult;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final maxH = MediaQuery.sizeOf(context).height * 0.9;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(18, 16, 18, 16 + bottomInset),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'TEACH DHANPATH',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                        color: textDark,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: textDark),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              Text(
                'Sender: ${widget.sender} · Tap tokens below to map fields.',
                style: const TextStyle(fontSize: 12, color: textMuted),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _targetChip(
                    target: _TeachFieldTarget.amount,
                    label: '1. Amount*',
                    color: heroGreen,
                  ),
                  _targetChip(
                    target: _TeachFieldTarget.merchant,
                    label: '2. Merchant',
                    color: saffron,
                  ),
                  _targetChip(
                    target: _TeachFieldTarget.account,
                    label: '3. Account 4d',
                    color: const Color(0xFF475569),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: canvasBg,
                  border: Border.all(color: borderColor),
                ),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _tokens.map((t) {
                    final isAmt = t.index == _amountIdx;
                    final isMerch = _isMerchantToken(t.index);
                    final isAcc = t.index == _accountIdx;
                    final Color? fill = isAmt
                        ? heroGreen
                        : isMerch
                        ? saffron
                        : isAcc
                        ? const Color(0xFF475569)
                        : null;
                    return InkWell(
                      onTap: () => _onTokenTap(t.index),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: fill ?? cardBg,
                          border: Border.all(color: fill ?? borderColor),
                        ),
                        child: Text(
                          t.text,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: fill != null
                                ? FontWeight.w800
                                : FontWeight.w500,
                            color: fill != null ? Colors.white : textDark,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _nameController,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Bank / Pattern Name',
                  filled: true,
                  fillColor: canvasBg,
                  border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<TransactionType>(
                initialValue: _type,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Type',
                  filled: true,
                  fillColor: canvasBg,
                  border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                  isDense: true,
                ),
                items:
                    const [
                          TransactionType.expense,
                          TransactionType.income,
                          TransactionType.credit,
                          TransactionType.transfer,
                        ]
                        .map(
                          (e) => DropdownMenuItem(
                            value: e,
                            child: Text(
                              e.name.toUpperCase(),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _type = v);
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _category,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Category',
                  filled: true,
                  fillColor: canvasBg,
                  border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                  isDense: true,
                ),
                items: Categories.expense
                    .map(
                      (c) => DropdownMenuItem(
                        value: c,
                        child: Text(c, overflow: TextOverflow.ellipsis),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _category = v);
                },
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: preview?.previewMatch != null
                      ? const Color(0xFFECFDF5)
                      : canvasBg,
                  border: Border.all(
                    color: preview?.previewMatch != null
                        ? heroGreen
                        : borderColor,
                  ),
                ),
                child: preview?.previewMatch == null
                    ? const Text(
                        'Tap the Amount token above to generate a live regex match.',
                        style: TextStyle(fontSize: 12, color: textMuted),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'LIVE PARSE PREVIEW',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.7,
                              color: heroGreen,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '₹${preview!.previewMatch!.amount.toStringAsFixed(2)} · '
                            '${preview.previewMatch!.merchant ?? 'Custom'}'
                            '${preview.previewMatch!.accountLast4 != null ? ' · A/c ${preview.previewMatch!.accountLast4}' : ''}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: textDark,
                            ),
                          ),
                        ],
                      ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: heroGreen,
                    foregroundColor: Colors.white,
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.zero,
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: preview?.previewMatch == null || _saving
                      ? null
                      : _saveAndImport,
                  child: Text(
                    _saving ? 'SAVING...' : 'SAVE & IMPORT MATCHING SMS',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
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

  Widget _targetChip({
    required _TeachFieldTarget target,
    required String label,
    required Color color,
  }) {
    final selected = _activeTarget == target;
    return InkWell(
      onTap: () => setState(() => _activeTarget = target),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? color : canvasBg,
          border: Border.all(color: selected ? color : borderColor),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: selected ? Colors.white : textDark,
          ),
        ),
      ),
    );
  }
}
