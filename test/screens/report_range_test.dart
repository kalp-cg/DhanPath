import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dhanpath/screens/reports_screen.dart';

void main() {
  final now = DateTime(2026, 12, 9, 15);

  test('this month compares with the same days of last month', () {
    final r = ReportRange.of(ReportPeriod.thisMonth, now);
    expect(r.start, DateTime(2026, 12, 1));
    expect(r.end, DateTime(2026, 12, 10));
    expect(r.prevStart, DateTime(2026, 11, 1));
    expect(r.prevEnd, DateTime(2026, 11, 10));
    expect(r.prevLabel, 'NOV');
  });

  test('31st clamps to a shorter previous month', () {
    final r = ReportRange.of(ReportPeriod.thisMonth, DateTime(2026, 3, 31));
    expect(r.prevEnd, DateTime(2026, 3, 1)); // all of February
  });

  test('last month is whole, compared with the month before', () {
    final r = ReportRange.of(ReportPeriod.lastMonth, now);
    expect(r.start, DateTime(2026, 11, 1));
    expect(r.end, DateTime(2026, 12, 1));
    expect(r.prevStart, DateTime(2026, 10, 1));
    expect(r.label, 'NOVEMBER');
  });

  test('custom range includes its last day and compares the same length', () {
    final r = ReportRange.of(
      ReportPeriod.custom,
      now,
      custom: DateTimeRange(
        start: DateTime(2026, 12, 1),
        end: DateTime(2026, 12, 7),
      ),
    );
    expect(r.contains(DateTime(2026, 12, 7, 23, 59)), isTrue);
    expect(r.contains(DateTime(2026, 12, 8)), isFalse);
    expect(r.prevStart, DateTime(2026, 11, 24));
    expect(r.prevLabel, 'PREVIOUS 7 DAYS');
  });
}
