import 'dart:convert';
import '../core/categories.dart';
import '../models/transaction_model.dart';

/// Canonical field identifiers supported by [RuleEngine].
abstract final class RuleField {
  static const String amount = 'amount';
  static const String type = 'type';
  static const String category = 'category';
  static const String merchant = 'merchant';
  static const String description = 'description';
  static const String smsText = 'sms_text';
  static const String bankName = 'bank_name';
  static const String account = 'account';
  static const String time = 'time';
  static const String hour = 'hour';
  static const String dayOfWeek = 'day_of_week';
  static const String dayOfMonth = 'day_of_month';
  static const String date = 'date';

  // Action-only targets
  static const String tags = 'tags';
  static const String transferFromAccount = 'transfer_from_account';
  static const String transferToAccount = 'transfer_to_account';
  static const String isRecurring = 'is_recurring';
  static const String block = 'block';

  static const List<String> conditionFields = [
    merchant,
    amount,
    type,
    category,
    smsText,
    bankName,
    account,
    description,
    time,
    hour,
    dayOfWeek,
    dayOfMonth,
    date,
  ];

  static const List<String> actionFields = [
    category,
    merchant,
    description,
    type,
    tags,
    bankName,
    transferFromAccount,
    transferToAccount,
    isRecurring,
  ];

  static const Set<String> timeFields = {
    time,
    hour,
    dayOfWeek,
    dayOfMonth,
    date,
  };

  /// Normalizes DhanPath legacy names and PennyWise uppercase enum keys.
  static String normalize(String raw) {
    final clean = raw.trim().toLowerCase().replaceAll('-', '_').replaceAll(' ', '_');
    return switch (clean) {
      'body' || 'sms' => smsText,
      'narration' || 'note' => description,
      'bank' || 'sender' => bankName,
      'transaction_time' => time,
      'transaction_hour' => hour,
      'transaction_day_of_week' => dayOfWeek,
      'transaction_day_of_month' => dayOfMonth,
      'transaction_date' => date,
      'recurring' => isRecurring,
      _ => clean,
    };
  }

  /// Export key aligned with PennyWise JSON rule schema.
  static String toPortableName(String field) {
    return switch (normalize(field)) {
      amount => 'AMOUNT',
      type => 'TYPE',
      category => 'CATEGORY',
      merchant => 'MERCHANT',
      description => 'NARRATION',
      smsText => 'SMS_TEXT',
      bankName => 'BANK_NAME',
      account => 'ACCOUNT',
      time => 'TRANSACTION_TIME',
      hour => 'TRANSACTION_HOUR',
      dayOfWeek => 'TRANSACTION_DAY_OF_WEEK',
      dayOfMonth => 'TRANSACTION_DAY_OF_MONTH',
      date => 'TRANSACTION_DATE',
      tags => 'TAGS',
      transferFromAccount => 'TRANSFER_FROM_ACCOUNT',
      transferToAccount => 'TRANSFER_TO_ACCOUNT',
      isRecurring => 'IS_RECURRING',
      _ => field.toUpperCase(),
    };
  }
}

/// Canonical condition operators.
abstract final class RuleOperator {
  static const String equals = 'equals';
  static const String notEquals = 'not_equals';
  static const String contains = 'contains';
  static const String notContains = 'not_contains';
  static const String startsWith = 'starts_with';
  static const String endsWith = 'ends_with';
  static const String lessThan = 'less_than';
  static const String greaterThan = 'greater_than';
  static const String lessThanOrEqual = 'less_than_or_equal';
  static const String greaterThanOrEqual = 'greater_than_or_equal';
  static const String inList = 'in';
  static const String notInList = 'not_in';
  static const String regexMatches = 'regex_matches';
  static const String isEmpty = 'is_empty';
  static const String isNotEmpty = 'is_not_empty';

  static const Set<String> negativeOperators = {
    notEquals,
    notContains,
    notInList,
  };

  static const Set<String> valueLessOperators = {
    isEmpty,
    isNotEmpty,
  };

  static String normalize(String raw) {
    final clean = raw.trim().toLowerCase().replaceAll('-', '_').replaceAll(' ', '_');
    return switch (clean) {
      'startswith' => startsWith,
      'endswith' => endsWith,
      'gt' => greaterThan,
      'lt' => lessThan,
      'gte' => greaterThanOrEqual,
      'lte' => lessThanOrEqual,
      'eq' || '=' => equals,
      'neq' || '!=' => notEquals,
      '>' => greaterThan,
      '<' => lessThan,
      '>=' => greaterThanOrEqual,
      '<=' => lessThanOrEqual,
      _ => clean,
    };
  }

  static String toPortableName(String op) => normalize(op).toUpperCase();
}

/// Canonical action types.
abstract final class RuleActionType {
  static const String set = 'set';
  static const String append = 'append';
  static const String prepend = 'prepend';
  static const String clear = 'clear';
  static const String addTag = 'add_tag';
  static const String removeTag = 'remove_tag';
  static const String block = 'block';

  static String normalize(String raw) {
    final clean = raw.trim().toLowerCase().replaceAll('-', '_').replaceAll(' ', '_');
    return switch (clean) {
      'addtag' => addTag,
      'removetag' => removeTag,
      _ => clean,
    };
  }

  static String toPortableName(String actionType) => normalize(actionType).toUpperCase();
}

/// Canonical logical operators connecting conditions sequentially.
abstract final class RuleLogicalOperator {
  static const String and = 'AND';
  static const String or = 'OR';

  static String normalize(String? raw) =>
      raw?.trim().toUpperCase() == or ? or : and;
}

/// Valid operators for each condition field (single source of truth for UI + JSON import).
List<String> supportedOperatorsForField(String rawField) {
  final field = RuleField.normalize(rawField);
  return switch (field) {
    RuleField.amount => [
      RuleOperator.lessThan,
      RuleOperator.greaterThan,
      RuleOperator.lessThanOrEqual,
      RuleOperator.greaterThanOrEqual,
      RuleOperator.equals,
      RuleOperator.notEquals,
      RuleOperator.inList,
      RuleOperator.notInList,
    ],
    RuleField.type => [
      RuleOperator.equals,
      RuleOperator.notEquals,
      RuleOperator.inList,
      RuleOperator.notInList,
    ],
    RuleField.account => [
      RuleOperator.equals,
      RuleOperator.notEquals,
    ],
    RuleField.time => [
      RuleOperator.lessThan,
      RuleOperator.greaterThan,
      RuleOperator.greaterThanOrEqual,
      RuleOperator.lessThanOrEqual,
      RuleOperator.equals,
    ],
    RuleField.hour => [
      RuleOperator.equals,
      RuleOperator.lessThan,
      RuleOperator.greaterThan,
      RuleOperator.greaterThanOrEqual,
      RuleOperator.lessThanOrEqual,
      RuleOperator.inList,
      RuleOperator.notInList,
    ],
    RuleField.dayOfWeek => [
      RuleOperator.equals,
      RuleOperator.inList,
      RuleOperator.notEquals,
      RuleOperator.notInList,
    ],
    RuleField.dayOfMonth => [
      RuleOperator.equals,
      RuleOperator.inList,
      RuleOperator.notInList,
      RuleOperator.lessThan,
      RuleOperator.greaterThan,
      RuleOperator.lessThanOrEqual,
      RuleOperator.greaterThanOrEqual,
    ],
    RuleField.date => [
      RuleOperator.equals,
      RuleOperator.lessThan,
      RuleOperator.greaterThan,
      RuleOperator.lessThanOrEqual,
      RuleOperator.greaterThanOrEqual,
    ],
    RuleField.merchant ||
    RuleField.category ||
    RuleField.description ||
    RuleField.smsText ||
    RuleField.bankName => [
      RuleOperator.contains,
      RuleOperator.notContains,
      RuleOperator.equals,
      RuleOperator.notEquals,
      RuleOperator.startsWith,
      RuleOperator.endsWith,
      RuleOperator.regexMatches,
      RuleOperator.inList,
      RuleOperator.notInList,
      RuleOperator.isEmpty,
      RuleOperator.isNotEmpty,
    ],
    _ => const [],
  };
}

String defaultOperatorForField(String field) {
  final ops = supportedOperatorsForField(field);
  return ops.isNotEmpty ? ops.first : RuleOperator.contains;
}

/// Supported action types for each target field (excluding `BLOCK` which works standalone).
List<String> supportedActionTypesForField(String rawField) {
  final field = RuleField.normalize(rawField);
  return switch (field) {
    RuleField.category => [RuleActionType.set, RuleActionType.clear],
    RuleField.merchant || RuleField.description => [
      RuleActionType.set,
      RuleActionType.append,
      RuleActionType.prepend,
      RuleActionType.clear,
    ],
    RuleField.type => [RuleActionType.set],
    RuleField.bankName || RuleField.account => [RuleActionType.set, RuleActionType.clear],
    RuleField.tags => [RuleActionType.addTag, RuleActionType.removeTag],
    RuleField.transferFromAccount || RuleField.transferToAccount => [
      RuleActionType.set,
    ],
    RuleField.isRecurring => [RuleActionType.set],
    _ => const [],
  };
}

TransactionType? parseRuleTransactionType(String value) {
  final clean = value.trim().toLowerCase();
  for (final t in TransactionType.values) {
    if (t.name.toLowerCase() == clean) return t;
  }
  return null;
}

/// Parses a composite account key `"BankName||AccountNumber"` -> `(bank, number)`.
({String bankName, String accountNumber})? parseRuleAccountKey(String value) {
  final idx = value.indexOf('||');
  if (idx <= 0) return null;
  final bank = value.substring(0, idx).trim();
  final numPart = value.substring(idx + 2).trim();
  if (bank.isEmpty) return null;
  return (bankName: bank, accountNumber: numPart);
}

String formatRuleAccountKey(String bankName, String? accountNumber) {
  final trimmedNum = (accountNumber ?? '').trim();
  final shortNum = shortAccountNumber(trimmedNum);
  return '${bankName.trim()}||$shortNum';
}

/// Masked/digits-only account numbers collapse to last 4 digits (`XX1234` -> `1234`);
/// named wallets ("Cash", "Trip 2026") stay whole.
String shortAccountNumber(String accountNumber) {
  final clean = accountNumber.trim();
  if (clean.isEmpty) return '';
  final maskedDigits = RegExp(r'^[xX*\d\s-]*(\d{4})$').firstMatch(clean);
  if (maskedDigits != null) {
    return maskedDigits.group(1)!;
  }
  return clean;
}

class RuleCondition {
  final String field;
  final String operator;
  final String value;
  final String logicalOperator;

  RuleCondition({
    required String field,
    required String operator,
    required this.value,
    String logicalOperator = RuleLogicalOperator.and,
  }) : field = RuleField.normalize(field),
       operator = RuleOperator.normalize(operator),
       logicalOperator = RuleLogicalOperator.normalize(logicalOperator);

  bool validate() {
    final ops = supportedOperatorsForField(field);
    if (!ops.contains(operator)) return false;
    if (RuleOperator.valueLessOperators.contains(operator)) return true;

    final v = value.trim();
    if (v.isEmpty) return false;

    return switch (field) {
      RuleField.amount => switch (operator) {
        RuleOperator.inList || RuleOperator.notInList =>
          v.split(',').every((item) => double.tryParse(item.trim()) != null),
        _ => double.tryParse(v) != null,
      },
      RuleField.hour => switch (operator) {
        RuleOperator.inList || RuleOperator.notInList => v.split(',').every((p) {
          final h = int.tryParse(p.trim());
          return h != null && h >= 0 && h <= 23;
        }),
        _ => () {
          final h = int.tryParse(v);
          return h != null && h >= 0 && h <= 23;
        }(),
      },
      RuleField.time => RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(v),
      RuleField.dayOfWeek => switch (operator) {
        RuleOperator.inList || RuleOperator.notInList => v.split(',').every((p) {
          final d = int.tryParse(p.trim());
          return d != null && d >= 1 && d <= 7;
        }),
        _ => () {
          final d = int.tryParse(v);
          return d != null && d >= 1 && d <= 7;
        }(),
      },
      RuleField.dayOfMonth => switch (operator) {
        RuleOperator.inList || RuleOperator.notInList => v.split(',').every((p) {
          final d = int.tryParse(p.trim());
          return d != null && d >= 1 && d <= 31;
        }),
        _ => () {
          final d = int.tryParse(v);
          return d != null && d >= 1 && d <= 31;
        }(),
      },
      RuleField.date =>
        RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(v) && DateTime.tryParse(v) != null,
      RuleField.account => () {
        final parsed = parseRuleAccountKey(v);
        return parsed != null && parsed.accountNumber.isNotEmpty;
      }(),
      RuleField.type => switch (operator) {
        RuleOperator.inList || RuleOperator.notInList =>
          v.split(',').every((item) => parseRuleTransactionType(item) != null),
        _ => parseRuleTransactionType(v) != null,
      },
      _ when operator == RuleOperator.regexMatches => () {
        try {
          RegExp(v);
          return true;
        } catch (_) {
          return false;
        }
      }(),
      _ => true,
    };
  }

  RuleCondition copyWith({
    String? field,
    String? operator,
    String? value,
    String? logicalOperator,
  }) {
    return RuleCondition(
      field: field ?? this.field,
      operator: operator ?? this.operator,
      value: value ?? this.value,
      logicalOperator: logicalOperator ?? this.logicalOperator,
    );
  }

  Map<String, dynamic> toJson() => {
    'field': field,
    'operator': operator,
    'value': value,
    'logicalOperator': logicalOperator,
  };

  factory RuleCondition.fromJson(Map<String, dynamic> json) => RuleCondition(
    field: (json['field'] ?? '').toString(),
    operator: (json['operator'] ?? '').toString(),
    value: (json['value'] ?? '').toString(),
    logicalOperator:
        (json['logicalOperator'] ?? RuleLogicalOperator.and).toString(),
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RuleCondition &&
          field == other.field &&
          operator == other.operator &&
          value == other.value &&
          logicalOperator == other.logicalOperator;

  @override
  int get hashCode => Object.hash(field, operator, value, logicalOperator);
}

class RuleAction {
  final String field;
  final String actionType;
  final String value;

  /// Backwards-compatible legacy identifier (e.g. `'set_category'`, `'mark_as_transfer'`,
  /// `'block'`, `'add_tag'`).
  String get type {
    if (actionType == RuleActionType.block) return RuleActionType.block;
    if (field == RuleField.tags) return actionType;
    if (field == RuleField.type &&
        actionType == RuleActionType.set &&
        value.trim().toLowerCase() == 'transfer') {
      return 'mark_as_transfer';
    }
    return '${actionType}_$field';
  }

  RuleAction._({
    required this.field,
    required this.actionType,
    required this.value,
  });

  /// Constructs a rule action from either the modern `(field, actionType, value)`
  /// shape or legacy `(type, value)` shape (`'set_category'`, `'mark_as_transfer'`,
  /// `'mark_as_investment'`, `'set_description'`, etc.).
  factory RuleAction({
    String? type,
    String? field,
    String? actionType,
    String value = '',
  }) {
    if (field != null && actionType != null) {
      final normAct = RuleActionType.normalize(actionType);
      final rawNormField = RuleField.normalize(field);
      final normField = normAct == RuleActionType.block
          ? RuleField.category
          : (rawNormField == RuleField.account
              ? RuleField.bankName
              : rawNormField);
      return RuleAction._(
        field: normField,
        actionType: normAct,
        value: normAct == RuleActionType.block ? '' : value,
      );
    }

    final rawType = (type ?? '').trim().toLowerCase().replaceAll('-', '_');
    return switch (rawType) {
      'set_category' => RuleAction._(
        field: RuleField.category,
        actionType: RuleActionType.set,
        value: value,
      ),
      'clear_category' => RuleAction._(
        field: RuleField.category,
        actionType: RuleActionType.clear,
        value: '',
      ),
      'set_description' || 'set_narration' => RuleAction._(
        field: RuleField.description,
        actionType: RuleActionType.set,
        value: value,
      ),
      'append_description' => RuleAction._(
        field: RuleField.description,
        actionType: RuleActionType.append,
        value: value,
      ),
      'prepend_description' => RuleAction._(
        field: RuleField.description,
        actionType: RuleActionType.prepend,
        value: value,
      ),
      'clear_description' => RuleAction._(
        field: RuleField.description,
        actionType: RuleActionType.clear,
        value: '',
      ),
      'set_merchant' => RuleAction._(
        field: RuleField.merchant,
        actionType: RuleActionType.set,
        value: value,
      ),
      'append_merchant' => RuleAction._(
        field: RuleField.merchant,
        actionType: RuleActionType.append,
        value: value,
      ),
      'prepend_merchant' => RuleAction._(
        field: RuleField.merchant,
        actionType: RuleActionType.prepend,
        value: value,
      ),
      'clear_merchant' => RuleAction._(
        field: RuleField.merchant,
        actionType: RuleActionType.clear,
        value: '',
      ),
      'set_type' => RuleAction._(
        field: RuleField.type,
        actionType: RuleActionType.set,
        value: value,
      ),
      'mark_as_transfer' => RuleAction._(
        field: RuleField.type,
        actionType: RuleActionType.set,
        value: 'transfer',
      ),
      'mark_as_investment' => RuleAction._(
        field: RuleField.category,
        actionType: RuleActionType.set,
        value: 'Investment',
      ),
      'set_bank_name' || 'set_account' => RuleAction._(
        field: RuleField.bankName,
        actionType: RuleActionType.set,
        value: value,
      ),
      'clear_bank_name' => RuleAction._(
        field: RuleField.bankName,
        actionType: RuleActionType.clear,
        value: '',
      ),
      'set_transfer_from_account' || 'set_transfer_from' => RuleAction._(
        field: RuleField.transferFromAccount,
        actionType: RuleActionType.set,
        value: value,
      ),
      'set_transfer_to_account' || 'set_transfer_to' => RuleAction._(
        field: RuleField.transferToAccount,
        actionType: RuleActionType.set,
        value: value,
      ),
      'add_tag' => RuleAction._(
        field: RuleField.tags,
        actionType: RuleActionType.addTag,
        value: value,
      ),
      'remove_tag' => RuleAction._(
        field: RuleField.tags,
        actionType: RuleActionType.removeTag,
        value: value,
      ),
      'set_is_recurring' || 'mark_as_recurring' => RuleAction._(
        field: RuleField.isRecurring,
        actionType: RuleActionType.set,
        value: value.isEmpty ? 'true' : value,
      ),
      'block' || 'block_transaction' => RuleAction._(
        field: RuleField.category,
        actionType: RuleActionType.block,
        value: '',
      ),
      _ => RuleAction._(
        field: RuleField.normalize(field ?? RuleField.category),
        actionType: RuleActionType.normalize(actionType ?? RuleActionType.set),
        value: value,
      ),
    };
  }

  bool get isExecutable =>
      actionType == RuleActionType.block ||
      supportedActionTypesForField(field).contains(actionType);

  bool validate() {
    if (!isExecutable) return false;
    return switch (actionType) {
      RuleActionType.block => true,
      RuleActionType.clear => true,
      RuleActionType.set => switch (field) {
        RuleField.type => parseRuleTransactionType(value) != null,
        RuleField.transferFromAccount || RuleField.transferToAccount =>
          parseRuleAccountKey(value) != null,
        RuleField.isRecurring => true,
        _ => value.trim().isNotEmpty,
      },
      RuleActionType.append ||
      RuleActionType.prepend ||
      RuleActionType.addTag ||
      RuleActionType.removeTag => value.trim().isNotEmpty,
      _ => false,
    };
  }

  RuleAction copyWith({
    String? field,
    String? actionType,
    String? value,
  }) {
    return RuleAction(
      field: field ?? this.field,
      actionType: actionType ?? this.actionType,
      value: value ?? this.value,
    );
  }

  Map<String, dynamic> toJson() => {
    'type': type,
    'field': field,
    'actionType': actionType,
    'value': value,
  };

  factory RuleAction.fromJson(Map<String, dynamic> json) {
    final field = json['field']?.toString();
    final actionType = json['actionType']?.toString();
    final type = json['type']?.toString();
    final value = (json['value'] ?? '').toString();
    if (field != null && actionType != null) {
      return RuleAction(field: field, actionType: actionType, value: value);
    }
    return RuleAction(type: type, value: value);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RuleAction &&
          field == other.field &&
          actionType == other.actionType &&
          value == other.value;

  @override
  int get hashCode => Object.hash(field, actionType, value);
}

class Rule {
  final int? id;
  final String name;
  final String? description;
  final int priority;
  final bool enabled;
  final bool isSystemTemplate;
  final List<RuleCondition> conditions;
  final List<RuleAction> actions;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  Rule({
    this.id,
    required this.name,
    this.description,
    this.priority = 0,
    this.enabled = true,
    this.isSystemTemplate = false,
    required this.conditions,
    required this.actions,
    this.createdAt,
    this.updatedAt,
  });

  bool get hasBlockAction =>
      actions.any((a) => a.actionType == RuleActionType.block);

  bool validate() =>
      name.trim().isNotEmpty &&
      conditions.isNotEmpty &&
      actions.isNotEmpty &&
      conditions.every((c) => c.validate()) &&
      actions.every((a) => a.validate());

  Rule copyWith({
    int? id,
    String? name,
    String? description,
    int? priority,
    bool? enabled,
    bool? isSystemTemplate,
    List<RuleCondition>? conditions,
    List<RuleAction>? actions,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Rule(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      priority: priority ?? this.priority,
      enabled: enabled ?? this.enabled,
      isSystemTemplate: isSystemTemplate ?? this.isSystemTemplate,
      conditions: conditions ?? this.conditions,
      actions: actions ?? this.actions,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap({bool includeExtendedColumns = true}) {
    final now = DateTime.now().toIso8601String();
    final map = <String, dynamic>{
      'id': id,
      'name': name,
      'priority': priority,
      'enabled': enabled ? 1 : 0,
      'conditions': jsonEncode(conditions.map((e) => e.toJson()).toList()),
      'actions': jsonEncode(actions.map((e) => e.toJson()).toList()),
      'created_at': (createdAt ?? DateTime.now()).toIso8601String(),
      'updated_at': now,
    };
    if (includeExtendedColumns) {
      map['description'] = description;
      map['is_system_template'] = isSystemTemplate ? 1 : 0;
    }
    return map;
  }

  factory Rule.fromMap(Map<String, dynamic> map) {
    final rawConditions = map['conditions'] is String
        ? (jsonDecode(map['conditions'] as String) as List)
        : (map['conditions'] as List? ?? const []);
    final rawActions = map['actions'] is String
        ? (jsonDecode(map['actions'] as String) as List)
        : (map['actions'] as List? ?? const []);

    return Rule(
      id: (map['id'] as num?)?.toInt(),
      name: (map['name'] ?? '').toString(),
      description: map['description'] as String?,
      priority: (map['priority'] as num?)?.toInt() ?? 0,
      enabled: (map['enabled'] as num?)?.toInt() == 1,
      isSystemTemplate: (map['is_system_template'] as num?)?.toInt() == 1,
      conditions: rawConditions
          .whereType<Map>()
          .map((e) => RuleCondition.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      actions: rawActions
          .whereType<Map>()
          .map((e) => RuleAction.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      createdAt: map['created_at'] is String
          ? DateTime.tryParse(map['created_at'] as String)
          : null,
      updatedAt: map['updated_at'] is String
          ? DateTime.tryParse(map['updated_at'] as String)
          : null,
    );
  }
}

class FieldModification {
  final String field;
  final String actionType;
  final String? oldValue;
  final String? newValue;

  const FieldModification({
    required this.field,
    required this.actionType,
    this.oldValue,
    this.newValue,
  });

  Map<String, dynamic> toJson() => {
    'field': field,
    'actionType': actionType,
    'oldValue': oldValue,
    'newValue': newValue,
  };

  factory FieldModification.fromJson(Map<String, dynamic> json) =>
      FieldModification(
        field: (json['field'] ?? '').toString(),
        actionType: (json['actionType'] ?? '').toString(),
        oldValue: json['oldValue'] as String?,
        newValue: json['newValue'] as String?,
      );
}

class RuleApplicationRecord {
  final int? id;
  final int ruleId;
  final String ruleName;
  final int transactionId;
  final List<FieldModification> fieldsModified;
  final DateTime appliedAt;

  RuleApplicationRecord({
    this.id,
    required this.ruleId,
    required this.ruleName,
    required this.transactionId,
    required this.fieldsModified,
    DateTime? appliedAt,
  }) : appliedAt = appliedAt ?? DateTime.now();

  Map<String, dynamic> toMap() => {
    if (id != null) 'id': id,
    'rule_id': ruleId,
    'rule_name': ruleName,
    'transaction_id': transactionId,
    'fields_modified': jsonEncode(
      fieldsModified.map((e) => e.toJson()).toList(),
    ),
    'applied_at': appliedAt.toIso8601String(),
  };

  factory RuleApplicationRecord.fromMap(Map<String, dynamic> map) {
    final modsRaw = map['fields_modified'] is String
        ? (jsonDecode(map['fields_modified'] as String) as List)
        : const [];
    return RuleApplicationRecord(
      id: (map['id'] as num?)?.toInt(),
      ruleId: (map['rule_id'] as num).toInt(),
      ruleName: (map['rule_name'] ?? '').toString(),
      transactionId: (map['transaction_id'] as num).toInt(),
      fieldsModified: modsRaw
          .whereType<Map>()
          .map((e) => FieldModification.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      appliedAt:
          DateTime.tryParse((map['applied_at'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}

class RuleEvaluationResult {
  final Transaction transaction;
  final Rule? blockedByRule;
  final List<RuleApplicationRecord> applications;
  final List<String> tagsToAdd;
  final List<String> tagsToRemove;
  final bool accountMoved;

  const RuleEvaluationResult({
    required this.transaction,
    this.blockedByRule,
    this.applications = const [],
    this.tagsToAdd = const [],
    this.tagsToRemove = const [],
    this.accountMoved = false,
  });

  bool get isBlocked => blockedByRule != null;
  bool get hasTagChanges => tagsToAdd.isNotEmpty || tagsToRemove.isNotEmpty;
}

class RuleDiffSample {
  final Transaction original;
  final Transaction? modified;
  final bool isBlock;
  final List<String> tagChanges;

  const RuleDiffSample({
    required this.original,
    this.modified,
    this.isBlock = false,
    this.tagChanges = const [],
  });
}

class RuleDryRunResult {
  final int totalScanned;
  final int totalMatched;
  final int totalWouldBlock;
  final int totalWouldUpdate;
  final List<RuleDiffSample> samples;

  const RuleDryRunResult({
    required this.totalScanned,
    required this.totalMatched,
    required this.totalWouldBlock,
    required this.totalWouldUpdate,
    this.samples = const [],
  });
}

class RuleBatchResult {
  final int totalProcessed;
  final int totalUpdated;
  final int totalDeleted;
  final List<String> errors;

  const RuleBatchResult({
    required this.totalProcessed,
    required this.totalUpdated,
    this.totalDeleted = 0,
    this.errors = const [],
  });
}

/// Checks whether a category is empty or placeholder (`Uncategorized` / `Others`).
bool transactionAwaitsRuleCategory(Transaction tx) {
  final norm = Categories.normalize(tx.category);
  return norm == Categories.uncategorized || norm == Categories.others;
}
