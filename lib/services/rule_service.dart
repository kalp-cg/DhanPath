import 'dart:convert';
import 'package:sqflite/sqflite.dart' show Database;
import '../models/transaction_model.dart';
import 'database_helper.dart';
import '../core/categories.dart';

class RuleCondition {
  final String field; // 'merchant', 'body', 'amount', 'sender'
  final String
  operator; // 'contains', 'equals', 'startsWith', 'endsWith', 'gt', 'lt'
  final String value;

  RuleCondition({
    required this.field,
    required this.operator,
    required this.value,
  });

  Map<String, dynamic> toJson() => {
    'field': field,
    'operator': operator,
    'value': value,
  };
  factory RuleCondition.fromJson(Map<String, dynamic> json) => RuleCondition(
    field: json['field'],
    operator: json['operator'],
    value: json['value'],
  );
}

class RuleAction {
  final String
  type; // 'set_category', 'mark_as_investment', 'set_description', 'mark_as_transfer'
  final String value;

  RuleAction({required this.type, required this.value});

  Map<String, dynamic> toJson() => {'type': type, 'value': value};
  factory RuleAction.fromJson(Map<String, dynamic> json) =>
      RuleAction(type: json['type'], value: json['value']);
}

class Rule {
  final int? id;
  final String name;
  final int priority;
  final bool enabled;
  final List<RuleCondition> conditions;
  final List<RuleAction> actions;

  Rule({
    this.id,
    required this.name,
    this.priority = 0,
    this.enabled = true,
    required this.conditions,
    required this.actions,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'priority': priority,
      'enabled': enabled ? 1 : 0,
      'conditions': jsonEncode(conditions.map((e) => e.toJson()).toList()),
      'actions': jsonEncode(actions.map((e) => e.toJson()).toList()),
      'created_at': DateTime.now().toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
    };
  }

  factory Rule.fromMap(Map<String, dynamic> map) {
    return Rule(
      id: map['id'],
      name: map['name'],
      priority: map['priority'],
      enabled: map['enabled'] == 1,
      conditions: (jsonDecode(map['conditions']) as List)
          .map((e) => RuleCondition.fromJson(e))
          .toList(),
      actions: (jsonDecode(map['actions']) as List)
          .map((e) => RuleAction.fromJson(e))
          .toList(),
    );
  }
}

class RuleService {
  final DatabaseHelper _dbContext = DatabaseHelper.instance;

  // Rules are read on every incoming SMS/notification; a bulk inbox scan would
  // otherwise query the table once per message. Invalidated on every write,
  // and keyed to the Database instance so a backup restore (which closes and
  // reopens the DB) can never serve stale rules.
  static List<Rule>? _cache;
  static Object? _cacheDb;

  Future<List<Rule>> getRules() async {
    final db = await _dbContext.database;
    final cached = _cache;
    if (cached != null && identical(db, _cacheDb)) return cached;
    final List<Map<String, dynamic>> maps = await db.query(
      'rules',
      orderBy: 'priority DESC, id ASC',
    );
    _cacheDb = db;
    return _cache = List.unmodifiable(maps.map(Rule.fromMap));
  }

  Future<int> addRule(Rule rule) async {
    final db = await _dbContext.database;
    _cache = null;
    return await db.insert('rules', rule.toMap());
  }

  Future<int> updateRule(Rule rule) async {
    final db = await _dbContext.database;
    _cache = null;
    return await db.update(
      'rules',
      rule.toMap(),
      where: 'id = ?',
      whereArgs: [rule.id],
    );
  }

  Future<int> deleteRule(int id) async {
    final db = await _dbContext.database;
    _cache = null;
    return await db.delete('rules', where: 'id = ?', whereArgs: [id]);
  }

  /// Priority for rules learned from a recategorisation: above hand-made
  /// rules (default 1) because an exact merchant match is more specific.
  static const learnedRulePriority = 5;

  /// Number of other live transactions from [merchant] not yet in [category].
  Future<int> countRecategorisable(String merchant, String category) async {
    final db = await _dbContext.database;
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS n FROM transactions '
      'WHERE LOWER(TRIM(merchant_name)) = ? AND category != ? AND is_deleted = 0',
      [merchant.trim().toLowerCase(), category],
    );
    return (rows.first['n'] as num?)?.toInt() ?? 0;
  }

  /// Remember "[merchant] is always [category]": upserts an exact-match rule
  /// for future transactions and recategorises existing ones. Returns the
  /// number of transactions changed.
  Future<int> learnMerchantCategory(String merchant, String category) async {
    final db = await _dbContext.database;
    _cache = null;
    return learnMerchantCategoryIn(db, merchant, category);
  }

  static Future<int> learnMerchantCategoryIn(
    Database db,
    String merchant,
    String category,
  ) async {
    final m = merchant.trim();
    if (m.isEmpty || category.trim().isEmpty) return 0;
    final key = m.toLowerCase();
    final now = DateTime.now().toIso8601String();

    return db.transaction((txn) async {
      final rows = await txn.query('rules');
      Map<String, Object?>? existing;
      for (final row in rows) {
        final rule = Rule.fromMap(row);
        if (rule.conditions.length == 1 &&
            rule.conditions.first.field == 'merchant' &&
            rule.conditions.first.operator == 'equals' &&
            rule.conditions.first.value.trim().toLowerCase() == key &&
            rule.actions.every((a) => a.type == 'set_category')) {
          existing = row;
          break;
        }
      }

      final actions = jsonEncode([
        RuleAction(type: 'set_category', value: category).toJson(),
      ]);
      if (existing != null) {
        await txn.update(
          'rules',
          {'actions': actions, 'enabled': 1, 'updated_at': now},
          where: 'id = ?',
          whereArgs: [existing['id']],
        );
      } else {
        await txn.insert('rules', {
          'name': '$m is $category',
          'priority': learnedRulePriority,
          'enabled': 1,
          'conditions': jsonEncode([
            RuleCondition(field: 'merchant', operator: 'equals', value: m).toJson(),
          ]),
          'actions': actions,
          'created_at': now,
          'updated_at': now,
        });
      }

      return txn.update(
        'transactions',
        {'category': category},
        where: 'LOWER(TRIM(merchant_name)) = ? AND category != ? AND is_deleted = 0',
        whereArgs: [key, category],
      );
    });
  }

  /// Apply the user's rules to a transaction.
  /// Built-in merchant categorisation runs first (only when the parser left
  /// a placeholder), then the user's own rules, which always win.
  Future<Transaction> applyRules(Transaction transaction) async {
    final base = transaction.copyWith(
      category: Categories.resolve(
        current: transaction.category,
        merchant: transaction.merchantName,
        type: transaction.type,
      ),
    );
    return applyRulesTo(await getRules(), base);
  }

  /// Pure rule evaluation. [rules] must be sorted highest priority first.
  ///
  /// Conditions within a rule are ANDed. For each field a rule can set
  /// (category, description, type), the highest-priority matching rule wins.
  /// All other transaction fields are preserved unchanged.
  static Transaction applyRulesTo(List<Rule> rules, Transaction transaction) {
    String? category;
    String? description;
    TransactionType? type;

    for (final rule in rules) {
      if (!rule.enabled || rule.conditions.isEmpty) continue;
      if (!rule.conditions.every((c) => _checkCondition(c, transaction))) {
        continue;
      }
      for (final action in rule.actions) {
        switch (action.type) {
          case 'set_category':
            category ??= action.value;
          case 'mark_as_investment':
            category ??= 'Investment';
          case 'set_description':
            description ??= action.value;
          case 'mark_as_transfer':
            type ??= TransactionType.transfer;
        }
      }
    }

    return transaction.copyWith(
      category: category,
      description: (description != null && description.isNotEmpty)
          ? description
          : null,
      type: type,
    );
  }

  static bool _checkCondition(RuleCondition condition, Transaction tx) {
    String fieldValue = '';
    switch (condition.field) {
      case 'merchant':
        fieldValue = tx.merchantName;
        break;
      case 'body':
        fieldValue = tx.smsBody ?? '';
        break;
      case 'amount':
        fieldValue = tx.amount.toString();
        break;
      case 'bank':
        fieldValue = tx.bankName ?? '';
        break;
      default:
        return false;
    }

    final val = condition.value.trim().toLowerCase();
    final field = fieldValue.trim().toLowerCase();

    switch (condition.operator) {
      case 'contains':
        return field.contains(val);
      case 'equals':
        return field == val;
      case 'startsWith':
        return field.startsWith(val);
      case 'endsWith':
        return field.endsWith(val);
      case 'gt':
        final numF = double.tryParse(fieldValue) ?? 0;
        final numV = double.tryParse(condition.value) ?? 0;
        return numF > numV;
      case 'lt':
        final numF = double.tryParse(fieldValue) ?? 0;
        final numV = double.tryParse(condition.value) ?? 0;
        return numF < numV;
      default:
        return false;
    }
  }
}
