import 'package:flutter_test/flutter_test.dart';
import 'package:dhanpath/models/transaction_model.dart';
import 'package:dhanpath/services/rule_service.dart';

Transaction _tx({String merchant = 'SWIGGY', double amount = 450}) =>
    Transaction(
      amount: amount,
      merchantName: merchant,
      category: 'Uncategorized',
      type: TransactionType.expense,
      date: DateTime(2026, 11, 18, 13, 5),
      smsBody: 'Rs.450 debited to SWIGGY via UPI',
      bankName: 'HDFC',
      accountNumber: '1234',
      reference: 'UPI123456',
      balance: 10450.5,
      isFromCard: true,
      currency: 'AED',
      fromAccount: 'A1',
      toAccount: 'B2',
      transactionHash: 'abc123',
    );

Rule _rule(
  String name,
  int priority,
  List<RuleCondition> conditions,
  List<RuleAction> actions, {
  bool enabled = true,
}) => Rule(
  name: name,
  priority: priority,
  enabled: enabled,
  conditions: conditions,
  actions: actions,
);

RuleCondition _merchantContains(String v) =>
    RuleCondition(field: 'merchant', operator: 'contains', value: v);

void main() {
  test('preserves every non-rule field of the transaction', () {
    final out = RuleService.applyRulesTo([
      _rule('food', 1, [_merchantContains('swiggy')], [
        RuleAction(type: 'set_category', value: 'Food'),
      ]),
    ], _tx());

    expect(out.category, 'Food');
    expect(out.reference, 'UPI123456');
    expect(out.balance, 10450.5);
    expect(out.isFromCard, isTrue);
    expect(out.currency, 'AED');
    expect(out.fromAccount, 'A1');
    expect(out.toAccount, 'B2');
    expect(out.transactionHash, 'abc123');
    expect(out.accountNumber, '1234');
  });

  test('highest-priority matching rule wins (rules sorted desc)', () {
    final out = RuleService.applyRulesTo([
      _rule('high', 10, [_merchantContains('swiggy')], [
        RuleAction(type: 'set_category', value: 'Food Delivery'),
      ]),
      _rule('low', 1, [_merchantContains('swi')], [
        RuleAction(type: 'set_category', value: 'Misc'),
      ]),
    ], _tx());

    expect(out.category, 'Food Delivery');
  });

  test('lower-priority rules still set fields the higher one left alone', () {
    final out = RuleService.applyRulesTo([
      _rule('cat', 10, [_merchantContains('swiggy')], [
        RuleAction(type: 'set_category', value: 'Food'),
      ]),
      _rule('desc', 1, [_merchantContains('swiggy')], [
        RuleAction(type: 'set_description', value: 'Lunch'),
      ]),
    ], _tx());

    expect(out.category, 'Food');
    expect(out.description, 'Lunch');
  });

  test('all conditions must match (AND)', () {
    final out = RuleService.applyRulesTo([
      _rule('big swiggy', 5, [
        _merchantContains('swiggy'),
        RuleCondition(field: 'amount', operator: 'gt', value: '1000'),
      ], [RuleAction(type: 'set_category', value: 'Party')]),
    ], _tx());

    expect(out.category, 'Uncategorized');
  });

  test('disabled rules and rules without conditions are ignored', () {
    final out = RuleService.applyRulesTo([
      _rule('off', 9, [_merchantContains('swiggy')], [
        RuleAction(type: 'set_category', value: 'Off'),
      ], enabled: false),
      _rule('catch-all', 8, [], [
        RuleAction(type: 'mark_as_transfer', value: ''),
      ]),
    ], _tx());

    expect(out.category, 'Uncategorized');
    expect(out.type, TransactionType.expense);
  });

  test('mark_as_transfer changes type only', () {
    final out = RuleService.applyRulesTo([
      _rule('self', 1, [_merchantContains('swiggy')], [
        RuleAction(type: 'mark_as_transfer', value: ''),
      ]),
    ], _tx());

    expect(out.type, TransactionType.transfer);
    expect(out.amount, 450);
  });
}
