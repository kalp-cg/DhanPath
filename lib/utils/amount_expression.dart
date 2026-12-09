/// Calculator state for the amount keypad: digits, '.', and the operators
/// + − × ÷ so a split bill like "1240÷4" or "120+45" can be typed directly.
/// × and ÷ bind before + and −. Each number keeps at most two decimals.
class AmountExpression {
  static const operators = ['+', '−', '×', '÷'];
  static const _maxLength = 24;

  String text;

  AmountExpression([this.text = '0']);

  bool get hasOperator => text.contains(RegExp('[+−×÷]'));

  String get _lastNumber {
    final parts = text.split(RegExp('[+−×÷]'));
    return parts.last;
  }

  void press(String key) {
    if (key == 'backspace') {
      text = text.length > 1 ? text.substring(0, text.length - 1) : '0';
      return;
    }
    if (key == 'clear') {
      text = '0';
      return;
    }
    if (text.length >= _maxLength) return;

    if (operators.contains(key)) {
      final last = text[text.length - 1];
      if (operators.contains(last)) {
        text = text.substring(0, text.length - 1) + key;
      } else if (last == '.') {
        text = text.substring(0, text.length - 1) + key;
      } else {
        text += key;
      }
      return;
    }

    final current = _lastNumber;
    if (key == '.') {
      if (current.contains('.')) return;
      text += current.isEmpty ? '0.' : '.';
      return;
    }

    // Digit
    final dot = current.indexOf('.');
    if (dot != -1 && current.length - dot > 2) return;
    if (current.replaceAll('.', '').length >= 9) return;
    if (current == '0') {
      text = text.substring(0, text.length - 1) + key;
    } else {
      text += key;
    }
  }

  /// The value of the expression, rounded to paise, or null when it cannot
  /// be computed (for example division by zero). A trailing operator is
  /// ignored, so "120+" evaluates to 120.
  double? evaluate() {
    var expr = text;
    while (expr.isNotEmpty && operators.contains(expr[expr.length - 1])) {
      expr = expr.substring(0, expr.length - 1);
    }
    if (expr.isEmpty) return 0;

    final tokens = RegExp(
      r'[0-9.]+|[+−×÷]',
    ).allMatches(expr).map((m) => m.group(0)!).toList();

    // First pass: × and ÷
    final terms = <double>[];
    final signs = <String>[];
    double? value = double.tryParse(tokens[0]);
    if (value == null) return null;
    for (var i = 1; i + 1 < tokens.length; i += 2) {
      final op = tokens[i];
      final next = double.tryParse(tokens[i + 1]);
      if (next == null) return null;
      if (op == '×') {
        value = value! * next;
      } else if (op == '÷') {
        if (next == 0) return null;
        value = value! / next;
      } else {
        terms.add(value!);
        signs.add(op);
        value = next;
      }
    }
    terms.add(value!);

    var result = terms[0];
    for (var i = 0; i < signs.length; i++) {
      result = signs[i] == '+' ? result + terms[i + 1] : result - terms[i + 1];
    }
    return (result * 100).roundToDouble() / 100;
  }
}
