import 'dart:typed_data';

import 'backup_cipher.dart';

class BackupSnapshot {
  static const _header = [0x44, 0x48, 0x44, 0x42, 0x01]; // DHDB v1
  static const _prefixLength = 5 + 8 + 8;

  static bool hasHeader(List<int> bytes) {
    if (bytes.length < _header.length) return false;
    for (var index = 0; index < _header.length; index++) {
      if (bytes[index] != _header[index]) return false;
    }
    return true;
  }

  static Uint8List encode(List<int> database, [List<int> wal = const []]) {
    final totalLength = _prefixLength + database.length + wal.length;
    if (database.isEmpty || totalLength > BackupCipher.maxPlaintextBytes) {
      throw const FormatException('The database backup is empty or too large.');
    }

    final bytes = Uint8List(totalLength);
    bytes.setRange(0, _header.length, _header);
    final lengths = ByteData.sublistView(bytes);
    lengths.setUint64(5, database.length, Endian.big);
    lengths.setUint64(13, wal.length, Endian.big);
    bytes.setRange(_prefixLength, _prefixLength + database.length, database);
    bytes.setRange(_prefixLength + database.length, totalLength, wal);
    return bytes;
  }

  static ({Uint8List database, Uint8List? wal}) decode(List<int> bytes) {
    if (bytes.length < _prefixLength ||
        bytes.length > BackupCipher.maxPlaintextBytes ||
        !hasHeader(bytes)) {
      throw const FormatException('The database snapshot format is invalid.');
    }

    final lengths = ByteData.sublistView(Uint8List.fromList(bytes));
    final databaseLength = lengths.getUint64(5, Endian.big);
    final walLength = lengths.getUint64(13, Endian.big);
    if (databaseLength < 1 ||
        databaseLength > BackupCipher.maxPlaintextBytes ||
        walLength > BackupCipher.maxPlaintextBytes ||
        _prefixLength + databaseLength + walLength != bytes.length) {
      throw const FormatException('The database snapshot lengths are invalid.');
    }

    final databaseEnd = _prefixLength + databaseLength;
    return (
      database: Uint8List.fromList(bytes.sublist(_prefixLength, databaseEnd)),
      wal: walLength == 0
          ? null
          : Uint8List.fromList(bytes.sublist(databaseEnd)),
    );
  }
}
