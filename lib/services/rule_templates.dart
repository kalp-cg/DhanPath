import '../models/rule_models.dart';

/// Built-in starter rule templates and 1-tap presets for Indian daily finance.
class RuleTemplates {
  RuleTemplates._();

  static const String starterSmallFoodName = 'Small Food & Chai (< ₹200)';
  static const String starterBlockOtpName = 'Block OTP Alerts';

  /// Default starter templates seeded (disabled by default) on reset or fresh install.
  static List<Rule> defaultStarterTemplates() {
    final now = DateTime.now();
    return [
      Rule(
        name: starterBlockOtpName,
        description: 'Ignore SMS alerts mentioning one-time passcodes (OTP).',
        priority: 20,
        enabled: false,
        isSystemTemplate: true,
        conditions: [
          RuleCondition(
            field: RuleField.smsText,
            operator: RuleOperator.contains,
            value: 'OTP',
          ),
        ],
        actions: [RuleAction(type: 'block')],
        createdAt: now,
        updatedAt: now,
      ),
      Rule(
        name: starterSmallFoodName,
        description: 'Auto-categorize small expenses under ₹200 as Food & Dining.',
        priority: 3,
        enabled: false,
        isSystemTemplate: true,
        conditions: [
          RuleCondition(
            field: RuleField.amount,
            operator: RuleOperator.lessThan,
            value: '200',
          ),
          RuleCondition(
            field: RuleField.type,
            operator: RuleOperator.equals,
            value: 'expense',
            logicalOperator: RuleLogicalOperator.and,
          ),
        ],
        actions: [
          RuleAction(
            field: RuleField.category,
            actionType: RuleActionType.set,
            value: 'Food & Dining',
          ),
        ],
        createdAt: now.add(const Duration(seconds: 1)),
        updatedAt: now,
      ),
      Rule(
        name: 'Late-Night Cravings',
        description: 'Categorize expenses between 22:00 and 04:00 as Food & Dining.',
        priority: 4,
        enabled: false,
        isSystemTemplate: true,
        conditions: [
          RuleCondition(
            field: RuleField.time,
            operator: RuleOperator.greaterThanOrEqual,
            value: '22:00',
          ),
          RuleCondition(
            field: RuleField.time,
            operator: RuleOperator.lessThan,
            value: '04:00',
            logicalOperator: RuleLogicalOperator.or,
          ),
          RuleCondition(
            field: RuleField.type,
            operator: RuleOperator.equals,
            value: 'expense',
            logicalOperator: RuleLogicalOperator.and,
          ),
        ],
        actions: [
          RuleAction(
            field: RuleField.category,
            actionType: RuleActionType.set,
            value: 'Food & Dining',
          ),
        ],
        createdAt: now.add(const Duration(seconds: 2)),
        updatedAt: now,
      ),
      Rule(
        name: 'Weekend Outings (> ₹500)',
        description: 'Tag or categorize Saturday & Sunday expenses over ₹500.',
        priority: 3,
        enabled: false,
        isSystemTemplate: true,
        conditions: [
          RuleCondition(
            field: RuleField.dayOfWeek,
            operator: RuleOperator.inList,
            value: '6,7',
          ),
          RuleCondition(
            field: RuleField.amount,
            operator: RuleOperator.greaterThan,
            value: '500',
            logicalOperator: RuleLogicalOperator.and,
          ),
          RuleCondition(
            field: RuleField.type,
            operator: RuleOperator.equals,
            value: 'expense',
            logicalOperator: RuleLogicalOperator.and,
          ),
        ],
        actions: [
          RuleAction(
            field: RuleField.category,
            actionType: RuleActionType.set,
            value: 'Entertainment',
          ),
        ],
        createdAt: now.add(const Duration(seconds: 3)),
        updatedAt: now,
      ),
      Rule(
        name: 'Tag GST / Business Receipts',
        description: 'Attach the Tax Deductible tag when notes or SMS mention GST.',
        priority: 6,
        enabled: false,
        isSystemTemplate: true,
        conditions: [
          RuleCondition(
            field: RuleField.description,
            operator: RuleOperator.contains,
            value: 'GST',
          ),
          RuleCondition(
            field: RuleField.smsText,
            operator: RuleOperator.contains,
            value: 'GST',
            logicalOperator: RuleLogicalOperator.or,
          ),
        ],
        actions: [
          RuleAction(
            field: RuleField.tags,
            actionType: RuleActionType.addTag,
            value: 'Tax Deductible',
          ),
        ],
        createdAt: now.add(const Duration(seconds: 4)),
        updatedAt: now,
      ),
      Rule(
        name: 'Flag Self Transfers (Own A/c)',
        description: 'Classify transfers to your own accounts as Transfer instead of Spend.',
        priority: 8,
        enabled: false,
        isSystemTemplate: true,
        conditions: [
          RuleCondition(
            field: RuleField.smsText,
            operator: RuleOperator.contains,
            value: 'transfer',
          ),
          RuleCondition(
            field: RuleField.merchant,
            operator: RuleOperator.contains,
            value: 'self',
            logicalOperator: RuleLogicalOperator.and,
          ),
        ],
        actions: [
          RuleAction(
            field: RuleField.type,
            actionType: RuleActionType.set,
            value: 'transfer',
          ),
        ],
        createdAt: now.add(const Duration(seconds: 5)),
        updatedAt: now,
      ),
    ];
  }

  /// One-tap form presets offered in [AddRuleScreen].
  static List<Rule> editorPresets() {
    return [
      Rule(
        name: 'Block OTP Messages',
        description: 'Prevent SMS alerts containing OTP from saving.',
        priority: 20,
        conditions: [
          RuleCondition(
            field: RuleField.smsText,
            operator: RuleOperator.contains,
            value: 'OTP',
          ),
        ],
        actions: [RuleAction(type: 'block')],
      ),
      Rule(
        name: 'Block Micro Alerts (< ₹10)',
        priority: 20,
        conditions: [
          RuleCondition(
            field: RuleField.amount,
            operator: RuleOperator.lessThan,
            value: '10',
          ),
        ],
        actions: [RuleAction(type: 'block')],
      ),
      Rule(
        name: 'Small Food Spends (< ₹200)',
        priority: 10,
        conditions: [
          RuleCondition(
            field: RuleField.amount,
            operator: RuleOperator.lessThan,
            value: '200',
          ),
          RuleCondition(
            field: RuleField.type,
            operator: RuleOperator.equals,
            value: 'expense',
            logicalOperator: RuleLogicalOperator.and,
          ),
        ],
        actions: [
          RuleAction(
            field: RuleField.category,
            actionType: RuleActionType.set,
            value: 'Food & Dining',
          ),
        ],
      ),
      Rule(
        name: 'Clean Up Merchant Name',
        priority: 10,
        conditions: [
          RuleCondition(
            field: RuleField.merchant,
            operator: RuleOperator.contains,
            value: 'AMZN',
          ),
        ],
        actions: [
          RuleAction(
            field: RuleField.merchant,
            actionType: RuleActionType.set,
            value: 'Amazon',
          ),
        ],
      ),
      Rule(
        name: 'Mark Salary Credit',
        priority: 15,
        conditions: [
          RuleCondition(
            field: RuleField.smsText,
            operator: RuleOperator.contains,
            value: 'salary',
          ),
        ],
        actions: [
          RuleAction(
            field: RuleField.type,
            actionType: RuleActionType.set,
            value: 'income',
          ),
        ],
      ),
      Rule(
        name: 'Morning SIP / Investment',
        priority: 10,
        conditions: [
          RuleCondition(
            field: RuleField.time,
            operator: RuleOperator.greaterThanOrEqual,
            value: '09:00',
          ),
          RuleCondition(
            field: RuleField.time,
            operator: RuleOperator.lessThan,
            value: '09:30',
            logicalOperator: RuleLogicalOperator.and,
          ),
        ],
        actions: [
          RuleAction(
            field: RuleField.category,
            actionType: RuleActionType.set,
            value: 'Investment',
          ),
        ],
      ),
    ];
  }
}
