import 'package:flutter_test/flutter_test.dart';
import 'package:dhanpath/utils/financial_year.dart';

void main() {
  group('financialYearFor', () {
    test('uses April through March and formats the range', () {
      final range = financialYearFor(DateTime(2026, 11, 14));

      expect(range.startDate, DateTime(2026, 4, 1));
      expect(range.endDate, DateTime(2027, 3, 31));
      expect(range.label, 'FY 2026–27');
    });

    test('maps January to the previous April and supports prior years', () {
      final current = financialYearFor(DateTime(2027, 1, 2));
      final previous = financialYearFor(DateTime(2027, 1, 2), yearsAgo: 1);

      expect(current.startDate, DateTime(2026, 4, 1));
      expect(previous.startDate, DateTime(2025, 4, 1));
      expect(previous.label, 'FY 2025–26');
    });
  });
}
