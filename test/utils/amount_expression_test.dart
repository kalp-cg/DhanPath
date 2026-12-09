import 'package:flutter_test/flutter_test.dart';
import 'package:dhanpath/utils/amount_expression.dart';

AmountExpression typed(String keys) {
  final e = AmountExpression();
  for (final k in keys.split('')) {
    e.press(k);
  }
  return e;
}

void main() {
  test('plain number', () {
    final e = typed('250');
    expect(e.text, '250');
    expect(e.hasOperator, isFalse);
    expect(e.evaluate(), 250);
  });

  test('precedence: × and ÷ before + and −', () {
    expect(typed('120+45×2').evaluate(), 210);
    expect(typed('1000−200÷4').evaluate(), 950);
  });

  test('split a bill', () {
    expect(typed('1240÷3').evaluate(), 413.33);
  });

  test('trailing operator is ignored; repeated operator replaces', () {
    expect(typed('120+').evaluate(), 120);
    expect(typed('120+×5').text, '120×5');
  });

  test('division by zero is not a value', () {
    expect(typed('50÷0').evaluate(), isNull);
  });

  test('decimals: one dot per number, two places max', () {
    expect(typed('1.2.55').text, '1.25');
    expect(typed('1.5+.5').text, '1.5+0.5');
    expect(typed('1.5+.5').evaluate(), 2);
  });

  test('leading zero replaced, backspace to zero', () {
    final e = typed('07');
    expect(e.text, '7');
    e.press('backspace');
    expect(e.text, '0');
  });
}
