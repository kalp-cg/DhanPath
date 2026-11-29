import 'package:flutter/material.dart';
import '../services/rule_service.dart';
import 'add_rule_screen.dart';

class RulesScreen extends StatefulWidget {
  const RulesScreen({super.key});

  @override
  State<RulesScreen> createState() => _RulesScreenState();
}

class _RulesScreenState extends State<RulesScreen> {
  final RuleService _ruleService = RuleService();
  List<Rule> _rules = [];
  bool _isLoading = true;

  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);

  @override
  void initState() {
    super.initState();
    _loadRules();
  }

  Future<void> _loadRules() async {
    final rules = await _ruleService.getRules();
    if (mounted) {
      setState(() {
        _rules = rules;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        title: const Text(
          'Automation Rules',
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
            onPressed: _navigateToAddRule,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: heroGreen))
          : _rules.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.rule_folder_outlined, size: 54, color: textMuted),
                  const SizedBox(height: 16),
                  const Text(
                    'No automation rules defined',
                    style: TextStyle(color: textMuted, fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: _navigateToAddRule,
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('CREATE FIRST RULE'),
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
              itemCount: _rules.length,
              itemBuilder: (context, index) {
                final rule = _rules[index];
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: cardBg,
                    border: Border.all(color: borderColor, width: 1.0),
                  ),
                  child: ExpansionTile(
                    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
                    collapsedShape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
                    title: Text(
                      rule.name,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: textDark),
                    ),
                    subtitle: Text(
                      '${rule.conditions.length} conditions • ${rule.actions.length} actions',
                      style: const TextStyle(color: textMuted, fontSize: 12),
                    ),
                    leading: Switch(
                      value: rule.enabled,
                      activeColor: heroGreen,
                      onChanged: (val) => _toggleRule(rule, val),
                    ),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Divider(color: borderColor),
                            const Text(
                              'CONDITIONS:',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 11,
                                color: textMuted,
                                letterSpacing: 0.8,
                              ),
                            ),
                            ...rule.conditions.map(
                              (c) => Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  '• ${c.field} ${c.operator} "${c.value}"',
                                  style: const TextStyle(fontSize: 13, color: textDark),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'ACTIONS:',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 11,
                                color: textMuted,
                                letterSpacing: 0.8,
                              ),
                            ),
                            ...rule.actions.map(
                              (a) => Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  '• ${a.type.replaceAll('_', ' ')}: "${a.value}"',
                                  style: const TextStyle(fontSize: 13, color: textDark),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                TextButton.icon(
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                    color: Color(0xFFDC2626),
                                    size: 18,
                                  ),
                                  label: const Text(
                                    'DELETE',
                                    style: TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.w700),
                                  ),
                                  onPressed: () => _deleteRule(rule),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }

  Future<void> _toggleRule(Rule rule, bool enabled) async {
    final updated = Rule(
      id: rule.id,
      name: rule.name,
      priority: rule.priority,
      enabled: enabled,
      conditions: rule.conditions,
      actions: rule.actions,
    );
    await _ruleService.updateRule(updated);
    _loadRules();
  }

  Future<void> _deleteRule(Rule rule) async {
    if (rule.id == null) return;
    await _ruleService.deleteRule(rule.id!);
    _loadRules();
  }

  void _navigateToAddRule() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AddRuleScreen()),
    );
    if (result == true) {
      _loadRules();
    }
  }
}
