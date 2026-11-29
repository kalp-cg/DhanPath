import 'package:flutter/material.dart';
import '../services/rule_service.dart';

class AddRuleScreen extends StatefulWidget {
  const AddRuleScreen({super.key});

  @override
  State<AddRuleScreen> createState() => _AddRuleScreenState();
}

class _AddRuleScreenState extends State<AddRuleScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();

  final List<RuleCondition> _conditions = [];
  final List<RuleAction> _actions = [];

  String _condField = 'merchant';
  String _condOp = 'contains';
  final _condValueController = TextEditingController();

  String _actionType = 'set_category';
  final _actionValueController = TextEditingController();

  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        title: const Text(
          'Create Rule',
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
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: ElevatedButton(
              onPressed: _saveRule,
              style: ElevatedButton.styleFrom(
                backgroundColor: heroGreen,
                foregroundColor: Colors.white,
                shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                elevation: 0,
              ),
              child: const Text(
                'SAVE RULE',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, letterSpacing: 0.5),
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                controller: _nameController,
                style: const TextStyle(color: textDark),
                decoration: const InputDecoration(
                  labelText: 'Rule Name',
                  hintText: 'e.g. Starbucks to Coffee',
                  labelStyle: TextStyle(color: textMuted),
                  border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.zero,
                    borderSide: BorderSide(color: heroGreen),
                  ),
                ),
                validator: (val) =>
                    val == null || val.isEmpty ? 'Required' : null,
              ),
              const SizedBox(height: 24),

              _buildSectionHeader('IF TRANSACTION MATCHES...'),
              ..._conditions.map((c) => _buildConditionItem(c)),
              const SizedBox(height: 8),
              _buildAddConditionForm(),

              const SizedBox(height: 24),

              _buildSectionHeader('THEN PERFORM ACTIONS...'),
              ..._actions.map((a) => _buildActionItem(a)),
              const SizedBox(height: 8),
              _buildAddActionForm(),

              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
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

  Widget _buildConditionItem(RuleCondition c) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: cardBg,
        border: Border.all(color: borderColor, width: 1.0),
      ),
      child: ListTile(
        title: Text(
          '${c.field} ${c.operator} "${c.value}"',
          style: const TextStyle(fontWeight: FontWeight.w600, color: textDark, fontSize: 14),
        ),
        trailing: IconButton(
          icon: const Icon(Icons.close_rounded, color: textMuted, size: 18),
          onPressed: () => setState(() => _conditions.remove(c)),
        ),
        dense: true,
      ),
    );
  }

  Widget _buildActionItem(RuleAction a) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: cardBg,
        border: Border.all(color: borderColor, width: 1.0),
      ),
      child: ListTile(
        title: Text(
          '${a.type.replaceAll('_', ' ')}: "${a.value}"',
          style: const TextStyle(fontWeight: FontWeight.w600, color: textDark, fontSize: 14),
        ),
        trailing: IconButton(
          icon: const Icon(Icons.close_rounded, color: textMuted, size: 18),
          onPressed: () => setState(() => _actions.remove(a)),
        ),
        dense: true,
      ),
    );
  }

  Widget _buildAddConditionForm() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        border: Border.all(color: borderColor, width: 1.0),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _condField,
                  dropdownColor: cardBg,
                  decoration: const InputDecoration(
                    labelText: 'Field',
                    labelStyle: TextStyle(color: textMuted, fontSize: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.zero,
                      borderSide: BorderSide(color: heroGreen),
                    ),
                    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'merchant', child: Text('Merchant', style: TextStyle(color: textDark))),
                    DropdownMenuItem(value: 'amount', child: Text('Amount', style: TextStyle(color: textDark))),
                    DropdownMenuItem(value: 'body', child: Text('Body', style: TextStyle(color: textDark))),
                    DropdownMenuItem(value: 'bank', child: Text('Bank', style: TextStyle(color: textDark))),
                  ],
                  onChanged: (v) => setState(() => _condField = v!),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _condOp,
                  dropdownColor: cardBg,
                  decoration: const InputDecoration(
                    labelText: 'Operator',
                    labelStyle: TextStyle(color: textMuted, fontSize: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.zero,
                      borderSide: BorderSide(color: heroGreen),
                    ),
                    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'contains', child: Text('Contains', style: TextStyle(color: textDark))),
                    DropdownMenuItem(value: 'equals', child: Text('Equals', style: TextStyle(color: textDark))),
                    DropdownMenuItem(value: 'startsWith', child: Text('Starts With', style: TextStyle(color: textDark))),
                    DropdownMenuItem(value: 'gt', child: Text('>', style: TextStyle(color: textDark))),
                    DropdownMenuItem(value: 'lt', child: Text('<', style: TextStyle(color: textDark))),
                  ],
                  onChanged: (v) => setState(() => _condOp = v!),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _condValueController,
                  style: const TextStyle(color: textDark),
                  decoration: const InputDecoration(
                    hintText: 'Value to match',
                    hintStyle: TextStyle(color: textMuted, fontSize: 13),
                    border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.zero,
                      borderSide: BorderSide(color: heroGreen),
                    ),
                    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: heroGreen,
                  foregroundColor: Colors.white,
                  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
                onPressed: () {
                  if (_condValueController.text.isNotEmpty) {
                    setState(() {
                      _conditions.add(
                        RuleCondition(
                          field: _condField,
                          operator: _condOp,
                          value: _condValueController.text,
                        ),
                      );
                      _condValueController.clear();
                    });
                  }
                },
                child: const Text('ADD', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAddActionForm() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        border: Border.all(color: borderColor, width: 1.0),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: DropdownButtonFormField<String>(
              value: _actionType,
              dropdownColor: cardBg,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Action',
                labelStyle: TextStyle(color: textMuted, fontSize: 12),
                border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.zero,
                  borderSide: BorderSide(color: heroGreen),
                ),
                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              ),
              items: const [
                DropdownMenuItem(value: 'set_category', child: Text('Set Category', style: TextStyle(color: textDark, fontSize: 13))),
                DropdownMenuItem(value: 'set_description', child: Text('Set Desc', style: TextStyle(color: textDark, fontSize: 13))),
              ],
              onChanged: (v) => setState(() => _actionType = v!),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: TextField(
              controller: _actionValueController,
              style: const TextStyle(color: textDark),
              decoration: const InputDecoration(
                hintText: 'Action value',
                hintStyle: TextStyle(color: textMuted, fontSize: 13),
                border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.zero,
                  borderSide: BorderSide(color: heroGreen),
                ),
                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              ),
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: heroGreen,
              foregroundColor: Colors.white,
              shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            ),
            onPressed: () {
              if (_actionValueController.text.isNotEmpty) {
                setState(() {
                  _actions.add(
                    RuleAction(
                      type: _actionType,
                      value: _actionValueController.text,
                    ),
                  );
                  _actionValueController.clear();
                });
              }
            },
            child: const Text('ADD', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  Future<void> _saveRule() async {
    if (_formKey.currentState!.validate()) {
      if (_conditions.isEmpty || _actions.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Add at least one condition and action'),
          ),
        );
        return;
      }

      final rule = Rule(
        name: _nameController.text,
        conditions: _conditions,
        actions: _actions,
        enabled: true,
        priority: 1,
      );

      await RuleService().addRule(rule);
      if (mounted) Navigator.pop(context, true);
    }
  }
}
