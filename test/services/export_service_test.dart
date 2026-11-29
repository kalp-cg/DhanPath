import 'package:flutter_test/flutter_test.dart';
import 'package:dhanpath/services/export_service.dart';

void main() {
  group('isDateWithinInclusiveRange', () {
    test('includes the start date and the full end date', () {
      final start = DateTime(2026, 4, 1);
      final end = DateTime(2027, 3, 31);

      expect(isDateWithinInclusiveRange(start, start, end), isTrue);
      expect(
        isDateWithinInclusiveRange(DateTime(2027, 3, 31, 23, 59), start, end),
        isTrue,
      );
    });

    test('excludes dates outside the selected range', () {
      final start = DateTime(2026, 4, 1);
      final end = DateTime(2027, 3, 31);

      expect(
        isDateWithinInclusiveRange(DateTime(2026, 3, 31, 23, 59), start, end),
        isFalse,
      );
      expect(
        isDateWithinInclusiveRange(DateTime(2027, 4, 1), start, end),
        isFalse,
      );
    });
  });
}
