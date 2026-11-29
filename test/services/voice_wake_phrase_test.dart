import 'package:flutter_test/flutter_test.dart';
import 'package:dhanpath/services/compound_voice_parser.dart';

void main() {
  List<double> amounts(String s) =>
      CompoundVoiceParser.parse(s).map((i) => i.amount).toList();

  test('wake phrase at the start is ignored', () {
    expect(amounts('Hey General 100 chai'), [100]);
    expect(amounts('hey boss 100 chai'), [100]);
  });

  test('pauses joined by the voice session become separate items', () {
    expect(amounts('100 chai, 20 auto'), [100, 20]);
  });

  test('wake phrase in the middle separates items', () {
    expect(amounts('100 chai hey general 20 auto'), [100, 20]);
    expect(amounts('Hey General 100 chai, hey boss, 20 auto'), [100, 20]);
  });

  test('the wake word alone produces nothing', () {
    expect(amounts('hey general'), isEmpty);
  });
}
