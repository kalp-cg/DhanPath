import 'package:flutter/material.dart';
import '../core/categories.dart';
import '../models/account_model.dart';
import '../services/database_helper.dart';
import '../services/rule_service.dart';
import '../services/rule_templates.dart';

class AddRuleScreen extends StatefulWidget {
  final Rule? existingRule;
  final bool isEditing;
  final RuleService? ruleService;
  final DatabaseHelper? dbHelper;

  const AddRuleScreen({
    super.key,
    this.existingRule,
    this.isEditing = false,
    this.ruleService,
    this.dbHelper,
  });

  @override
  State<AddRuleScreen> createState() => _AddRuleScreenState();
}

class _ConditionDraft {
  String field;
  String operator;
  String logicalOperator;
  final TextEditingController controller;

  _ConditionDraft({
    required this.field,
    required this.operator,
    String value = '',
    this.logicalOperator = RuleLogicalOperator.and,
  }) : controller = TextEditingController(text: value);

  RuleCondition toCondition() => RuleCondition(
    field: field,
    operator: operator,
    value: RuleOperator.valueLessOperators.contains(operator)
        ? ''
        : controller.text.trim(),
    logicalOperator: logicalOperator,
  );

  void dispose() => controller.dispose();
}

class _ActionDraft {
  String field;
  String actionType;
  final TextEditingController controller;

  _ActionDraft({
    required this.field,
    required this.actionType,
    String value = '',
  }) : controller = TextEditingController(text: value);

  RuleAction toAction() {
    if (actionType == RuleActionType.block) {
      return RuleAction(type: 'block');
    }
    return RuleAction(
      field: field,
      actionType: actionType,
      value: actionType == RuleActionType.clear
          ? ''
          : (field == RuleField.isRecurring ? 'true' : controller.text.trim()),
    );
  }

  void dispose() => controller.dispose();
}

class _AddRuleScreenState extends State<AddRuleScreen> {
  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const saffronAccent = Color(0xFFD97706);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);
  static const sageTint = Color(0xFFDEE7DF);
  static const errorRed = Color(0xFFDC2626);

  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _descController = TextEditingController();

  final List<_ConditionDraft> _conditions = [];
  final List<_ActionDraft> _actions = [];

  int _priority = 10;
  bool _isSaving = false;

  List<String> _categories = [...Categories.expense, Categories.income];
  List<Account> _accounts = const [];
  List<String> _tagSuggestions = const [
    'Tax Deductible',
    'Business',
    'Personal',
  ];

  RuleService get _ruleService => widget.ruleService ?? RuleService();
  DatabaseHelper get _db => widget.dbHelper ?? DatabaseHelper.instance;

  @override
  void initState() {
    super.initState();
    _initFromExistingOrDefault();
    _loadReferenceData();
  }

  void _initFromExistingOrDefault() {
    final existing = widget.existingRule;
    if (existing != null) {
      _nameController.text = widget.isEditing
          ? existing.name
          : '${existing.name} Copy';
      _descController.text = existing.description ?? '';
      _priority = existing.priority == 0 ? 10 : existing.priority;
      for (final c in existing.conditions) {
        _conditions.add(
          _ConditionDraft(
            field: c.field,
            operator: c.operator,
            value: c.value,
            logicalOperator: c.logicalOperator,
          ),
        );
      }
      for (final a in existing.actions) {
        _actions.add(
          _ActionDraft(
            field: a.field,
            actionType: a.actionType,
            value: a.value,
          ),
        );
      }
    }
    if (_conditions.isEmpty) {
      _conditions.add(
        _ConditionDraft(
          field: RuleField.merchant,
          operator: RuleOperator.contains,
        ),
      );
    }
    if (_actions.isEmpty) {
      _actions.add(
        _ActionDraft(
          field: RuleField.category,
          actionType: RuleActionType.set,
          value: Categories.expense.first,
        ),
      );
    }
  }

  Future<void> _loadReferenceData() async {
    try {
      final dbCategories = await _db.getCustomCategories();
      final dbAccounts = await _db.readAllAccounts();
      final dbTags = await _db.getAllExpenseTags();

      if (!mounted) return;
      setState(() {
        final catSet = <String>{
          ...Categories.expense,
          Categories.income,
          Categories.uncategorized,
          for (final row in dbCategories)
            if ((row['name'] ?? '').toString().trim().isNotEmpty)
              Categories.normalize(row['name'].toString()),
        };
        _categories = catSet.toList();
        _accounts = dbAccounts.map(Account.fromMap).toList();
        final tagSet = <String>{
          'Tax Deductible',
          'Business',
          'Personal',
          for (final row in dbTags)
            if ((row['name'] ?? '').toString().trim().isNotEmpty)
              row['name'].toString().trim(),
        };
        _tagSuggestions = tagSet.toList();
      });
    } catch (_) {
      // Fall back cleanly to built-in defaults in isolated tests without full DB
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    for (final c in _conditions) {
      c.dispose();
    }
    for (final a in _actions) {
      a.dispose();
    }
    super.dispose();
  }

  void _disposeLater(Iterable<TextEditingController> ctrls) {
    final list = ctrls.toList();
    if (list.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final c in list) {
        c.dispose();
      }
    });
  }

  void _applyPreset(Rule preset) {
    final removedCtrls = <TextEditingController>[
      for (final c in _conditions) c.controller,
      for (final a in _actions) a.controller,
    ];
    setState(() {
      _nameController.text = preset.name;
      _descController.text = preset.description ?? '';
      _priority = preset.priority;

      _conditions.clear();
      for (final c in preset.conditions) {
        _conditions.add(
          _ConditionDraft(
            field: c.field,
            operator: c.operator,
            value: c.value,
            logicalOperator: c.logicalOperator,
          ),
        );
      }

      _actions.clear();
      for (final a in preset.actions) {
        _actions.add(
          _ActionDraft(
            field: a.field,
            actionType: a.actionType,
            value: a.value,
          ),
        );
      }
    });
    _disposeLater(removedCtrls);
  }

  bool get _hasBlockAction =>
      _actions.any((a) => a.actionType == RuleActionType.block);

  Future<void> _switchActionType(_ActionDraft draft, String nextType) async {
    if (nextType == RuleActionType.block && _actions.length > 1) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: const RoundedRectangleBorder(),
          backgroundColor: cardBg,
          title: const Text(
            'Switch to Block rule?',
            style: TextStyle(fontWeight: FontWeight.w800, color: textDark),
          ),
          content: const Text(
            'Blocking prevents matching transactions from being saved, so other actions on this rule will be removed.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('CANCEL'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: TextButton.styleFrom(foregroundColor: errorRed),
              child: const Text('SWITCH TO BLOCK'),
            ),
          ],
        ),
      );
      if (confirm != true || !mounted) return;
      final removedCtrls = [
        for (final other in _actions)
          if (!identical(other, draft)) other.controller,
      ];
      setState(() {
        _actions
          ..clear()
          ..add(draft);
        draft.actionType = RuleActionType.block;
        draft.field = RuleField.category;
        draft.controller.clear();
      });
      _disposeLater(removedCtrls);
      return;
    }

    setState(() {
      draft.actionType = nextType;
      if (nextType == RuleActionType.block) {
        draft.controller.clear();
        return;
      }
      if (nextType == RuleActionType.addTag ||
          nextType == RuleActionType.removeTag) {
        draft.field = RuleField.tags;
        if (draft.controller.text.trim().isEmpty &&
            _tagSuggestions.isNotEmpty) {
          draft.controller.text = _tagSuggestions.first;
        }
      } else {
        if (draft.field == RuleField.tags ||
            !supportedActionTypesForField(draft.field).contains(nextType)) {
          final matchingField = RuleField.actionFields.firstWhere(
            (f) => supportedActionTypesForField(f).contains(nextType),
            orElse: () => RuleField.category,
          );
          if (draft.field != matchingField) {
            draft.field = matchingField;
            draft.controller.clear();
            if (matchingField == RuleField.category && _categories.isNotEmpty) {
              draft.controller.text = _categories.first;
            } else if (matchingField == RuleField.type) {
              draft.controller.text = 'expense';
            } else if (matchingField == RuleField.isRecurring) {
              draft.controller.text = 'true';
            } else if ((matchingField == RuleField.bankName ||
                    matchingField == RuleField.transferFromAccount ||
                    matchingField == RuleField.transferToAccount) &&
                _accounts.isNotEmpty) {
              final a = _accounts.first;
              draft.controller.text = formatRuleAccountKey(
                a.bankName,
                a.accountNumber,
              );
            }
          }
        }
      }
    });
  }

  Future<void> _saveRule() async {
    if (_isSaving) return;
    if (!_formKey.currentState!.validate()) return;

    final builtConditions = _conditions.map((c) => c.toCondition()).toList();
    final builtActions = _actions.map((a) => a.toAction()).toList();

    for (var i = 0; i < builtConditions.length; i++) {
      if (!builtConditions[i].validate()) {
        _showMessage(
          'Condition #${i + 1} (${RuleFormatter.fieldLabel(builtConditions[i].field)}) needs a valid value.',
        );
        return;
      }
    }
    for (var i = 0; i < builtActions.length; i++) {
      if (!builtActions[i].validate()) {
        _showMessage(
          'Action #${i + 1} (${RuleFormatter.fieldLabel(builtActions[i].field)}) needs a valid value.',
        );
        return;
      }
    }

    setState(() => _isSaving = true);
    try {
      final existing = widget.isEditing ? widget.existingRule : null;
      final descText = _descController.text.trim();
      final rule = Rule(
        id: existing?.id,
        name: _nameController.text.trim(),
        description: descText.isEmpty ? null : descText,
        priority: _priority,
        enabled: existing?.enabled ?? true,
        isSystemTemplate: existing?.isSystemTemplate ?? false,
        conditions: builtConditions,
        actions: builtActions,
        createdAt: existing?.createdAt,
      );

      if (widget.isEditing && existing?.id != null) {
        await _ruleService.updateRule(rule);
      } else {
        await _ruleService.addRule(rule);
      }
      if (mounted) Navigator.pop(context, true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showMessage(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), shape: const RoundedRectangleBorder()),
    );
  }

  InputDecoration _inputDecoration(String label, {String? hint}) =>
      InputDecoration(
        labelText: label,
        hintText: hint,
        filled: true,
        fillColor: cardBg,
        labelStyle: const TextStyle(color: textMuted, fontSize: 12),
        hintStyle: const TextStyle(color: textMuted, fontSize: 13),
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
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final screenTitle = widget.isEditing
        ? 'Edit Rule'
        : (widget.existingRule != null ? 'Duplicate Rule' : 'Create Rule');

    final previewConditions = _conditions.map((c) => c.toCondition()).toList();
    final previewActions = _actions.map((a) => a.toAction()).toList();

    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        title: Text(
          screenTitle,
          style: const TextStyle(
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
          onPressed: _isSaving ? null : () => Navigator.pop(context),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: ElevatedButton(
              onPressed: _isSaving ? null : _saveRule,
              style: ElevatedButton.styleFrom(
                backgroundColor: heroGreen,
                foregroundColor: Colors.white,
                shape: const RoundedRectangleBorder(),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                elevation: 0,
              ),
              child: Text(
                _isSaving ? 'SAVING...' : 'SAVE RULE',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!widget.isEditing) ...[
                _buildSectionHeader('QUICK PRESETS'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: RuleTemplates.editorPresets().map((preset) {
                    return OutlinedButton(
                      onPressed: () => _applyPreset(preset),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: cardBg,
                        foregroundColor: heroGreen,
                        side: const BorderSide(color: borderColor),
                        shape: const RoundedRectangleBorder(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        minimumSize: const Size(0, 34),
                      ),
                      child: Text(
                        preset.name,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
              ],

              // ── Live Plain-English Rule Preview ──
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: sageTint,
                  border: Border.all(color: heroGreen.withValues(alpha: 0.35)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'LIVE RULE PREVIEW',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                        color: heroGreen,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'WHEN: ${RuleFormatter.describeConditions(previewConditions)}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: textDark,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'THEN: ${RuleFormatter.describeActions(previewActions)}',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: _hasBlockAction ? errorRed : heroGreen,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // ── Rule Name & Description ──
              TextFormField(
                controller: _nameController,
                style: const TextStyle(color: textDark),
                decoration: _inputDecoration(
                  'Rule Name',
                  hint: 'e.g. Late Night Swiggy to Food',
                ),
                validator: (val) =>
                    (val ?? '').trim().isEmpty ? 'Rule name is required' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _descController,
                style: const TextStyle(color: textDark),
                maxLines: 2,
                decoration: _inputDecoration(
                  'Description (optional)',
                  hint: 'Short note explaining why this rule exists',
                ),
              ),
              const SizedBox(height: 16),

              // ── Priority Selector ──
              _buildSectionHeader('PRIORITY (HIGHER WINS OVER LOWER)'),
              Row(
                children: [
                  for (final (label, val) in const [
                    ('Low (1)', 1),
                    ('Normal (10)', 10),
                    ('High (20)', 20),
                    ('Top (50)', 50),
                  ]) ...[
                    Expanded(
                      child: InkWell(
                        onTap: () => setState(() => _priority = val),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: _priority == val ? heroGreen : cardBg,
                            border: Border.all(
                              color: _priority == val ? heroGreen : borderColor,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: _priority == val ? Colors.white : textDark,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (val != 50) const SizedBox(width: 6),
                  ],
                ],
              ),
              const SizedBox(height: 24),

              // ── Conditions Section ──
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildSectionHeader('WHEN TRANSACTION MATCHES...'),
                  TextButton.icon(
                    onPressed: () {
                      setState(() {
                        _conditions.add(
                          _ConditionDraft(
                            field: RuleField.amount,
                            operator: RuleOperator.lessThan,
                            logicalOperator: RuleLogicalOperator.and,
                          ),
                        );
                      });
                    },
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text(
                      'ADD CONDITION',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 11,
                      ),
                    ),
                    style: TextButton.styleFrom(foregroundColor: heroGreen),
                  ),
                ],
              ),
              for (var i = 0; i < _conditions.length; i++) ...[
                if (i > 0) _buildLogicalJoiner(_conditions[i]),
                _buildConditionCard(_conditions[i], i),
              ],
              const SizedBox(height: 20),

              // ── Actions Section ──
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildSectionHeader('THEN PERFORM ACTIONS...'),
                  if (!_hasBlockAction)
                    TextButton.icon(
                      onPressed: () {
                        setState(() {
                          _actions.add(
                            _ActionDraft(
                              field: RuleField.tags,
                              actionType: RuleActionType.addTag,
                              value: _tagSuggestions.first,
                            ),
                          );
                        });
                      },
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text(
                        'ADD ACTION',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 11,
                        ),
                      ),
                      style: TextButton.styleFrom(foregroundColor: heroGreen),
                    ),
                ],
              ),
              for (var i = 0; i < _actions.length; i++)
                _buildActionCard(_actions[i], i),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: textMuted,
          letterSpacing: 0.8,
        ),
      ),
    );
  }

  Widget _buildLogicalJoiner(_ConditionDraft draft) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          for (final op in const [
            RuleLogicalOperator.and,
            RuleLogicalOperator.or,
          ]) ...[
            InkWell(
              onTap: () => setState(() => draft.logicalOperator = op),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: draft.logicalOperator == op ? saffronAccent : cardBg,
                  border: Border.all(
                    color: draft.logicalOperator == op
                        ? saffronAccent
                        : borderColor,
                  ),
                ),
                child: Text(
                  op,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: draft.logicalOperator == op
                        ? Colors.white
                        : textDark,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
          const Text(
            'with previous conditions',
            style: TextStyle(fontSize: 11, color: textMuted),
          ),
        ],
      ),
    );
  }

  Widget _buildConditionCard(_ConditionDraft draft, int index) {
    final validOps = supportedOperatorsForField(draft.field);
    if (!validOps.contains(draft.operator) && validOps.isNotEmpty) {
      draft.operator = validOps.first;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cardBg,
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'CONDITION ${index + 1}',
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: textMuted,
                  letterSpacing: 0.6,
                ),
              ),
              const Spacer(),
              if (_conditions.length > 1)
                InkWell(
                  onTap: () {
                    late _ConditionDraft removed;
                    setState(() {
                      removed = _conditions.removeAt(index);
                    });
                    _disposeLater([removed.controller]);
                  },
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(Icons.close, size: 18, color: textMuted),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  key: ValueKey('cond_field_${index}_${draft.field}'),
                  initialValue: draft.field,
                  isExpanded: true,
                  dropdownColor: cardBg,
                  decoration: _inputDecoration('Field'),
                  items: RuleField.conditionFields
                      .map(
                        (f) => DropdownMenuItem(
                          value: f,
                          child: Text(
                            RuleFormatter.fieldLabel(f),
                            style: const TextStyle(
                              fontSize: 13,
                              color: textDark,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (nextField) {
                    if (nextField == null) return;
                    setState(() {
                      draft.field = nextField;
                      final ops = supportedOperatorsForField(nextField);
                      draft.operator = ops.first;
                      draft.controller.clear();
                      if (nextField == RuleField.type) {
                        draft.controller.text = 'expense';
                      } else if (nextField == RuleField.category) {
                        draft.controller.text = _categories.first;
                      } else if (nextField == RuleField.account &&
                          _accounts.isNotEmpty) {
                        final a = _accounts.first;
                        draft.controller.text = formatRuleAccountKey(
                          a.bankName,
                          a.accountNumber,
                        );
                      }
                    });
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<String>(
                  key: ValueKey(
                    'cond_op_${index}_${draft.field}_${draft.operator}',
                  ),
                  initialValue: draft.operator,
                  isExpanded: true,
                  dropdownColor: cardBg,
                  decoration: _inputDecoration('Operator'),
                  items: validOps
                      .map(
                        (op) => DropdownMenuItem(
                          value: op,
                          child: Text(
                            RuleFormatter.operatorLabel(draft.field, op),
                            style: const TextStyle(
                              fontSize: 13,
                              color: textDark,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (nextOp) {
                    if (nextOp == null) return;
                    setState(() => draft.operator = nextOp);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _buildConditionValueInput(draft),
        ],
      ),
    );
  }

  Widget _buildConditionValueInput(_ConditionDraft draft) {
    if (RuleOperator.valueLessOperators.contains(draft.operator)) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: canvasBg,
          border: Border.all(color: borderColor),
        ),
        child: const Text(
          'No value needed for empty/non-empty check.',
          style: TextStyle(fontSize: 12, color: textMuted),
        ),
      );
    }

    switch (draft.field) {
      case RuleField.type:
        if (draft.operator == RuleOperator.equals ||
            draft.operator == RuleOperator.notEquals) {
          const types = [
            'expense',
            'income',
            'credit',
            'transfer',
            'investment',
          ];
          final current = types.contains(draft.controller.text.toLowerCase())
              ? draft.controller.text.toLowerCase()
              : 'expense';
          if (draft.controller.text != current) {
            draft.controller.text = current;
          }
          return DropdownButtonFormField<String>(
            key: ValueKey('cond_type_${draft.controller.text}'),
            initialValue: current,
            dropdownColor: cardBg,
            decoration: _inputDecoration('Transaction Type'),
            items: types
                .map(
                  (t) => DropdownMenuItem(
                    value: t,
                    child: Text(
                      t[0].toUpperCase() + t.substring(1),
                      style: const TextStyle(color: textDark),
                    ),
                  ),
                )
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => draft.controller.text = v);
            },
          );
        }
        return _textValueField(
          draft,
          label: 'Types (comma-separated)',
          hint: 'expense, credit',
        );

      case RuleField.category:
        if (draft.operator == RuleOperator.equals ||
            draft.operator == RuleOperator.notEquals) {
          final current = _categories.contains(draft.controller.text)
              ? draft.controller.text
              : _categories.first;
          if (draft.controller.text.isEmpty) {
            draft.controller.text = current;
          }
          return DropdownButtonFormField<String>(
            key: ValueKey('cond_cat_${draft.controller.text}'),
            initialValue: _categories.contains(draft.controller.text)
                ? draft.controller.text
                : null,
            dropdownColor: cardBg,
            decoration: _inputDecoration('Category'),
            items: _categories
                .map(
                  (c) => DropdownMenuItem(
                    value: c,
                    child: Text(c, style: const TextStyle(color: textDark)),
                  ),
                )
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => draft.controller.text = v);
            },
          );
        }
        return _textValueField(draft, label: 'Category', hint: 'Food & Dining');

      case RuleField.account:
        if (_accounts.isNotEmpty) {
          final items = _accounts
              .map(
                (a) => (
                  key: formatRuleAccountKey(a.bankName, a.accountNumber),
                  label:
                      '${a.bankName} • XX${shortAccountNumber(a.accountNumber)}',
                ),
              )
              .toList();
          final currentKey = items.any((i) => i.key == draft.controller.text)
              ? draft.controller.text
              : items.first.key;
          if (draft.controller.text.isEmpty) {
            draft.controller.text = currentKey;
          }
          return DropdownButtonFormField<String>(
            key: ValueKey('cond_acct_${draft.controller.text}'),
            initialValue: items.any((i) => i.key == draft.controller.text)
                ? draft.controller.text
                : null,
            dropdownColor: cardBg,
            decoration: _inputDecoration('Bank Account'),
            items: items
                .map(
                  (i) => DropdownMenuItem(
                    value: i.key,
                    child: Text(
                      i.label,
                      style: const TextStyle(color: textDark),
                    ),
                  ),
                )
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => draft.controller.text = v);
            },
          );
        }
        return _textValueField(
          draft,
          label: 'Account (Bank||Last4)',
          hint: 'HDFC Bank||1234',
        );

      case RuleField.dayOfWeek:
        final selected = draft.controller.text
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toSet();
        final multi =
            draft.operator == RuleOperator.inList ||
            draft.operator == RuleOperator.notInList;
        return Wrap(
          spacing: 6,
          runSpacing: 6,
          children: RuleFormatter.dayNames.map((pair) {
            final isOn = selected.contains(pair.$1);
            return InkWell(
              onTap: () {
                setState(() {
                  if (multi) {
                    if (isOn) {
                      selected.remove(pair.$1);
                    } else {
                      selected.add(pair.$1);
                    }
                    final ordered = RuleFormatter.dayNames
                        .map((e) => e.$1)
                        .where(selected.contains)
                        .toList();
                    draft.controller.text = ordered.join(',');
                  } else {
                    draft.controller.text = pair.$1;
                  }
                });
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: isOn ? heroGreen : canvasBg,
                  border: Border.all(color: isOn ? heroGreen : borderColor),
                ),
                child: Text(
                  pair.$2,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isOn ? Colors.white : textDark,
                  ),
                ),
              ),
            );
          }).toList(),
        );

      case RuleField.time:
        return OutlinedButton.icon(
          onPressed: () async {
            final parts = draft.controller.text.split(':');
            final initial = TimeOfDay(
              hour: parts.length == 2 ? (int.tryParse(parts[0]) ?? 9) : 9,
              minute: parts.length == 2 ? (int.tryParse(parts[1]) ?? 0) : 0,
            );
            final picked = await showTimePicker(
              context: context,
              initialTime: initial,
            );
            if (picked != null && mounted) {
              setState(() {
                draft.controller.text =
                    '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
              });
            }
          },
          icon: const Icon(Icons.access_time, size: 18),
          label: Text(
            draft.controller.text.isEmpty
                ? 'Pick time (HH:mm)'
                : 'Selected: ${draft.controller.text}',
          ),
          style: OutlinedButton.styleFrom(
            backgroundColor: canvasBg,
            foregroundColor: textDark,
            side: const BorderSide(color: borderColor),
            shape: const RoundedRectangleBorder(),
            minimumSize: const Size(double.infinity, 46),
          ),
        );

      case RuleField.date:
        return OutlinedButton.icon(
          onPressed: () async {
            final initial =
                DateTime.tryParse(draft.controller.text) ?? DateTime.now();
            final picked = await showDatePicker(
              context: context,
              initialDate: initial,
              firstDate: DateTime(2015),
              lastDate: DateTime(2100),
            );
            if (picked != null && mounted) {
              setState(() {
                draft.controller.text =
                    '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
              });
            }
          },
          icon: const Icon(Icons.calendar_today_outlined, size: 18),
          label: Text(
            draft.controller.text.isEmpty
                ? 'Pick date (yyyy-MM-dd)'
                : 'Selected: ${draft.controller.text}',
          ),
          style: OutlinedButton.styleFrom(
            backgroundColor: canvasBg,
            foregroundColor: textDark,
            side: const BorderSide(color: borderColor),
            shape: const RoundedRectangleBorder(),
            minimumSize: const Size(double.infinity, 46),
          ),
        );

      case RuleField.amount:
        return _textValueField(
          draft,
          label: 'Amount',
          hint: 'e.g. 200',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        );

      case RuleField.hour:
        return _textValueField(
          draft,
          label: 'Hour (0-23)',
          hint: 'e.g. 22',
          keyboardType: TextInputType.number,
        );

      case RuleField.dayOfMonth:
        return _textValueField(
          draft,
          label: 'Day of month (1-31)',
          hint: draft.operator == RuleOperator.inList ? '1,15,30' : '15',
          keyboardType: TextInputType.number,
        );

      default:
        return _textValueField(
          draft,
          label: 'Value',
          hint: draft.operator == RuleOperator.regexMatches
              ? r'e.g. swiggy|zomato'
              : 'Enter text to match',
        );
    }
  }

  Widget _textValueField(
    _ConditionDraft draft, {
    required String label,
    String? hint,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return TextField(
      controller: draft.controller,
      keyboardType: keyboardType,
      style: const TextStyle(color: textDark),
      decoration: _inputDecoration(label, hint: hint),
      onChanged: (_) => setState(() {}),
    );
  }

  Widget _buildActionCard(_ActionDraft draft, int index) {
    final isBlock = draft.actionType == RuleActionType.block;
    final availableFields =
        (draft.actionType == RuleActionType.addTag ||
            draft.actionType == RuleActionType.removeTag)
        ? [RuleField.tags]
        : RuleField.actionFields.where((f) => f != RuleField.tags).toList();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cardBg,
        border: Border.all(
          color: isBlock ? errorRed.withValues(alpha: 0.4) : borderColor,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'ACTION ${index + 1}',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: isBlock ? errorRed : textMuted,
                  letterSpacing: 0.6,
                ),
              ),
              const Spacer(),
              if (_actions.length > 1)
                InkWell(
                  onTap: () {
                    late _ActionDraft removed;
                    setState(() {
                      removed = _actions.removeAt(index);
                    });
                    _disposeLater([removed.controller]);
                  },
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(Icons.close, size: 18, color: textMuted),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  key: ValueKey('act_type_${index}_${draft.actionType}'),
                  initialValue: draft.actionType,
                  isExpanded: true,
                  dropdownColor: cardBg,
                  decoration: _inputDecoration('Action Type'),
                  items:
                      const [
                            RuleActionType.set,
                            RuleActionType.append,
                            RuleActionType.prepend,
                            RuleActionType.clear,
                            RuleActionType.addTag,
                            RuleActionType.removeTag,
                            RuleActionType.block,
                          ]
                          .map(
                            (t) => DropdownMenuItem(
                              value: t,
                              child: Text(
                                RuleFormatter.actionTypeLabel(t),
                                style: TextStyle(
                                  fontSize: 13,
                                  color: t == RuleActionType.block
                                      ? errorRed
                                      : textDark,
                                  fontWeight: t == RuleActionType.block
                                      ? FontWeight.w700
                                      : FontWeight.normal,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                  onChanged: (nextType) {
                    if (nextType != null) {
                      _switchActionType(draft, nextType);
                    }
                  },
                ),
              ),
              if (!isBlock &&
                  draft.actionType != RuleActionType.addTag &&
                  draft.actionType != RuleActionType.removeTag) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: ValueKey(
                      'act_field_${index}_${draft.actionType}_${draft.field}',
                    ),
                    initialValue: availableFields.contains(draft.field)
                        ? draft.field
                        : availableFields.first,
                    isExpanded: true,
                    dropdownColor: cardBg,
                    decoration: _inputDecoration('Target Field'),
                    items: availableFields
                        .where(
                          (f) => supportedActionTypesForField(
                            f,
                          ).contains(draft.actionType),
                        )
                        .map(
                          (f) => DropdownMenuItem(
                            value: f,
                            child: Text(
                              RuleFormatter.fieldLabel(f),
                              style: const TextStyle(
                                fontSize: 13,
                                color: textDark,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (nextField) {
                      if (nextField == null) return;
                      setState(() {
                        draft.field = nextField;
                        draft.controller.clear();
                        if (nextField == RuleField.category) {
                          draft.controller.text = _categories.first;
                        } else if (nextField == RuleField.type) {
                          draft.controller.text = 'expense';
                        } else if (nextField == RuleField.isRecurring) {
                          draft.controller.text = 'true';
                        } else if ((nextField == RuleField.bankName ||
                                nextField == RuleField.transferFromAccount ||
                                nextField == RuleField.transferToAccount) &&
                            _accounts.isNotEmpty) {
                          final a = _accounts.first;
                          draft.controller.text = formatRuleAccountKey(
                            a.bankName,
                            a.accountNumber,
                          );
                        }
                      });
                    },
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          _buildActionValueInput(draft),
        ],
      ),
    );
  }

  Widget _buildActionValueInput(_ActionDraft draft) {
    if (draft.actionType == RuleActionType.block) {
      return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: errorRed.withValues(alpha: 0.08),
          border: Border.all(color: errorRed.withValues(alpha: 0.3)),
        ),
        child: const Text(
          'Matching SMS, push alerts, and statement rows will be blocked from saving automatically. Manual & voice entries remain unaffected.',
          style: TextStyle(
            fontSize: 12,
            color: errorRed,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

    if (draft.actionType == RuleActionType.clear) {
      return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: canvasBg,
          border: Border.all(color: borderColor),
        ),
        child: Text(
          'Will clear ${RuleFormatter.fieldLabel(draft.field)} when matched.',
          style: const TextStyle(fontSize: 12, color: textMuted),
        ),
      );
    }

    if (draft.field == RuleField.isRecurring) {
      return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: sageTint,
          border: Border.all(color: borderColor),
        ),
        child: const Text(
          'Will mark matching transactions as Recurring.',
          style: TextStyle(
            fontSize: 12,
            color: heroGreen,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

    if (draft.field == RuleField.tags) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: _tagSuggestions.map((tag) {
              final selected =
                  draft.controller.text.trim().toLowerCase() ==
                  tag.toLowerCase();
              return InkWell(
                onTap: () => setState(() => draft.controller.text = tag),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: selected ? heroGreen : canvasBg,
                    border: Border.all(
                      color: selected ? heroGreen : borderColor,
                    ),
                  ),
                  child: Text(
                    tag,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.white : textDark,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: draft.controller,
            style: const TextStyle(color: textDark),
            decoration: _inputDecoration(
              'Tag Name',
              hint: 'Select above or type a new tag name',
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
      );
    }

    if (draft.field == RuleField.category &&
        draft.actionType == RuleActionType.set) {
      return DropdownButtonFormField<String>(
        key: ValueKey('act_cat_${draft.controller.text}'),
        initialValue: _categories.contains(draft.controller.text)
            ? draft.controller.text
            : null,
        dropdownColor: cardBg,
        decoration: _inputDecoration('Category'),
        items: _categories
            .map(
              (c) => DropdownMenuItem(
                value: c,
                child: Text(c, style: const TextStyle(color: textDark)),
              ),
            )
            .toList(),
        onChanged: (v) {
          if (v != null) setState(() => draft.controller.text = v);
        },
      );
    }

    if (draft.field == RuleField.type) {
      const types = ['expense', 'income', 'credit', 'transfer', 'investment'];
      final current = types.contains(draft.controller.text.toLowerCase())
          ? draft.controller.text.toLowerCase()
          : 'expense';
      if (draft.controller.text != current) draft.controller.text = current;
      return DropdownButtonFormField<String>(
        key: ValueKey('act_type_val_${draft.controller.text}'),
        initialValue: current,
        dropdownColor: cardBg,
        decoration: _inputDecoration('Transaction Type'),
        items: types
            .map(
              (t) => DropdownMenuItem(
                value: t,
                child: Text(
                  t[0].toUpperCase() + t.substring(1),
                  style: const TextStyle(color: textDark),
                ),
              ),
            )
            .toList(),
        onChanged: (v) {
          if (v != null) setState(() => draft.controller.text = v);
        },
      );
    }

    if ((draft.field == RuleField.bankName ||
            draft.field == RuleField.transferFromAccount ||
            draft.field == RuleField.transferToAccount) &&
        _accounts.isNotEmpty) {
      final items = _accounts
          .map(
            (a) => (
              key: formatRuleAccountKey(a.bankName, a.accountNumber),
              label: '${a.bankName} • XX${shortAccountNumber(a.accountNumber)}',
            ),
          )
          .toList();
      if (draft.controller.text.isEmpty) {
        draft.controller.text = items.first.key;
      }
      return DropdownButtonFormField<String>(
        key: ValueKey('act_acct_${draft.controller.text}'),
        initialValue: items.any((i) => i.key == draft.controller.text)
            ? draft.controller.text
            : null,
        dropdownColor: cardBg,
        decoration: _inputDecoration('Select Account'),
        items: items
            .map(
              (i) => DropdownMenuItem(
                value: i.key,
                child: Text(i.label, style: const TextStyle(color: textDark)),
              ),
            )
            .toList(),
        onChanged: (v) {
          if (v != null) setState(() => draft.controller.text = v);
        },
      );
    }

    return TextField(
      controller: draft.controller,
      style: const TextStyle(color: textDark),
      decoration: _inputDecoration('Value', hint: 'Enter text'),
      onChanged: (_) => setState(() {}),
    );
  }
}
