import 'package:dhanpath/services/awaaz/indic_text.dart';
import 'package:flutter_test/flutter_test.dart';

String n(String s) => IndicText.normalize(s).text;

void main() {
  test('native digits become ASCII', () {
    expect(n('રમેશને ૫૦૦ આપ્યા'), 'રમેશને 500 આપ્યા');
    expect(n('५०० रमेश को दिए'), '500 रमेश को दिए');
  });

  test('Hindi number words', () {
    expect(n('पाँच सौ रुपये'), '500 रुपये');
    expect(n('सौ रुपये चाय'), '100 रुपये चाय');
    expect(n('दो हज़ार पाँच सौ'), '2500');
    expect(n('डेढ़ हजार'), '1500');
    expect(n('साढ़े तीन सौ'), '350');
    expect(n('पचास का दूध'), '50 का दूध');
    expect(n('एक लाख'), '100000');
  });

  test('Gujarati number words, including fused hundreds', () {
    expect(n('પાંચસો રૂપિયા'), '500 રૂપિયા');
    expect(n('બસો'), '200');
    expect(n('હજાર'), '1000');
    expect(n('પચાસ ચા'), '50 ચા');
    expect(n('બે હજાર'), '2000');
  });

  test('romanised words count only next to a multiplier or rupee word', () {
    expect(n('paanch sau petrol'), '500 petrol');
    expect(n('do hazaar rent'), '2000 rent');
    expect(n('das rupaye chai'), '10 rupaye chai');
    expect(n('5 hazaar'), '5000');
    expect(n('do it now'), 'do it now');
    expect(n('one chai please'), 'one chai please');
    expect(n('so I paid 20'), 'so I paid 20');
  });

  test('ambiguous Hindi words are not numbers on their own', () {
    expect(n('रमेश को 500 दे दो'), 'रमेश को 500 दे दो');
    expect(n('दो सौ'), '200');
  });

  test('separators and punctuation', () {
    expect(n('2,000 rent'), '2000 rent');
    expect(n('1,00,000'), '100000');
    expect(n('पाँच सौ, बीस चाय'), '500, 20 चाय');
    expect(n('₹500'), '₹ 500');
  });

  test('reports when an amount came from words', () {
    expect(IndicText.normalize('500 chai').usedWords, isFalse);
    expect(IndicText.normalize('पाँच सौ chai').usedWords, isTrue);
  });
}
