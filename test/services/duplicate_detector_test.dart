import 'package:flutter_test/flutter_test.dart';
import 'package:dhanpath/services/duplicate_detector.dart';

void main() {
  final t = DateTime(2026, 11, 18, 13, 0, 0);
  bool dup(String? a, String? b, {Duration gap = Duration.zero}) =>
      DuplicateDetector.isDuplicate(
        reference: a,
        date: t.add(gap),
        existingReference: b,
        existingDate: t,
      );
  const push = DuplicateDetector.pushReference;

  test('different strong references are separate payments', () {
    expect(dup('631245789012', '631245789999'), isFalse);
  });

  test('equal strong references are the same payment', () {
    expect(dup('631245789012', '631245789012', gap: const Duration(minutes: 1)), isTrue);
  });

  test('weak references (words, short ids) fall back to the time window', () {
    expect(dup('of', 'no'), isTrue);
    expect(dup('12345', '99999'), isTrue);
    expect(DuplicateDetector.strongReference('of'), isNull);
    expect(DuplicateDetector.strongReference('UPI-NOTIF'), isNull);
  });

  test('bank SMS and UPI app notification for one payment collapse', () {
    expect(dup('631245789012', push, gap: const Duration(minutes: 3)), isTrue);
    expect(dup(push, '631245789012', gap: const Duration(minutes: 3)), isTrue);
  });

  test('two app notifications minutes apart are two payments', () {
    expect(dup(push, push, gap: const Duration(minutes: 5)), isFalse);
  });

  test('the same notification re-delivered collapses', () {
    expect(dup(push, push, gap: const Duration(seconds: 10)), isTrue);
  });

  test('matchesAny checks every candidate row', () {
    final rows = [
      {'date': t.toIso8601String(), 'reference': '631245789999'},
      {'date': t.toIso8601String(), 'reference': '631245789012'},
    ];
    expect(
      DuplicateDetector.matchesAny(reference: '631245789012', date: t, candidates: rows),
      isTrue,
    );
    expect(
      DuplicateDetector.matchesAny(reference: '700000000001', date: t, candidates: rows),
      isFalse,
    );
  });
}
