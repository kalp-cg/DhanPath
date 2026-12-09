import 'package:flutter_test/flutter_test.dart';
import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/services/rule_engine.dart';
import 'package:dhanpath/services/rule_sharing_codec.dart';
import 'package:dhanpath/services/rule_templates.dart';

Transaction _tx({
  double amount = 450,
  String merchant = 'SWIGGY',
  String category = 'Uncategorized',
  TransactionType type = TransactionType.expense,
  DateTime? date,
  String? description,
  String? smsBody = 'Rs.450 debited via UPI to SWIGGY',
  String? bankName = 'HDFC Bank',
  String? accountNumber = '98761234',
  double? balance = 12000,
}) => Transaction(
  id: 42,
  amount: amount,
  merchantName: merchant,
  category: category,
  type: type,
  date: date ?? DateTime(2026, 11, 21, 22, 15), // Saturday 22:15
  description: description,
  smsBody: smsBody,
  bankName: bankName,
  accountNumber: accountNumber,
  balance: balance,
);

void main() {
  final engine = RuleEngine.instance;

  group('Conditions & Operators', () {
    test('evaluates all numeric, text, regex, empty, list operators', () {
      final tx = _tx(amount: 1500, merchant: 'Amazon Pay India', description: '');

      expect(
        engine.matchesConditions(tx, [
          RuleCondition(field: RuleField.amount, operator: RuleOperator.greaterThanOrEqual, value: '1500'),
          RuleCondition(field: RuleField.amount, operator: RuleOperator.lessThanOrEqual, value: '1500'),
          RuleCondition(field: RuleField.merchant, operator: RuleOperator.startsWith, value: 'amazon'),
          RuleCondition(field: RuleField.merchant, operator: RuleOperator.endsWith, value: 'india'),
          RuleCondition(field: RuleField.merchant, operator: RuleOperator.notContains, value: 'flipkart'),
          RuleCondition(field: RuleField.merchant, operator: RuleOperator.regexMatches, value: r'amazon\s+pay.*'),
          RuleCondition(field: RuleField.description, operator: RuleOperator.isEmpty, value: ''),
          RuleCondition(field: RuleField.bankName, operator: RuleOperator.isNotEmpty, value: ''),
        ]),
        isTrue,
      );
    });

    test('evaluates IN and NOT_IN on type and day of week', () {
      final sat = _tx(date: DateTime(2026, 11, 21, 14, 0)); // Saturday = 6
      expect(
        engine.matchesConditions(sat, [
          RuleCondition(field: RuleField.dayOfWeek, operator: RuleOperator.inList, value: '6,7'),
          RuleCondition(field: RuleField.type, operator: RuleOperator.inList, value: 'expense,credit'),
        ]),
        isTrue,
      );
      expect(
        engine.matchesConditions(sat, [
          RuleCondition(field: RuleField.dayOfWeek, operator: RuleOperator.notInList, value: '6,7'),
        ]),
        isFalse,
      );
    });

    test('evaluates time, hour, dayOfMonth, date conditions including Arabic/Persian digits', () {
      final tx = _tx(date: DateTime(2026, 11, 21, 22, 15));
      expect(
        engine.matchesConditions(tx, [
          RuleCondition(field: RuleField.time, operator: RuleOperator.greaterThanOrEqual, value: '22:00'),
          RuleCondition(field: RuleField.hour, operator: RuleOperator.equals, value: '٢٢'),
          RuleCondition(field: RuleField.dayOfMonth, operator: RuleOperator.equals, value: '21'),
          RuleCondition(field: RuleField.date, operator: RuleOperator.equals, value: '2026-11-21'),
        ]),
        isTrue,
      );
    });

    test('evaluates account composite key matching last4 digits', () {
      final tx = _tx(bankName: 'HDFC Bank', accountNumber: 'XX981234');
      final nonDigitAccountTx = _tx(bankName: 'HDFC Bank', accountNumber: 'WALLET');
      expect(
        engine.matchesConditions(tx, [
          RuleCondition(field: RuleField.account, operator: RuleOperator.equals, value: 'hdfc bank||1234'),
        ]),
        isTrue,
      );
      expect(
        engine.matchesConditions(nonDigitAccountTx, [
          RuleCondition(field: RuleField.account, operator: RuleOperator.equals, value: 'HDFC Bank||WALLET'),
        ]),
        isTrue,
      );
      expect(
        engine.matchesConditions(tx, [
          RuleCondition(field: RuleField.account, operator: RuleOperator.notEquals, value: 'ICICI||5678'),
        ]),
        isTrue,
      );
    });

    test('sms_text never matches null/empty smsBody even for negative operators', () {
      final manual = _tx(smsBody: null);
      expect(
        engine.matchesConditions(manual, [
          RuleCondition(field: RuleField.smsText, operator: RuleOperator.notContains, value: 'OTP'),
        ]),
        isFalse,
      );
      expect(
        engine.matchesConditions(manual, [
          RuleCondition(field: RuleField.smsText, operator: RuleOperator.isEmpty, value: ''),
        ]),
        isFalse,
      );
    });

    test('evaluates left-to-right AND/OR chains accurately', () {
      final lateExpense = _tx(date: DateTime(2026, 11, 21, 23, 30), type: TransactionType.expense);
      final lateIncome = _tx(date: DateTime(2026, 11, 21, 23, 30), type: TransactionType.income);
      final middayExpense = _tx(date: DateTime(2026, 11, 21, 13, 0), type: TransactionType.expense);

      final conds = [
        RuleCondition(field: RuleField.time, operator: RuleOperator.greaterThanOrEqual, value: '22:00'),
        RuleCondition(field: RuleField.time, operator: RuleOperator.lessThan, value: '04:00', logicalOperator: 'OR'),
        RuleCondition(field: RuleField.type, operator: RuleOperator.equals, value: 'expense', logicalOperator: 'AND'),
      ];

      expect(engine.matchesConditions(lateExpense, conds), isTrue);
      expect(engine.matchesConditions(lateIncome, conds), isFalse);
      expect(engine.matchesConditions(middayExpense, conds), isFalse);
    });

    test('malformed regex returns false instead of throwing', () {
      expect(
        engine.matchesConditions(_tx(), [
          RuleCondition(field: RuleField.merchant, operator: RuleOperator.regexMatches, value: '[unclosed'),
        ]),
        isFalse,
      );
    });
  });

  group('Actions, Priority & Blocking', () {
    test('BLOCK rule prevents ingestion when allowBlock=true, skipped when allowBlock=false', () {
      final rules = [
        Rule(
          id: 1,
          name: 'Block OTP',
          priority: 20,
          conditions: [RuleCondition(field: RuleField.smsText, operator: RuleOperator.contains, value: 'OTP')],
          actions: [RuleAction(type: 'block')],
        ),
      ];
      final otpTx = _tx(smsBody: 'Your OTP is 123456 for INR 500');

      final blocked = engine.evaluate(otpTx, rules, allowBlock: true);
      expect(blocked.isBlocked, isTrue);
      expect(blocked.blockedByRule?.name, 'Block OTP');

      final manualOverride = engine.evaluate(otpTx, rules, allowBlock: false);
      expect(manualOverride.isBlocked, isFalse);
    });

    test('applies APPEND, PREPEND, CLEAR, TAGS, ACCOUNT move, and TRANSFER legs', () {
      final rules = [
        Rule(
          id: 1,
          name: 'Normalize & Tag',
          priority: 10,
          conditions: [RuleCondition(field: RuleField.merchant, operator: RuleOperator.contains, value: 'SWIGGY')],
          actions: [
            RuleAction(field: RuleField.merchant, actionType: RuleActionType.set, value: 'Swiggy'),
            RuleAction(field: RuleField.merchant, actionType: RuleActionType.append, value: ' Food'),
            RuleAction(field: RuleField.description, actionType: RuleActionType.set, value: 'Dinner'),
            RuleAction(field: RuleField.description, actionType: RuleActionType.prepend, value: '[Late] '),
            RuleAction(field: RuleField.tags, actionType: RuleActionType.addTag, value: 'Personal'),
            RuleAction(field: RuleField.tags, actionType: RuleActionType.addTag, value: 'Weekend'),
            RuleAction(field: RuleField.isRecurring, actionType: RuleActionType.set, value: 'true'),
          ],
        ),
        Rule(
          id: 2,
          name: 'Move Account & Remove Tag',
          priority: 20,
          conditions: [RuleCondition(field: RuleField.amount, operator: RuleOperator.greaterThan, value: '100')],
          actions: [
            RuleAction(field: RuleField.bankName, actionType: RuleActionType.set, value: 'ICICI Bank||4455'),
            RuleAction(field: RuleField.tags, actionType: RuleActionType.removeTag, value: 'Weekend'),
          ],
        ),
      ];

      final res = engine.evaluate(_tx(balance: 9999), rules);
      expect(res.transaction.merchantName, 'Swiggy Food');
      expect(res.transaction.description, '[Late] Dinner');
      expect(res.transaction.bankName, 'ICICI Bank');
      expect(res.transaction.accountNumber, '4455');
      expect(res.transaction.balance, isNull); // Old bank balance cleared on move
      expect(res.transaction.isRecurring, isTrue);
      expect(res.accountMoved, isTrue);
      expect(res.tagsToAdd, ['Personal']);
      expect(res.tagsToRemove, ['Weekend']);
      expect(res.applications.length, 2);
    });

    test('executes TYPE before TRANSFER_FROM/TRANSFER_TO regardless of action list order', () {
      final rules = [
        Rule(
          id: 9,
          name: 'Reclassify Self Transfer',
          priority: 10,
          conditions: [RuleCondition(field: RuleField.merchant, operator: RuleOperator.equals, value: 'SWIGGY')],
          actions: [
            RuleAction(field: RuleField.transferToAccount, actionType: RuleActionType.set, value: 'Cash||Wallet'),
            RuleAction(field: RuleField.type, actionType: RuleActionType.set, value: 'transfer'),
          ],
        ),
      ];
      final res = engine.evaluate(_tx(), rules);
      expect(res.transaction.type, TransactionType.transfer);
      expect(res.transaction.toAccount, 'Cash Wallet');
    });

    test('CLEAR action nulls description and resets category to Uncategorized', () {
      final rules = [
        Rule(
          id: 3,
          name: 'Clear Note',
          priority: 10,
          conditions: [RuleCondition(field: RuleField.amount, operator: RuleOperator.greaterThan, value: '0')],
          actions: [
            RuleAction(field: RuleField.description, actionType: RuleActionType.clear, value: ''),
            RuleAction(field: RuleField.category, actionType: RuleActionType.clear, value: ''),
          ],
        ),
      ];
      final res = engine.evaluate(_tx(category: 'Shopping', description: 'temp note'), rules);
      expect(res.transaction.description, isNull);
      expect(res.transaction.category, 'Uncategorized');
    });
  });

  group('Starter Templates & JSON Sharing Codec', () {
    test('starter templates are valid and disabled by default', () {
      final templates = RuleTemplates.defaultStarterTemplates();
      expect(templates, isNotEmpty);
      for (final t in templates) {
        expect(t.validate(), isTrue, reason: 'Template "${t.name}" must be valid');
        expect(t.enabled, isFalse);
        expect(t.isSystemTemplate, isTrue);
      }
      for (final p in RuleTemplates.editorPresets()) {
        expect(p.validate(), isTrue, reason: 'Preset "${p.name}" must be valid');
      }
    });

    test('encodes user rules and decodes PennyWise JSON rules seamlessly', () {
      final custom = Rule(
        id: 1,
        name: 'Custom Coffee Rule',
        priority: 15,
        conditions: [
          RuleCondition(field: RuleField.merchant, operator: RuleOperator.contains, value: 'Blue Tokai'),
        ],
        actions: [
          RuleAction(field: RuleField.category, actionType: RuleActionType.set, value: 'Food & Dining'),
        ],
      );
      final template = RuleTemplates.defaultStarterTemplates().first;

      final encoded = RuleSharingCodec.encode([custom, template]);
      expect(encoded.contains('Custom Coffee Rule'), isTrue);
      expect(encoded.contains(template.name), isFalse); // excludes templates

      final decoded = RuleSharingCodec.decode(encoded);
      expect(decoded.rules, hasLength(1));
      expect(decoded.rules.single.name, 'Custom Coffee Rule');
      expect(decoded.rules.single.validate(), isTrue);

      // PennyWise format JSON import
      const pennyWiseJson = '''
      {
        "version": 1,
        "rules": [
          {
            "name": "Large HDFC Food",
            "priority": 100,
            "conditions": [
              {"field": "ACCOUNT", "operator": "EQUALS", "value": "HDFC Bank||1234", "logicalOperator": "AND"},
              {"field": "AMOUNT", "operator": "GREATER_THAN", "value": "500", "logicalOperator": "AND"}
            ],
            "actions": [
              {"field": "CATEGORY", "actionType": "SET", "value": "Food"},
              {"field": "TAGS", "actionType": "ADD_TAG", "value": "Dining Out"}
            ],
            "isActive": true
          },
          {
            "name": "Large HDFC Food",
            "priority": 50,
            "conditions": [{"field": "AMOUNT", "operator": "LESS_THAN", "value": "10"}],
            "actions": [{"field": "CATEGORY", "actionType": "BLOCK", "value": ""}]
          }
        ]
      }
      ''';
      final pw = RuleSharingCodec.decode(pennyWiseJson);
      expect(pw.duplicatedInFile, 1);
      expect(pw.rules, hasLength(1));
      expect(pw.rules.single.actions.first.value, 'Food & Dining');
      expect(pw.rules.single.actions.last.actionType, RuleActionType.addTag);
    });

    test('rejects invalid operator-for-field or malformed JSON atomically', () {
      const badPairing = '''
      {
        "version": 1,
        "rules": [
          {
            "name": "Broken Rule",
            "conditions": [{"field": "MERCHANT", "operator": "GREATER_THAN", "value": "abc"}],
            "actions": [{"field": "CATEGORY", "actionType": "SET", "value": "Food"}]
          }
        ]
      }
      ''';
      expect(() => RuleSharingCodec.decode(badPairing), throwsFormatException);

      const futureVersion = '{"version": 99, "rules": []}';
      expect(() => RuleSharingCodec.decode(futureVersion), throwsFormatException);
    });

    test('supports ACCOUNT field directly in RuleAction and PennyWise JSON imports', () {
      final act = RuleAction(
        field: RuleField.account,
        actionType: RuleActionType.set,
        value: 'ICICI Bank||4455',
      );
      expect(act.validate(), isTrue);
      expect(act.field, RuleField.bankName);

      const acctJson = '''
      {
        "version": 1,
        "rules": [
          {
            "name": "Route Wallet To Bank",
            "conditions": [{"field": "MERCHANT", "operator": "CONTAINS", "value": "SWIGGY"}],
            "actions": [{"field": "ACCOUNT", "actionType": "SET", "value": "ICICI Bank||4455"}]
          }
        ]
      }
      ''';
      final decoded = RuleSharingCodec.decode(acctJson);
      expect(decoded.rules, hasLength(1));
      final eval = RuleEngine.instance.evaluate(_tx(), decoded.rules);
      expect(eval.transaction.bankName, 'ICICI Bank');
      expect(eval.transaction.accountNumber, '4455');
    });
  });
}
