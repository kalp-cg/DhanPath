import 'package:cryptography/cryptography.dart';
import 'package:dhanpath/services/backup_cipher.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const password = 'secure-backup-phrase';
  final cipher = BackupCipher();

  test(
    'encrypted backups round-trip without exposing the source bytes',
    () async {
      final source = List<int>.generate(128, (index) => index);

      final encrypted = await cipher.encrypt(source, password);

      expect(cipher.hasHeader(encrypted), isTrue);
      expect(encrypted, isNot(equals(source)));
      expect(await cipher.decrypt(encrypted, password), source);
    },
  );

  test('rejects an incorrect passphrase and tampered backup bytes', () async {
    final encrypted = await cipher.encrypt([1, 2, 3, 4], password);
    final tampered = [...encrypted];
    tampered[tampered.length - 1] ^= 1;

    await expectLater(
      cipher.decrypt(encrypted, 'another-backup-phrase'),
      throwsA(isA<SecretBoxAuthenticationError>()),
    );
    await expectLater(
      cipher.decrypt(tampered, password),
      throwsA(isA<SecretBoxAuthenticationError>()),
    );
  });

  test('rejects unsupported formats and short passphrases', () async {
    expect(cipher.hasHeader([1, 2, 3, 4, 5]), isFalse);
    await expectLater(cipher.encrypt([1], 'short'), throwsArgumentError);
    await expectLater(
      cipher.decrypt([1, 2, 3], password),
      throwsFormatException,
    );
  });
}
