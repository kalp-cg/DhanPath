import 'dart:convert';
import '../core/categories.dart';
import '../models/rule_models.dart';

class DecodedRuleSet {
  final List<Rule> rules;
  final int duplicatedInFile;

  const DecodedRuleSet({
    required this.rules,
    this.duplicatedInFile = 0,
  });
}

/// Portable, human-readable JSON import/export for automation rules.
///
/// Supports both DhanPath rule exports and PennyWise v1 JSON exports
/// (`{ "version": 1, "rules": [...] }`) so users can exchange rule packs cleanly.
class RuleSharingCodec {
  RuleSharingCodec._();

  static const int currentVersion = 1;
  static const int maxFileBytes = 1024 * 1024; // 1 MB guard
  static const String fileExtension = 'json';

  static List<Rule> exportable(List<Rule> rules) =>
      rules.where((r) => !r.isSystemTemplate).toList();

  static String encode(List<Rule> rules) {
    final items = [...exportable(rules)]
      ..sort((a, b) {
        final ca = a.createdAt;
        final cb = b.createdAt;
        if (ca != null && cb != null) {
          final cmp = ca.compareTo(cb);
          if (cmp != 0) return cmp;
        }
        return (a.id ?? 0).compareTo(b.id ?? 0);
      });

    final payload = {
      'version': currentVersion,
      'app': 'DhanPath',
      'rules': items.map(_encodeRule).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  static Map<String, dynamic> _encodeRule(Rule rule) => {
    'name': rule.name,
    'description': rule.description,
    'priority': rule.priority,
    'conditions': rule.conditions
        .map(
          (c) => {
            'field': RuleField.toPortableName(c.field),
            'operator': RuleOperator.toPortableName(c.operator),
            'value': c.value,
            'logicalOperator': c.logicalOperator,
          },
        )
        .toList(),
    'actions': rule.actions
        .map(
          (a) => {
            'field': RuleField.toPortableName(a.field),
            'actionType': RuleActionType.toPortableName(a.actionType),
            'value': a.value,
          },
        )
        .toList(),
    'isActive': rule.enabled,
  };

  /// Decodes and validates every rule atomically. Throws [FormatException]
  /// with a clear user-facing explanation if invalid.
  static DecodedRuleSet decode(String text) {
    final bytes = utf8.encode(text);
    if (bytes.length > maxFileBytes) {
      throw const FormatException('That file is too large to be a rules file.');
    }

    final dynamic raw;
    try {
      raw = jsonDecode(text);
    } catch (_) {
      throw const FormatException("This doesn't look like a valid rules JSON file.");
    }

    if (raw is! Map<String, dynamic>) {
      throw const FormatException("This doesn't look like a valid rules JSON file.");
    }

    final version = raw['version'];
    if (version is num && version.toInt() > currentVersion) {
      throw const FormatException(
        'This rules file was made by a newer version of DhanPath.',
      );
    }

    final rawRules = raw['rules'];
    if (rawRules is! List) {
      throw const FormatException('No rules list found in this file.');
    }

    final baseTime = DateTime.now().subtract(
      Duration(seconds: rawRules.isNotEmpty ? rawRules.length - 1 : 0),
    );
    final parsed = <Rule>[];

    for (var i = 0; i < rawRules.length; i++) {
      final entry = rawRules[i];
      if (entry is! Map) {
        throw const FormatException('At least one rule entry is malformed.');
      }
      final map = Map<String, dynamic>.from(entry);
      final name = (map['name'] ?? '').toString().trim();
      final descRaw = map['description']?.toString().trim();
      final description = (descRaw == null || descRaw.isEmpty) ? null : descRaw;
      final priority = (map['priority'] as num?)?.toInt() ?? 10;
      final enabled = map['isActive'] is bool
          ? (map['isActive'] as bool)
          : (map['enabled'] is bool ? map['enabled'] as bool : true);

      final rawConds = map['conditions'];
      final rawActs = map['actions'];
      if (rawConds is! List || rawActs is! List) {
        throw const FormatException(
          'At least one rule in this file is missing conditions or actions.',
        );
      }

      final conditions = rawConds
          .whereType<Map>()
          .map((e) => RuleCondition.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      final actions = rawActs.whereType<Map>().map((e) {
        final action = RuleAction.fromJson(Map<String, dynamic>.from(e));
        if (action.field == RuleField.category &&
            action.actionType == RuleActionType.set &&
            action.value.trim().isNotEmpty) {
          return action.copyWith(value: Categories.normalize(action.value));
        }
        return action;
      }).toList();

      parsed.add(
        Rule(
          name: name,
          description: description,
          priority: priority,
          enabled: enabled,
          isSystemTemplate: false,
          conditions: conditions,
          actions: actions,
          createdAt: baseTime.add(Duration(seconds: i)),
          updatedAt: DateTime.now(),
        ),
      );
    }

    final invalidCount = parsed.where((r) => !r.validate()).length;
    if (invalidCount > 0) {
      throw FormatException(
        invalidCount == 1
            ? '1 rule in this file is incomplete or invalid, so nothing was imported.'
            : '$invalidCount rules in this file are incomplete or invalid, so nothing was imported.',
      );
    }

    final seenNames = <String>{};
    final deduped = <Rule>[];
    for (final rule in parsed) {
      final key = rule.name.toLowerCase();
      if (seenNames.add(key)) {
        deduped.add(rule);
      }
    }

    if (deduped.isEmpty) {
      throw const FormatException('No rules found in this file.');
    }

    return DecodedRuleSet(
      rules: deduped,
      duplicatedInFile: parsed.length - deduped.length,
    );
  }
}
