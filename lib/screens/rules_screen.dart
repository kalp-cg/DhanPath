import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../providers/transaction_provider.dart';
import '../services/database_helper.dart';
import '../services/rule_batch_service.dart';
import '../services/rule_service.dart';
import '../services/rule_sharing_codec.dart';
import '../utils/category_icons.dart';
import 'add_rule_screen.dart';

class RulesScreen extends StatefulWidget {
  final RuleService? ruleService;
  final RuleBatchService? batchService;
  final DatabaseHelper? dbHelper;

  const RulesScreen({
    super.key,
    this.ruleService,
    this.batchService,
    this.dbHelper,
  });

  @override
  State<RulesScreen> createState() => _RulesScreenState();
}

class _RulesScreenState extends State<RulesScreen> {
  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const saffronAccent = Color(0xFFD97706);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);
  static const sageTint = Color(0xFFDEE7DF);
  static const errorRed = Color(0xFFDC2626);

  List<Rule> _rules = [];
  Map<int, int> _usageCounts = {};
  bool _isLoading = true;

  RuleService get _ruleService => widget.ruleService ?? RuleService();
  RuleBatchService get _batchService =>
      widget.batchService ??
      RuleBatchService(dbHelper: _db, ruleService: _ruleService);
  DatabaseHelper get _db => widget.dbHelper ?? DatabaseHelper.instance;

  @override
  void initState() {
    super.initState();
    _loadRules(seedIfFirstTime: true);
  }

  Future<void> _loadRules({bool seedIfFirstTime = false}) async {
    try {
      if (seedIfFirstTime) {
        await _ruleService.ensureStarterTemplatesSeeded();
      }
      final rules = await _ruleService.getRules();
      final counts = await _db.getRuleApplicationCounts();
      if (!mounted) return;
      setState(() {
        _rules = rules;
        _usageCounts = counts;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _toggleRule(Rule rule, bool enabled) async {
    if (rule.id == null) return;
    await _ruleService.toggleRule(rule.id!, enabled);
    await _loadRules();
  }

  Future<void> _duplicateRule(Rule rule) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => AddRuleScreen(
          existingRule: rule,
          isEditing: false,
          ruleService: _ruleService,
          dbHelper: _db,
        ),
      ),
    );
    if (result == true) {
      await _loadRules();
    }
  }

  Future<void> _editRule(Rule rule) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => AddRuleScreen(
          existingRule: rule,
          isEditing: true,
          ruleService: _ruleService,
          dbHelper: _db,
        ),
      ),
    );
    if (result == true) {
      await _loadRules();
    }
  }

  Future<void> _deleteRule(Rule rule) async {
    if (rule.id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: const RoundedRectangleBorder(),
        backgroundColor: cardBg,
        title: const Text(
          'Delete rule?',
          style: TextStyle(fontWeight: FontWeight.w800, color: textDark),
        ),
        content: Text(
          'Delete "${rule.name}" and its rule application history?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CANCEL'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: errorRed),
            child: const Text('DELETE'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _ruleService.deleteRule(rule.id!);
    await _loadRules();
  }

  Future<void> _openBatchSheet({Rule? rule}) async {
    TransactionProvider? provider;
    try {
      provider = context.read<TransactionProvider>();
    } catch (_) {}
    var didMutate = false;
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: cardBg,
      shape: const RoundedRectangleBorder(),
      builder: (ctx) => _RuleBatchSheet(
        rule: rule,
        batchService: _batchService,
        onApplied: () => didMutate = true,
      ),
    );
    if ((changed == true || didMutate) && mounted) {
      await _loadRules();
      await provider?.loadTransactions();
    }
  }

  Future<void> _openHistorySheet({Rule? rule}) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: cardBg,
      shape: const RoundedRectangleBorder(),
      builder: (ctx) => _RuleHistorySheet(rule: rule, db: _db),
    );
    await _loadRules();
  }

  Future<void> _exportRules() async {
    final exportable = RuleSharingCodec.exportable(_rules);
    if (exportable.isEmpty) {
      _showMessage('No custom rules to export yet.');
      return;
    }
    try {
      final jsonText = await _ruleService.exportRulesJson();
      final dir = await getTemporaryDirectory();
      final ts = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
      final file = File('${dir.path}/dhanpath_rules_$ts.json');
      await file.writeAsString(jsonText, flush: true);
      await Share.shareXFiles([
        XFile(file.path, mimeType: 'application/json'),
      ], text: 'DhanPath Smart Rules export (${exportable.length} rules)');
    } catch (e) {
      _showMessage('Export failed: $e');
    }
  }

  Future<void> _importRules() async {
    try {
      final picked = await FilePicker.platform.pickFiles(type: FileType.any);
      final path = picked?.files.single.path;
      if (path == null) return;
      final file = File(path);
      final size = await file.length();
      if (size > RuleSharingCodec.maxFileBytes) {
        _showMessage('That file is too large (max 1 MB).');
        return;
      }
      final text = await file.readAsString();
      final result = await _ruleService.importRulesJson(text);
      await _loadRules();
      _showMessage(
        'Imported ${result.importedCount} rule(s)'
        '${result.skippedExistingCount > 0 ? ', skipped ${result.skippedExistingCount} existing' : ''}.',
      );
    } on FormatException catch (e) {
      _showMessage(e.message);
    } catch (e) {
      _showMessage('Import failed: $e');
    }
  }

  Future<void> _resetStarterTemplates() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: const RoundedRectangleBorder(),
        backgroundColor: cardBg,
        title: const Text(
          'Reset starter templates?',
          style: TextStyle(fontWeight: FontWeight.w800, color: textDark),
        ),
        content: const Text(
          'Restores built-in starter rules (switched off by default). Your custom rules stay untouched.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CANCEL'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('RESET'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    await _ruleService.resetStarterTemplates();
    await _loadRules();
    _showMessage('Starter templates restored');
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), shape: const RoundedRectangleBorder()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeCount = _rules.where((r) => r.enabled).length;

    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        title: const Text(
          'Smart Rules',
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
            tooltip: 'Create rule',
            icon: const Icon(Icons.add_rounded, color: heroGreen, size: 26),
            onPressed: _navigateToAddRule,
          ),
          PopupMenuButton<String>(
            color: cardBg,
            shape: const RoundedRectangleBorder(),
            onSelected: (value) {
              switch (value) {
                case 'run_all':
                  _openBatchSheet();
                case 'history':
                  _openHistorySheet();
                case 'export':
                  _exportRules();
                case 'import':
                  _importRules();
                case 'reset':
                  _resetStarterTemplates();
              }
            },
            itemBuilder: (ctx) => [
              if (activeCount > 0)
                const PopupMenuItem(
                  value: 'run_all',
                  child: Text('Run All Active Rules on Past'),
                ),
              const PopupMenuItem(
                value: 'history',
                child: Text('Rule History Log'),
              ),
              const PopupMenuItem(
                value: 'export',
                child: Text('Export Custom Rules (.json)'),
              ),
              const PopupMenuItem(
                value: 'import',
                child: Text('Import Rules (.json)'),
              ),
              const PopupMenuItem(
                value: 'reset',
                child: Text('Reset Starter Templates'),
              ),
            ],
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: heroGreen))
          : _rules.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.rule_folder_outlined,
                      size: 54,
                      color: textMuted,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'No automation rules defined',
                      style: TextStyle(
                        color: textDark,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Automatically categorize, rename, tag, or block SMS & push transactions.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: textMuted, fontSize: 13),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: _navigateToAddRule,
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('CREATE FIRST RULE'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: heroGreen,
                        foregroundColor: Colors.white,
                        shape: const RoundedRectangleBorder(),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 84),
              itemCount: _rules.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: sageTint,
                      border: Border.all(
                        color: heroGreen.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '$activeCount active · ${_rules.length} total\nHigher priority rules win field conflicts.',
                            style: const TextStyle(
                              fontSize: 12,
                              color: heroGreen,
                              fontWeight: FontWeight.w600,
                              height: 1.35,
                            ),
                          ),
                        ),
                        if (activeCount > 0)
                          OutlinedButton(
                            onPressed: () => _openBatchSheet(),
                            style: OutlinedButton.styleFrom(
                              backgroundColor: cardBg,
                              foregroundColor: heroGreen,
                              side: const BorderSide(color: heroGreen),
                              shape: const RoundedRectangleBorder(),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                            ),
                            child: const Text(
                              'RUN ALL',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 11,
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                }
                final rule = _rules[index - 1];
                return _buildRuleCard(rule);
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _navigateToAddRule,
        backgroundColor: heroGreen,
        foregroundColor: Colors.white,
        shape: const RoundedRectangleBorder(),
        icon: const Icon(Icons.add),
        label: const Text(
          'NEW RULE',
          style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 0.5),
        ),
      ),
    );
  }

  Widget _buildRuleCard(Rule rule) {
    final usedCount = rule.id != null ? (_usageCounts[rule.id!] ?? 0) : 0;
    final isBlock = rule.hasBlockAction;

    IconData badgeIcon = Icons.rule_rounded;
    if (isBlock) {
      badgeIcon = Icons.block_rounded;
    } else if (rule.actions.isNotEmpty) {
      final first = rule.actions.first;
      badgeIcon = switch (first.field) {
        RuleField.category when first.actionType == RuleActionType.set =>
          CategoryIcons.getIcon(first.value),
        RuleField.merchant => Icons.storefront_outlined,
        RuleField.tags => Icons.label_outline,
        RuleField.description => Icons.notes_rounded,
        RuleField.type ||
        RuleField.transferFromAccount ||
        RuleField.transferToAccount => Icons.swap_horiz_rounded,
        RuleField.bankName => Icons.account_balance_outlined,
        RuleField.isRecurring => Icons.repeat_rounded,
        _ => Icons.rule_rounded,
      };
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        border: Border.all(
          color: rule.enabled
              ? borderColor
              : borderColor.withValues(alpha: 0.7),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                color: rule.enabled
                    ? (isBlock ? errorRed.withValues(alpha: 0.12) : sageTint)
                    : canvasBg,
                alignment: Alignment.center,
                child: Icon(
                  badgeIcon,
                  size: 20,
                  color: rule.enabled
                      ? (isBlock ? errorRed : heroGreen)
                      : textMuted,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      rule.name,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: rule.enabled ? textDark : textMuted,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      [
                        'Used $usedCount ${usedCount == 1 ? 'time' : 'times'}',
                        'Priority ${rule.priority}',
                        if (rule.isSystemTemplate) 'Starter',
                      ].join(' · '),
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: textMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: rule.enabled,
                activeTrackColor: heroGreen,
                onChanged: (val) => _toggleRule(rule, val),
              ),
            ],
          ),
          if (rule.description != null &&
              rule.description!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              rule.description!,
              style: const TextStyle(fontSize: 12.5, color: textMuted),
            ),
          ],
          const SizedBox(height: 10),
          _buildClauseStrip(
            tag: 'WHEN',
            tagBg: textMuted,
            text: RuleFormatter.describeConditions(rule.conditions),
          ),
          const SizedBox(height: 6),
          _buildClauseStrip(
            tag: 'THEN',
            tagBg: rule.enabled ? (isBlock ? errorRed : heroGreen) : textMuted,
            text: RuleFormatter.describeActions(rule.actions),
            emphasize: rule.enabled,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              TextButton.icon(
                onPressed: () => _openBatchSheet(rule: rule),
                icon: const Icon(Icons.play_arrow_outlined, size: 16),
                label: const Text(
                  'PREVIEW & APPLY',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: heroGreen,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 32),
                ),
              ),
              TextButton.icon(
                onPressed: () => _editRule(rule),
                icon: const Icon(Icons.edit_outlined, size: 15),
                label: const Text(
                  'EDIT',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: textDark,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 32),
                ),
              ),
              TextButton.icon(
                onPressed: () => _duplicateRule(rule),
                icon: const Icon(Icons.copy_outlined, size: 15),
                label: const Text(
                  'DUPLICATE',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: textDark,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 32),
                ),
              ),
              if (usedCount > 0)
                TextButton.icon(
                  onPressed: () => _openHistorySheet(rule: rule),
                  icon: const Icon(Icons.history, size: 15),
                  label: const Text(
                    'HISTORY',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: saffronAccent,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 32),
                  ),
                ),
              if (!rule.isSystemTemplate)
                TextButton.icon(
                  onPressed: () => _deleteRule(rule),
                  icon: const Icon(Icons.delete_outline, size: 15),
                  label: const Text(
                    'DELETE',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: errorRed,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 32),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildClauseStrip({
    required String tag,
    required Color tagBg,
    required String text,
    bool emphasize = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: canvasBg,
        border: Border.all(color: borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            color: tagBg,
            child: Text(
              tag,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.6,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: emphasize ? FontWeight.w700 : FontWeight.w500,
                color: textDark,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _navigateToAddRule() async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => AddRuleScreen(ruleService: _ruleService, dbHelper: _db),
      ),
    );
    if (result == true) {
      await _loadRules();
    }
  }
}

class _RuleBatchSheet extends StatefulWidget {
  final Rule? rule;
  final RuleBatchService batchService;
  final VoidCallback? onApplied;

  const _RuleBatchSheet({
    required this.rule,
    required this.batchService,
    this.onApplied,
  });

  @override
  State<_RuleBatchSheet> createState() => _RuleBatchSheetState();
}

class _RuleBatchSheetState extends State<_RuleBatchSheet> {
  static const canvasBg = Color(0xFFF5F2EB);
  static const heroGreen = Color(0xFF14532D);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);
  static const errorRed = Color(0xFFDC2626);

  bool _loading = true;
  bool _applying = false;
  int _processed = 0;
  int _total = 0;
  RuleDryRunResult? _dryRun;
  RuleBatchResult? _result;

  @override
  void initState() {
    super.initState();
    _runPreview();
  }

  Future<void> _runPreview() async {
    setState(() {
      _loading = true;
      _result = null;
    });
    final dry = widget.rule != null
        ? await widget.batchService.previewRule(widget.rule!, maxSamples: 5)
        : await widget.batchService.previewAllActiveRules(maxSamples: 5);
    if (!mounted) return;
    setState(() {
      _dryRun = dry;
      _loading = false;
    });
  }

  Future<void> _apply({required bool onlyUncategorized}) async {
    setState(() {
      _applying = true;
      _processed = 0;
      _total = _dryRun?.totalScanned ?? 0;
    });
    final res = await widget.batchService.applyToPast(
      rule: widget.rule?.copyWith(enabled: true),
      onlyUncategorized: onlyUncategorized,
      onProgress: (done, total) {
        if (mounted) {
          setState(() {
            _processed = done;
            _total = total;
          });
        }
      },
    );
    if (!mounted) return;
    if (res.totalUpdated > 0 || res.totalDeleted > 0) {
      widget.onApplied?.call();
    }
    setState(() {
      _applying = false;
      _result = res;
    });
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.rule != null
        ? 'Apply "${widget.rule!.name}"'
        : 'Run All Active Rules';

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          20 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: textDark,
              ),
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Column(
                  children: [
                    CircularProgressIndicator(color: heroGreen),
                    SizedBox(height: 12),
                    Text(
                      'Scanning past transactions (dry run)...',
                      style: TextStyle(fontSize: 12.5, color: textMuted),
                    ),
                  ],
                ),
              )
            else if (_applying)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Column(
                  children: [
                    LinearProgressIndicator(
                      color: heroGreen,
                      backgroundColor: borderColor,
                      value: _total > 0 ? _processed / _total : null,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Processing $_processed of $_total transactions...',
                      style: const TextStyle(fontSize: 12.5, color: textMuted),
                    ),
                  ],
                ),
              )
            else if (_result != null) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: canvasBg,
                  border: Border.all(color: heroGreen),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'BATCH COMPLETE',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: heroGreen,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Scanned: ${_result!.totalProcessed}',
                      style: const TextStyle(fontSize: 13, color: textDark),
                    ),
                    Text(
                      'Updated: ${_result!.totalUpdated}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: heroGreen,
                      ),
                    ),
                    if (_result!.totalDeleted > 0)
                      Text(
                        'Blocked & Removed: ${_result!.totalDeleted}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: errorRed,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              ElevatedButton(
                onPressed: () => Navigator.pop(context, true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: heroGreen,
                  foregroundColor: Colors.white,
                  shape: const RoundedRectangleBorder(),
                ),
                child: const Text('DONE'),
              ),
            ] else if (_dryRun != null) ...[
              Text(
                'Scanned ${_dryRun!.totalScanned} live transactions · ${_dryRun!.totalWouldUpdate} to update'
                '${_dryRun!.totalWouldBlock > 0 ? ' · ${_dryRun!.totalWouldBlock} to block' : ''}',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: textDark,
                ),
              ),
              const SizedBox(height: 10),
              if (_dryRun!.totalMatched == 0)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: canvasBg,
                    border: Border.all(color: borderColor),
                  ),
                  child: const Text(
                    'No past transactions would be changed by this rule.',
                    style: TextStyle(color: textMuted, fontSize: 13),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 260),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _dryRun!.samples.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (_, idx) {
                      final diff = _dryRun!.samples[idx];
                      final orig = diff.original;
                      final mod = diff.modified;
                      return Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: diff.isBlock
                              ? errorRed.withValues(alpha: 0.08)
                              : canvasBg,
                          border: Border.all(
                            color: diff.isBlock ? errorRed : borderColor,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${orig.merchantName} · ₹${orig.amount.toStringAsFixed(orig.amount.truncateToDouble() == orig.amount ? 0 : 2)}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: textDark,
                              ),
                            ),
                            const SizedBox(height: 3),
                            if (diff.isBlock)
                              const Text(
                                'WOULD BLOCK (soft-delete from active list)',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: errorRed,
                                ),
                              )
                            else if (mod != null) ...[
                              if (orig.category != mod.category)
                                Text(
                                  'Category: ${orig.category} -> ${mod.category}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: heroGreen,
                                  ),
                                ),
                              if (orig.merchantName != mod.merchantName)
                                Text(
                                  'Merchant: ${orig.merchantName} -> ${mod.merchantName}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: heroGreen,
                                  ),
                                ),
                              if (orig.type != mod.type)
                                Text(
                                  'Type: ${orig.type.name} -> ${mod.type.name}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: heroGreen,
                                  ),
                                ),
                              if (orig.description != mod.description)
                                Text(
                                  'Note: ${orig.description ?? 'none'} -> ${mod.description ?? 'none'}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: heroGreen,
                                  ),
                                ),
                              if (diff.tagChanges.isNotEmpty)
                                Text(
                                  'Tags: ${diff.tagChanges.join(', ')}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: heroGreen,
                                  ),
                                ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                ),
              const SizedBox(height: 14),
              if (_dryRun!.totalMatched > 0) ...[
                OutlinedButton(
                  onPressed: () => _apply(onlyUncategorized: true),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: heroGreen,
                    side: const BorderSide(color: heroGreen),
                    shape: const RoundedRectangleBorder(),
                  ),
                  child: const Text(
                    'APPLY TO UNCATEGORIZED ONLY',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                  ),
                ),
                const SizedBox(height: 8),
                ElevatedButton(
                  onPressed: () => _apply(onlyUncategorized: false),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: heroGreen,
                    foregroundColor: Colors.white,
                    shape: const RoundedRectangleBorder(),
                  ),
                  child: const Text(
                    'APPLY TO ALL MATCHING',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                  ),
                ),
              ] else
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('CLOSE'),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RuleHistorySheet extends StatefulWidget {
  final Rule? rule;
  final DatabaseHelper db;

  const _RuleHistorySheet({required this.rule, required this.db});

  @override
  State<_RuleHistorySheet> createState() => _RuleHistorySheetState();
}

class _RuleHistorySheetState extends State<_RuleHistorySheet> {
  static const canvasBg = Color(0xFFF5F2EB);
  static const heroGreen = Color(0xFF14532D);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);

  List<RuleApplicationRecord> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await widget.db.getRuleApplications(
      ruleId: widget.rule?.id,
      limit: 50,
    );
    if (!mounted) return;
    setState(() {
      _items = rows.map(RuleApplicationRecord.fromMap).toList();
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.rule != null
        ? 'History · ${widget.rule!.name}'
        : 'Rule History Log';

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: textDark,
                    ),
                  ),
                ),
                if (_items.isNotEmpty)
                  TextButton(
                    onPressed: () async {
                      await widget.db.clearRuleApplications(
                        ruleId: widget.rule?.id,
                      );
                      await _load();
                    },
                    child: const Text('CLEAR'),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(
                  child: CircularProgressIndicator(color: heroGreen),
                ),
              )
            else if (_items.isEmpty)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: canvasBg,
                  border: Border.all(color: borderColor),
                ),
                child: const Text(
                  'No rule executions recorded yet.',
                  style: TextStyle(fontSize: 13, color: textMuted),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 340),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, idx) {
                    final rec = _items[idx];
                    final changes = rec.fieldsModified
                        .map(
                          (m) => m.field == RuleField.tags
                              ? '${m.actionType == RuleActionType.addTag ? '+' : '-'}${m.newValue}'
                              : '${RuleFormatter.fieldLabel(m.field)}: ${m.oldValue ?? 'none'} -> ${m.newValue ?? ''}',
                        )
                        .join(' · ');
                    return Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: canvasBg,
                        border: Border.all(color: borderColor),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  rec.ruleName,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: textDark,
                                  ),
                                ),
                              ),
                              Text(
                                DateFormat(
                                  'd MMM, h:mm a',
                                ).format(rec.appliedAt),
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: textMuted,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            changes,
                            style: const TextStyle(
                              fontSize: 12,
                              color: heroGreen,
                              fontWeight: FontWeight.w600,
                            ),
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
  }
}
