import 'package:flutter_test/flutter_test.dart';
import 'package:dhanpath/widgets/merchant_rule_prompt.dart';

void main() {
  test('real merchants can be learned', () {
    expect(canLearnMerchant('Swiggy', 'Food & Dining'), isTrue);
  });

  test('parser placeholders and empty categories are never learned', () {
    expect(canLearnMerchant('UPI Payment', 'Food'), isFalse);
    expect(canLearnMerchant(' unknown upi ', 'Food'), isFalse);
    expect(canLearnMerchant('Swiggy', 'Uncategorized'), isFalse);
    expect(canLearnMerchant('', 'Food'), isFalse);
  });
}
