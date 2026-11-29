import 'package:flutter_test/flutter_test.dart';
import 'package:dhanpath/services/secure_storage_service.dart';

void main() {
  Duration? after(int n) => SecureStorageService.lockoutAfter(n);

  test('first attempts are free', () {
    for (var n = 0; n < SecureStorageService.freePinAttempts; n++) {
      expect(after(n), isNull);
    }
  });

  test('lockout escalates and is capped at one hour', () {
    expect(after(5), const Duration(seconds: 30));
    expect(after(6), const Duration(minutes: 1));
    expect(after(7), const Duration(minutes: 2));
    expect(after(11), const Duration(minutes: 32));
    expect(after(12), const Duration(hours: 1));
    expect(after(500), const Duration(hours: 1));
  });
}
