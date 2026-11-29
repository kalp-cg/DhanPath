import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

class BackupCipher {
  static const minimumPassphraseLength = 12;
  static const maxPlaintextBytes = 64 * 1024 * 1024;
  static const _header = [0x44, 0x48, 0x50, 0x42, 0x01]; // DHPB v1
  static const _saltLength = 16;
  static const _nonceLength = 12;
  static const _macLength = 16;
  static const _minimumEnvelopeLength =
      5 + _saltLength + _nonceLength + _macLength + 1;

  static final _keyDerivation = Argon2id(
    parallelism: 1,
    memory: 19456,
    iterations: 2,
    hashLength: 32,
  );
  static final _cipher = AesGcm.with256bits();

  bool hasHeader(List<int> bytes) {
    if (bytes.length < _header.length) return false;
    for (var index = 0; index < _header.length; index++) {
      if (bytes[index] != _header[index]) return false;
    }
    return true;
  }

  Future<Uint8List> encrypt(List<int> plaintext, String passphrase) async {
    _validatePassphrase(passphrase);
    if (plaintext.isEmpty || plaintext.length > maxPlaintextBytes) {
      throw ArgumentError.value(
        plaintext.length,
        'plaintext.length',
        'Backup data must be between 1 byte and 64 MiB.',
      );
    }

    final random = Random.secure();
    final salt = List<int>.generate(_saltLength, (_) => random.nextInt(256));
    final nonce = List<int>.generate(_nonceLength, (_) => random.nextInt(256));
    final authenticatedData = [..._header, ...salt, ...nonce];
    final key = await _deriveKey(passphrase, salt);
    final secretBox = await _cipher.encrypt(
      plaintext,
      secretKey: key,
      nonce: nonce,
      aad: authenticatedData,
    );

    return Uint8List.fromList([
      ...authenticatedData,
      ...secretBox.mac.bytes,
      ...secretBox.cipherText,
    ]);
  }

  Future<Uint8List> decrypt(List<int> envelope, String passphrase) async {
    _validatePassphrase(passphrase);
    if (envelope.length < _minimumEnvelopeLength ||
        envelope.length > maxPlaintextBytes + _minimumEnvelopeLength ||
        !hasHeader(envelope)) {
      throw const FormatException('This is not a supported DhanPath backup.');
    }

    var offset = _header.length;
    final salt = envelope.sublist(offset, offset + _saltLength);
    offset += _saltLength;
    final nonce = envelope.sublist(offset, offset + _nonceLength);
    offset += _nonceLength;
    final authenticatedData = envelope.sublist(0, offset);
    final mac = Mac(envelope.sublist(offset, offset + _macLength));
    offset += _macLength;
    final cipherText = envelope.sublist(offset);

    final key = await _deriveKey(passphrase, salt);
    final plaintext = await _cipher.decrypt(
      SecretBox(cipherText, nonce: nonce, mac: mac),
      secretKey: key,
      aad: authenticatedData,
    );

    if (plaintext.isEmpty || plaintext.length > maxPlaintextBytes) {
      throw const FormatException('The backup data is invalid or too large.');
    }
    return Uint8List.fromList(plaintext);
  }

  Future<SecretKey> _deriveKey(String passphrase, List<int> salt) {
    return _keyDerivation.deriveKey(
      secretKey: SecretKey(utf8.encode(passphrase)),
      nonce: salt,
    );
  }

  void _validatePassphrase(String passphrase) {
    if (passphrase.runes.length < minimumPassphraseLength) {
      throw ArgumentError.value(
        passphrase.runes.length,
        'passphrase.runes.length',
        'Use at least 12 characters for a backup password.',
      );
    }
  }
}
