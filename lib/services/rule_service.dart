import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' show Database, DatabaseExecutor;
import '../models/transaction_model.dart';
import 'database_helper.dart';
import 'rule_engine.dart';
import 'rule_sharing_codec.dart';
import 'rule_templates.dart';

export '../models/rule_models.dart';
export 'rule_engine.dart';

class RuleImportResult {
  final int importedCount;
  final int skippedExistingCount;
  final int duplicatedInFileCount;

  const RuleImportResult({
    required this.importedCount,
    required this.skippedExistingCount,
    required this.duplicatedInFileCount,
  });
}

class RuleService {
  static const String _starterSeededPrefKey = 'rules_starter_seeded_v1';

  final DatabaseHelper _dbContext;
  final RuleEngine _engine = RuleEngine.instance;

  RuleService({DatabaseHelper? dbContext})
      : _dbContext = dbContext ?? DatabaseHelper.instance;

  // Rules are read on every incoming SMS/notification; a bulk inbox scan would
  // otherwise query the table once per message. Invalidated on every write,
  // and keyed to the Database instance so a backup restore (which closes and
  // reopens the DB) can never serve stale rules.
  static List<Rule>? _cache;
  static Object? _cacheDb;

  void invalidateCache() {
    _cache = null;
  }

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

  Future<Rule?> getRuleById(int id) async {
    final rules = await getRules();
    for (final r in rules) {
      if (r.id == id) return r;
    }
    return null;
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

  Future<int> toggleRule(int id, bool enabled) async {
    final db = await _dbContext.database;
    _cache = null;
    return await db.update(
      'rules',
      {'enabled': enabled ? 1 : 0, 'updated_at': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteRule(int id) async {
    _cache = null;
    return await _dbContext.deleteRule(id);
  }

  Future<int> duplicateRule(Rule source) async {
    final copy = Rule(
      name: '${source.name} Copy',
      description: source.description,
      priority: source.priority,
      enabled: source.enabled,
      isSystemTemplate: false,
      conditions: List<RuleCondition>.from(source.conditions),
      actions: List<RuleAction>.from(source.actions),
    );
    return addRule(copy);
  }

  /// Priority for rules learned from a recategorisation: above default low rules
  /// because an exact merchant match is more specific.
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
            rule.conditions.first.field == RuleField.merchant &&
            rule.conditions.first.operator == RuleOperator.equals &&
            rule.conditions.first.value.trim().toLowerCase() == key &&
            rule.actions.every(
              (a) =>
                  a.field == RuleField.category &&
                  a.actionType == RuleActionType.set,
            )) {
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
            RuleCondition(
              field: RuleField.merchant,
              operator: RuleOperator.equals,
              value: m,
            ).toJson(),
          ]),
          'actions': actions,
          'created_at': now,
          'updated_at': now,
        });
      }

      return txn.update(
        'transactions',
        {'category': category},
        where:
            'LOWER(TRIM(merchant_name)) = ? AND category != ? AND is_deleted = 0',
        whereArgs: [key, category],
      );
    });
  }

  /// Apply the user's rules to a transaction cleanly (without blocking check).
  /// Built-in merchant categorisation runs first when placeholder, then user rules win.
  Future<Transaction> applyRules(Transaction transaction) async {
    final eval = await evaluateTransaction(
      transaction,
      allowBlock: false,
      resolveCategory: true,
    );
    return eval.transaction;
  }

  /// Full rule evaluation returning modified transaction, blocking decision,
  /// tag additions/removals, and `rule_applications` records.
  Future<RuleEvaluationResult> evaluateTransaction(
    Transaction transaction, {
    bool allowBlock = true,
    bool resolveCategory = true,
  }) async {
    final rules = await getRules();
    return _engine.evaluate(
      transaction,
      rules,
      resolveCategory: resolveCategory,
      allowBlock: allowBlock,
    );
  }

  /// Persists tag additions/removals and `rule_applications` after a row is inserted.
  Future<void> persistPostSaveEffects(
    int transactionId,
    RuleEvaluationResult eval, {
    DatabaseExecutor? executor,
  }) async {
    if (transactionId <= 0) return;

    if (eval.hasTagChanges) {
      await _dbContext.ensureAndApplyTagChanges(
        transactionId,
        add: eval.tagsToAdd,
        remove: eval.tagsToRemove,
        executor: executor,
      );
    }

    if (eval.applications.isNotEmpty) {
      final maps = eval.applications
          .where((a) => a.ruleId > 0)
          .map(
            (a) => RuleApplicationRecord(
              ruleId: a.ruleId,
              ruleName: a.ruleName,
              transactionId: transactionId,
              fieldsModified: a.fieldsModified,
              appliedAt: a.appliedAt,
            ).toMap(),
          )
          .toList();
      if (maps.isNotEmpty) {
        await _dbContext.insertRuleApplications(maps, executor: executor);
      }
    }
  }

  /// Pure rule evaluation. Kept synchronous for direct unit tests & callers.
  static Transaction applyRulesTo(List<Rule> rules, Transaction transaction) {
    return RuleEngine.instance
        .evaluate(transaction, rules, allowBlock: false)
        .transaction;
  }

  /// Seeds starter rule templates once per install if not yet seeded.
  Future<void> ensureStarterTemplatesSeeded() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_starterSeededPrefKey) == true) return;

    final existing = await getRules();
    if (existing.any((r) => r.isSystemTemplate)) {
      await prefs.setBool(_starterSeededPrefKey, true);
      return;
    }

    final db = await _dbContext.database;
    final existingNames = existing.map((r) => r.name.toLowerCase()).toSet();
    await db.transaction((txn) async {
      for (final template in RuleTemplates.defaultStarterTemplates()) {
        if (!existingNames.contains(template.name.toLowerCase())) {
          await txn.insert('rules', template.toMap());
        }
      }
    });
    _cache = null;
    await prefs.setBool(_starterSeededPrefKey, true);
  }

  /// Replaces system template rules with fresh defaults while leaving user rules intact.
  Future<void> resetStarterTemplates() async {
    final db = await _dbContext.database;
    final customNames = (await getRules())
        .where((r) => !r.isSystemTemplate)
        .map((r) => r.name.toLowerCase())
        .toSet();

    await db.transaction((txn) async {
      await txn.execute(
        'DELETE FROM rule_applications WHERE rule_id IN (SELECT id FROM rules WHERE is_system_template = 1)',
      );
      await txn.delete('rules', where: 'is_system_template = 1');
      for (final template in RuleTemplates.defaultStarterTemplates()) {
        if (!customNames.contains(template.name.toLowerCase())) {
          await txn.insert('rules', template.toMap());
        }
      }
    });
    _cache = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_starterSeededPrefKey, true);
  }

  Future<String> exportRulesJson() async {
    final rules = await getRules();
    return RuleSharingCodec.encode(rules);
  }

  Future<RuleImportResult> importRulesJson(String jsonText) async {
    final decoded = RuleSharingCodec.decode(jsonText);
    final existing = await getRules();
    final existingNames = existing.map((r) => r.name.trim().toLowerCase()).toSet();

    final toInsert = <Rule>[];
    var skippedExisting = 0;
    for (final r in decoded.rules) {
      if (existingNames.contains(r.name.trim().toLowerCase())) {
        skippedExisting++;
      } else {
        toInsert.add(r);
      }
    }

    if (toInsert.isNotEmpty) {
      final db = await _dbContext.database;
      await db.transaction((txn) async {
        for (final rule in toInsert) {
          await txn.insert('rules', rule.toMap());
        }
      });
      _cache = null;
    }

    return RuleImportResult(
      importedCount: toInsert.length,
      skippedExistingCount: skippedExisting,
      duplicatedInFileCount: decoded.duplicatedInFile,
    );
  }
}
