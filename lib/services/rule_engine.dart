import '../core/categories.dart';
import '../models/rule_models.dart';
import '../models/transaction_model.dart';

export '../models/rule_models.dart';

/// Pure, isolate-safe Smart Rules evaluation engine + human-readable clause formatter.
class RuleEngine {
  RuleEngine._();
  static final RuleEngine instance = RuleEngine._();

  final Map<String, RegExp> _regexCache = {};

  /// Returns active rules sorted from lowest priority to highest priority
  /// so higher-priority rules win any shared field, while tie-breakers apply
  /// in creation/id order.
  static List<Rule> sortLowToHigh(List<Rule> rules) {
    final active = rules
        .where((r) => r.enabled && r.conditions.isNotEmpty)
        .toList();
    active.sort((a, b) {
      final p = a.priority.compareTo(b.priority);
      if (p != 0) return p;
      final ca = a.createdAt;
      final cb = b.createdAt;
      if (ca != null && cb != null) {
        final ct = ca.compareTo(cb);
        if (ct != 0) return ct;
      }
      return (a.id ?? 0).compareTo(b.id ?? 0);
    });
    return active;
  }

  /// Active rules sorted highest priority first (`priority DESC`).
  static List<Rule> sortHighToLow(List<Rule> rules) {
    final active = rules
        .where((r) => r.enabled && r.conditions.isNotEmpty)
        .toList();
    active.sort((a, b) {
      final p = b.priority.compareTo(a.priority);
      if (p != 0) return p;
      return (a.id ?? 0).compareTo(b.id ?? 0);
    });
    return active;
  }

  /// Returns the highest-priority blocking rule matching [transaction], or null.
  Rule? shouldBlock(Transaction transaction, List<Rule> rules) {
    final blockingRules = sortHighToLow(rules).where((r) => r.hasBlockAction);
    for (final rule in blockingRules) {
      if (matchesConditions(transaction, rule.conditions)) {
        return rule;
      }
    }
    return null;
  }

  /// Evaluates [rules] against [transaction] cleanly without side effects.
  RuleEvaluationResult evaluate(
    Transaction transaction,
    List<Rule> rules, {
    bool resolveCategory = false,
    bool allowBlock = true,
  }) {
    var working = resolveCategory
        ? _replaceFields(
            transaction,
            category: Categories.resolve(
              current: transaction.category,
              merchant: transaction.merchantName,
              type: transaction.type,
            ),
          )
        : transaction;

    if (allowBlock) {
      final blocker = shouldBlock(working, rules);
      if (blocker != null) {
        return RuleEvaluationResult(
          transaction: working,
          blockedByRule: blocker,
        );
      }
    }

    final sortedRules = sortLowToHigh(rules);
    final applications = <RuleApplicationRecord>[];
    final tagAddOrder = <String>[];
    final tagRemoveOrder = <String>[];

    for (final rule in sortedRules) {
      if (!matchesConditions(working, rule.conditions)) continue;

      final applied = _applyActions(working, rule.actions);
      final mods = applied.modifications;

      for (final mod in mods) {
        if (mod.field == RuleField.tags) {
          final tagName = (mod.newValue ?? '').trim();
          if (tagName.isEmpty) continue;
          if (mod.actionType == RuleActionType.addTag) {
            tagRemoveOrder.removeWhere(
              (t) => t.toLowerCase() == tagName.toLowerCase(),
            );
            if (!tagAddOrder.any(
              (t) => t.toLowerCase() == tagName.toLowerCase(),
            )) {
              tagAddOrder.add(tagName);
            }
          } else if (mod.actionType == RuleActionType.removeTag) {
            tagAddOrder.removeWhere(
              (t) => t.toLowerCase() == tagName.toLowerCase(),
            );
            if (!tagRemoveOrder.any(
              (t) => t.toLowerCase() == tagName.toLowerCase(),
            )) {
              tagRemoveOrder.add(tagName);
            }
          }
        }
      }

      if (mods.isNotEmpty) {
        working = applied.transaction;
        applications.add(
          RuleApplicationRecord(
            ruleId: rule.id ?? 0,
            ruleName: rule.name,
            transactionId: transaction.id ?? 0,
            fieldsModified: mods,
          ),
        );
      }
    }

    final accountMoved =
        working.bankName != transaction.bankName ||
        working.accountNumber != transaction.accountNumber;
    if (accountMoved && working.balance != null) {
      working = _replaceFields(working, clearBalance: true);
    }

    return RuleEvaluationResult(
      transaction: working,
      applications: applications,
      tagsToAdd: tagAddOrder,
      tagsToRemove: tagRemoveOrder,
      accountMoved: accountMoved,
    );
  }

  /// Evaluates sequential left-to-right `AND`/`OR` conditions.
  bool matchesConditions(Transaction tx, List<RuleCondition> conditions) {
    if (conditions.isEmpty) return false;
    var result = matchesCondition(tx, conditions.first);
    for (var i = 1; i < conditions.length; i++) {
      final cond = conditions[i];
      final condResult = matchesCondition(tx, cond);
      result = cond.logicalOperator == RuleLogicalOperator.or
          ? (result || condResult)
          : (result && condResult);
    }
    return result;
  }

  bool matchesCondition(Transaction tx, RuleCondition condition) {
    final field = condition.field;
    // Mirror PennyWise rule semantics: SMS text condition cannot match when the
    // transaction has no SMS body (manual entry or bank statement import), even for
    // negative operators like `not_contains`.
    if (field == RuleField.smsText &&
        (tx.smsBody == null || tx.smsBody!.trim().isEmpty)) {
      return false;
    }

    final fieldValue = getConditionFieldValue(tx, field);
    final normalizedCondValue = RuleField.timeFields.contains(field)
        ? _toLatinDigits(condition.value)
        : condition.value;

    return _compareValues(
      field: field,
      fieldValue: fieldValue,
      operator: condition.operator,
      targetValue: normalizedCondValue,
    );
  }

  String getConditionFieldValue(Transaction tx, String rawField) {
    final field = RuleField.normalize(rawField);
    return switch (field) {
      RuleField.amount => tx.amount.toString(),
      RuleField.type => tx.type.name,
      RuleField.category => tx.category,
      RuleField.merchant => tx.merchantName,
      RuleField.description => tx.description ?? '',
      RuleField.smsText => tx.smsBody ?? '',
      RuleField.bankName => tx.bankName ?? '',
      RuleField.account => () {
        final bank = (tx.bankName ?? '').trim();
        final acct = shortAccountNumber(tx.accountNumber ?? '');
        return (bank.isNotEmpty && acct.isNotEmpty) ? '$bank||$acct' : '';
      }(),
      RuleField.hour => tx.date.hour.toString().padLeft(2, '0'),
      RuleField.time =>
        '${tx.date.hour.toString().padLeft(2, '0')}:${tx.date.minute.toString().padLeft(2, '0')}',
      RuleField.dayOfWeek => tx.date.weekday.toString(), // 1=Mon .. 7=Sun
      RuleField.dayOfMonth => tx.date.day.toString().padLeft(2, '0'),
      RuleField.date =>
        '${tx.date.year.toString().padLeft(4, '0')}-${tx.date.month.toString().padLeft(2, '0')}-${tx.date.day.toString().padLeft(2, '0')}',
      _ => '',
    };
  }

  bool _compareValues({
    required String field,
    required String fieldValue,
    required String operator,
    required String targetValue,
  }) {
    final op = RuleOperator.normalize(operator);
    final fv = fieldValue.trim();
    final tv = targetValue.trim();
    final fvLower = fv.toLowerCase();
    final tvLower = tv.toLowerCase();

    final numericComparison =
        field == RuleField.amount ||
        field == RuleField.hour ||
        field == RuleField.dayOfWeek ||
        field == RuleField.dayOfMonth;

    switch (op) {
      case RuleOperator.equals:
        if (field == RuleField.account) {
          return _accountsEqual(fv, tv);
        }
        if (numericComparison) {
          final a = double.tryParse(fv);
          final b = double.tryParse(tv);
          if (a != null && b != null) return a == b;
        }
        return fvLower == tvLower;

      case RuleOperator.notEquals:
        if (field == RuleField.account) {
          if (fv.isEmpty) return false;
          return !_accountsEqual(fv, tv);
        }
        if (numericComparison) {
          final a = double.tryParse(fv);
          final b = double.tryParse(tv);
          if (a != null && b != null) return a != b;
        }
        return fvLower != tvLower;

      case RuleOperator.contains:
        return fvLower.contains(tvLower);

      case RuleOperator.notContains:
        return !fvLower.contains(tvLower);

      case RuleOperator.startsWith:
        return fvLower.startsWith(tvLower);

      case RuleOperator.endsWith:
        return fvLower.endsWith(tvLower);

      case RuleOperator.lessThan:
        return _compareOrdered(fv, tv, numericComparison) < 0;

      case RuleOperator.greaterThan:
        return _compareOrdered(fv, tv, numericComparison) > 0;

      case RuleOperator.lessThanOrEqual:
        return _compareOrdered(fv, tv, numericComparison) <= 0;

      case RuleOperator.greaterThanOrEqual:
        return _compareOrdered(fv, tv, numericComparison) >= 0;

      case RuleOperator.inList:
        final items =
            tv.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty);
        if (numericComparison) {
          final a = double.tryParse(fv);
          if (a != null) {
            return items.any((item) {
              final b = double.tryParse(item);
              return b != null && a == b;
            });
          }
        }
        return items.any((item) => fvLower == item.toLowerCase());

      case RuleOperator.notInList:
        final items =
            tv.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty);
        if (numericComparison) {
          final a = double.tryParse(fv);
          if (a != null) {
            return !items.any((item) {
              final b = double.tryParse(item);
              return b != null && a == b;
            });
          }
        }
        return !items.any((item) => fvLower == item.toLowerCase());

      case RuleOperator.regexMatches:
        if (tv.isEmpty) return false;
        try {
          final regex = _regexCache.putIfAbsent(tv, () {
            if (_regexCache.length > 200) _regexCache.clear();
            return RegExp(tv, caseSensitive: false);
          });
          return regex.hasMatch(fv);
        } catch (_) {
          return false;
        }

      case RuleOperator.isEmpty:
        return fv.isEmpty;

      case RuleOperator.isNotEmpty:
        return fv.isNotEmpty;

      default:
        return false;
    }
  }

  bool _accountsEqual(String aKey, String bKey) {
    final a = parseRuleAccountKey(aKey);
    final b = parseRuleAccountKey(bKey);
    if (a == null || b == null) return false;
    if (a.bankName.toLowerCase() != b.bankName.toLowerCase()) return false;
    return shortAccountNumber(a.accountNumber).toLowerCase() ==
        shortAccountNumber(b.accountNumber).toLowerCase();
  }

  int _compareOrdered(String a, String b, bool numericHint) {
    if (numericHint) {
      final na = double.tryParse(a);
      final nb = double.tryParse(b);
      if (na != null && nb != null) return na.compareTo(nb);
    }
    return a.toLowerCase().compareTo(b.toLowerCase());
  }

  ({Transaction transaction, List<FieldModification> modifications})
      _applyActions(
    Transaction tx,
    List<RuleAction> actions,
  ) {
    var current = tx;
    final mods = <FieldModification>[];

    // Ensure `type` actions run before `transfer_from_account`/`transfer_to_account`
    // regardless of user list ordering.
    final ordered = [...actions]
      ..sort((a, b) {
        final aIsType = a.field == RuleField.type ? 0 : 1;
        final bIsType = b.field == RuleField.type ? 0 : 1;
        return aIsType.compareTo(bIsType);
      });

    for (final action in ordered) {
      if (action.actionType == RuleActionType.block) continue;

      if (action.field == RuleField.tags) {
        final val = action.value.trim();
        if ((action.actionType == RuleActionType.addTag ||
                action.actionType == RuleActionType.removeTag) &&
            val.isNotEmpty) {
          mods.add(
            FieldModification(
              field: RuleField.tags,
              actionType: action.actionType,
              newValue: val,
            ),
          );
        }
        continue;
      }

      final oldVal = _readActionTargetValue(current, action.field);
      final next = _applySingleAction(current, action);
      final newVal = _readActionTargetValue(next, action.field);

      if (oldVal != newVal) {
        current = next;
        mods.add(
          FieldModification(
            field: action.field,
            actionType: action.actionType,
            oldValue: oldVal.isEmpty ? null : oldVal,
            newValue: newVal,
          ),
        );
      }
    }

    return (transaction: current, modifications: mods);
  }

  String _readActionTargetValue(Transaction tx, String field) {
    return switch (field) {
      RuleField.category => tx.category,
      RuleField.merchant => tx.merchantName,
      RuleField.description => tx.description ?? '',
      RuleField.type => tx.type.name,
      RuleField.bankName =>
        (tx.accountNumber != null && tx.accountNumber!.trim().isNotEmpty)
            ? '${tx.bankName ?? ''}||${shortAccountNumber(tx.accountNumber!)}'
            : (tx.bankName ?? ''),
      RuleField.transferFromAccount => tx.fromAccount ?? '',
      RuleField.transferToAccount => tx.toAccount ?? '',
      RuleField.isRecurring => tx.isRecurring ? 'true' : 'false',
      _ => '',
    };
  }

  Transaction _applySingleAction(Transaction tx, RuleAction action) {
    final val = action.value;
    switch (action.field) {
      case RuleField.category:
        final nextCat = switch (action.actionType) {
          RuleActionType.set =>
            val.trim().isEmpty ? Categories.uncategorized : val.trim(),
          RuleActionType.clear => Categories.uncategorized,
          _ => tx.category,
        };
        return _replaceFields(tx, category: nextCat);

      case RuleField.merchant:
        final nextMerchant = switch (action.actionType) {
          RuleActionType.set => val,
          RuleActionType.append => '${tx.merchantName}$val',
          RuleActionType.prepend => '$val${tx.merchantName}',
          RuleActionType.clear => '',
          _ => tx.merchantName,
        };
        return _replaceFields(tx, merchantName: nextMerchant);

      case RuleField.description:
        final existing = tx.description ?? '';
        switch (action.actionType) {
          case RuleActionType.set:
            return val.isEmpty
                ? _replaceFields(tx, clearDescription: true)
                : _replaceFields(tx, description: val);
          case RuleActionType.append:
            return _replaceFields(tx, description: '$existing$val');
          case RuleActionType.prepend:
            return _replaceFields(tx, description: '$val$existing');
          case RuleActionType.clear:
            return _replaceFields(tx, clearDescription: true);
          default:
            return tx;
        }

      case RuleField.type:
        if (action.actionType != RuleActionType.set) return tx;
        final nextType = parseRuleTransactionType(val);
        if (nextType == null) return tx;
        return _replaceFields(tx, type: nextType);

      case RuleField.bankName:
        if (action.actionType == RuleActionType.clear) {
          return _replaceFields(tx, clearBankName: true);
        }
        if (action.actionType != RuleActionType.set) return tx;
        final acctKey = parseRuleAccountKey(val);
        if (acctKey != null) {
          final existingShort = shortAccountNumber(tx.accountNumber ?? '');
          final sameAccount =
              (tx.bankName ?? '').toLowerCase() == acctKey.bankName.toLowerCase() &&
              existingShort.toLowerCase() ==
                  shortAccountNumber(acctKey.accountNumber).toLowerCase();
          if (sameAccount) return tx;
          return _replaceFields(
            tx,
            bankName: acctKey.bankName,
            accountNumber: acctKey.accountNumber,
            clearAccountNumber: acctKey.accountNumber.isEmpty,
          );
        }
        return _replaceFields(
          tx,
          bankName: val.trim(),
          clearBankName: val.trim().isEmpty,
        );

      case RuleField.transferFromAccount:
        if (action.actionType != RuleActionType.set ||
            tx.type != TransactionType.transfer) {
          return tx;
        }
        final parsed = parseRuleAccountKey(val);
        final stored = parsed != null
            ? (parsed.accountNumber.isNotEmpty
                  ? '${parsed.bankName} ${parsed.accountNumber}'
                  : parsed.bankName)
            : val.trim();
        if (stored.isEmpty) return tx;
        return _replaceFields(tx, fromAccount: stored);

      case RuleField.transferToAccount:
        if (action.actionType != RuleActionType.set ||
            tx.type != TransactionType.transfer) {
          return tx;
        }
        final parsed = parseRuleAccountKey(val);
        final stored = parsed != null
            ? (parsed.accountNumber.isNotEmpty
                  ? '${parsed.bankName} ${parsed.accountNumber}'
                  : parsed.bankName)
            : val.trim();
        if (stored.isEmpty) return tx;
        return _replaceFields(tx, toAccount: stored);

      case RuleField.isRecurring:
        if (action.actionType != RuleActionType.set) return tx;
        final flag = val.trim().toLowerCase() != 'false';
        return _replaceFields(tx, isRecurring: flag);

      default:
        return tx;
    }
  }

  /// Replaces nullable fields explicitly (unlike `Transaction.copyWith` which
  /// cannot set nullable fields back to null).
  static Transaction _replaceFields(
    Transaction tx, {
    String? merchantName,
    String? category,
    TransactionType? type,
    String? description,
    bool clearDescription = false,
    String? bankName,
    bool clearBankName = false,
    String? accountNumber,
    bool clearAccountNumber = false,
    bool? isRecurring,
    bool clearBalance = false,
    String? fromAccount,
    String? toAccount,
  }) {
    return Transaction(
      id: tx.id,
      amount: tx.amount,
      merchantName: merchantName ?? tx.merchantName,
      category: category ?? tx.category,
      type: type ?? tx.type,
      date: tx.date,
      description: clearDescription ? null : (description ?? tx.description),
      smsBody: tx.smsBody,
      bankName: clearBankName ? null : (bankName ?? tx.bankName),
      accountNumber:
          clearAccountNumber ? null : (accountNumber ?? tx.accountNumber),
      isRecurring: isRecurring ?? tx.isRecurring,
      isDeleted: tx.isDeleted,
      reference: tx.reference,
      balance: clearBalance ? null : tx.balance,
      creditLimit: tx.creditLimit,
      isFromCard: tx.isFromCard,
      currency: tx.currency,
      fromAccount: fromAccount ?? tx.fromAccount,
      toAccount: toAccount ?? tx.toAccount,
      transactionHash: tx.transactionHash,
    );
  }

  static String _toLatinDigits(String input) {
    const arabicDigits = '٠١٢٣٤٥٦٧٨٩';
    const persianDigits = '۰۱۲۳۴۵۶۷۸۹';
    final buf = StringBuffer();
    for (final rune in input.runes) {
      final ch = String.fromCharCode(rune);
      final a = arabicDigits.indexOf(ch);
      if (a >= 0) {
        buf.write(a);
        continue;
      }
      final p = persianDigits.indexOf(ch);
      if (p >= 0) {
        buf.write(p);
        continue;
      }
      buf.writeCharCode(rune);
    }
    return buf.toString();
  }
}

/// Human-readable English descriptions shared by rule cards and editor preview.
class RuleFormatter {
  RuleFormatter._();

  static const List<(String, String)> dayNames = [
    ('1', 'Mon'),
    ('2', 'Tue'),
    ('3', 'Wed'),
    ('4', 'Thu'),
    ('5', 'Fri'),
    ('6', 'Sat'),
    ('7', 'Sun'),
  ];

  static String fieldLabel(String rawField) {
    return switch (RuleField.normalize(rawField)) {
      RuleField.amount => 'Amount',
      RuleField.type => 'Type',
      RuleField.category => 'Category',
      RuleField.merchant => 'Merchant',
      RuleField.description => 'Description',
      RuleField.smsText => 'SMS Text',
      RuleField.bankName => 'Bank',
      RuleField.account => 'Account',
      RuleField.time => 'Time of day',
      RuleField.hour => 'Hour (0-23)',
      RuleField.dayOfWeek => 'Day of week',
      RuleField.dayOfMonth => 'Day of month',
      RuleField.date => 'Date',
      RuleField.tags => 'Tag',
      RuleField.transferFromAccount => 'Transfer From',
      RuleField.transferToAccount => 'Transfer To',
      RuleField.isRecurring => 'Recurring flag',
      _ => rawField,
    };
  }

  static String operatorLabel(String rawField, String rawOp) {
    final field = RuleField.normalize(rawField);
    final op = RuleOperator.normalize(rawOp);

    if (field == RuleField.time ||
        field == RuleField.hour ||
        field == RuleField.dayOfMonth ||
        field == RuleField.date) {
      return switch (op) {
        RuleOperator.lessThan => 'before',
        RuleOperator.greaterThan => 'after',
        RuleOperator.lessThanOrEqual => 'at or before',
        RuleOperator.greaterThanOrEqual => 'at or after',
        RuleOperator.equals => 'is',
        RuleOperator.notEquals => 'is not',
        RuleOperator.inList => 'is any of',
        RuleOperator.notInList => 'is none of',
        _ => op,
      };
    }

    return switch (op) {
      RuleOperator.equals => 'is',
      RuleOperator.notEquals => 'is not',
      RuleOperator.contains => 'contains',
      RuleOperator.notContains => 'does not contain',
      RuleOperator.startsWith => 'starts with',
      RuleOperator.endsWith => 'ends with',
      RuleOperator.lessThan => '<',
      RuleOperator.greaterThan => '>',
      RuleOperator.lessThanOrEqual => '<=',
      RuleOperator.greaterThanOrEqual => '>=',
      RuleOperator.inList => 'is any of',
      RuleOperator.notInList => 'is none of',
      RuleOperator.regexMatches => 'matches regex',
      RuleOperator.isEmpty => 'is empty',
      RuleOperator.isNotEmpty => 'is not empty',
      _ => op,
    };
  }

  static String actionTypeLabel(String actionType) {
    return switch (RuleActionType.normalize(actionType)) {
      RuleActionType.block => 'Block Transaction',
      RuleActionType.set => 'Set',
      RuleActionType.append => 'Append',
      RuleActionType.prepend => 'Prepend',
      RuleActionType.clear => 'Clear',
      RuleActionType.addTag => 'Add Tag',
      RuleActionType.removeTag => 'Remove Tag',
      _ => actionType,
    };
  }

  static String formatConditionValue(RuleCondition c) {
    if (RuleOperator.valueLessOperators.contains(c.operator)) return '';
    return switch (c.field) {
      RuleField.dayOfWeek => c.value
          .split(',')
          .map((d) {
            final t = d.trim();
            return dayNames.firstWhere((e) => e.$1 == t, orElse: () => (t, t)).$2;
          })
          .join(', '),
      RuleField.account => () {
        final parsed = parseRuleAccountKey(c.value);
        if (parsed == null) return c.value;
        return parsed.accountNumber.isEmpty
            ? parsed.bankName
            : '${parsed.bankName} XX${parsed.accountNumber}';
      }(),
      RuleField.type => _capitalize(c.value),
      _ => c.value,
    };
  }

  static String describeCondition(RuleCondition c) {
    final fl = fieldLabel(c.field);
    final ol = operatorLabel(c.field, c.operator);
    final vl = formatConditionValue(c);
    if (vl.isEmpty) return '$fl $ol';
    return '$fl $ol "$vl"';
  }

  static String describeConditions(List<RuleCondition> conditions) {
    if (conditions.isEmpty) return 'No conditions added';
    final buf = StringBuffer(describeCondition(conditions.first));
    for (var i = 1; i < conditions.length; i++) {
      final c = conditions[i];
      buf.write(' ${c.logicalOperator} ${describeCondition(c)}');
    }
    return buf.toString();
  }

  static String describeAction(RuleAction a) {
    if (a.actionType == RuleActionType.block) {
      return 'Block transaction from saving';
    }
    if (a.field == RuleField.tags) {
      return a.actionType == RuleActionType.addTag
          ? 'Add tag "${a.value}"'
          : 'Remove tag "${a.value}"';
    }
    if (a.field == RuleField.isRecurring) {
      return a.value.trim().toLowerCase() == 'false'
          ? 'Unmark recurring flag'
          : 'Mark as Recurring';
    }
    final fl = fieldLabel(a.field);
    if (a.actionType == RuleActionType.clear) {
      return 'Clear $fl';
    }
    final displayVal = (a.field == RuleField.bankName ||
            a.field == RuleField.transferFromAccount ||
            a.field == RuleField.transferToAccount)
        ? () {
            final parsed = parseRuleAccountKey(a.value);
            if (parsed == null) return a.value;
            return parsed.accountNumber.isEmpty
                ? parsed.bankName
                : '${parsed.bankName} XX${parsed.accountNumber}';
          }()
        : a.value;
    return switch (a.actionType) {
      RuleActionType.set => 'Set $fl to "$displayVal"',
      RuleActionType.append => 'Append "$displayVal" to $fl',
      RuleActionType.prepend => 'Prepend "$displayVal" to $fl',
      _ => '${actionTypeLabel(a.actionType)} $fl "$displayVal"',
    };
  }

  static String describeActions(List<RuleAction> actions) {
    if (actions.isEmpty) return 'No actions added';
    return actions.map(describeAction).join(', then ');
  }

  static String _capitalize(String s) {
    final t = s.trim();
    if (t.isEmpty) return t;
    return '${t[0].toUpperCase()}${t.substring(1).toLowerCase()}';
  }
}
