import 'package:flutter_test/flutter_test.dart';
import 'package:dhanpath/services/notification_service.dart';

void main() {
  bool gate(DateTime now, {bool quiet = true, String? day, int sent = 0}) =>
      NotificationService.canSendInsight(
        now: now,
        quietHoursEnabled: quiet,
        lastDay: day,
        sentToday: sent,
      );

  test('quiet hours block 22:00 to 07:59', () {
    expect(gate(DateTime(2026, 11, 18, 22)), isFalse);
    expect(gate(DateTime(2026, 11, 18, 2)), isFalse);
    expect(gate(DateTime(2026, 11, 18, 7, 59)), isFalse);
    expect(gate(DateTime(2026, 11, 18, 8)), isTrue);
    expect(gate(DateTime(2026, 11, 18, 21, 59)), isTrue);
  });

  test('quiet hours can be disabled', () {
    expect(gate(DateTime(2026, 11, 18, 23), quiet: false), isTrue);
  });

  test('daily cap applies to the same day only', () {
    final noon = DateTime(2026, 11, 18, 12);
    expect(gate(noon, day: '2026-11-18', sent: 1), isTrue);
    expect(
      gate(noon, day: '2026-11-18', sent: NotificationService.maxInsightsPerDay),
      isFalse,
    );
    expect(gate(noon, day: '2026-11-17', sent: 99), isTrue);
  });
}
