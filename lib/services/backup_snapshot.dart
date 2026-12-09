import 'dart:convert';
import 'dart:typed_data';

import 'backup_cipher.dart';

class BackupSnapshot {
  static const _v1Header = [0x44, 0x48, 0x44, 0x42, 0x01]; // DHDB v1
  static const _v2Header = [0x44, 0x48, 0x44, 0x42, 0x02]; // DHDB v2 (+ attachments)
  static const _v1PrefixLength = 5 + 8 + 8;
  static const _v2PrefixLength = 5 + 8 + 8 + 4;

  static bool _matchesHeader(List<int> bytes, List<int> header) {
    if (bytes.length < header.length) return false;
    for (var i = 0; i < header.length; i++) {
      if (bytes[i] != header[i]) return false;
    }
    return true;
  }

  static bool hasHeader(List<int> bytes) =>
      _matchesHeader(bytes, _v1Header) || _matchesHeader(bytes, _v2Header);

  static Uint8List encode(
    List<int> database, [
    List<int> wal = const [],
    Map<String, List<int>> attachments = const {},
  ]) {
    if (attachments.isEmpty) {
      final totalLength = _v1PrefixLength + database.length + wal.length;
      if (database.isEmpty || totalLength > BackupCipher.maxPlaintextBytes) {
        throw const FormatException('The database backup is empty or too large.');
      }

      final bytes = Uint8List(totalLength);
      bytes.setRange(0, _v1Header.length, _v1Header);
      final lengths = ByteData.sublistView(bytes);
      lengths.setUint64(5, database.length, Endian.big);
      lengths.setUint64(13, wal.length, Endian.big);
      bytes.setRange(_v1PrefixLength, _v1PrefixLength + database.length, database);
      bytes.setRange(_v1PrefixLength + database.length, totalLength, wal);
      return bytes;
    }

    if (database.isEmpty) {
      throw const FormatException('The database backup is empty.');
    }

    final sortedKeys = attachments.keys.toList()..sort();
    final encodedEntries = <(List<int>, List<int>)>[];
    var attachmentTotal = 0;
    for (final key in sortedKeys) {
      final keyBytes = utf8.encode(key);
      final data = attachments[key]!;
      if (keyBytes.isEmpty || keyBytes.length > 1024) {
        throw const FormatException('Invalid backup attachment key length.');
      }
      attachmentTotal += 2 + keyBytes.length + 8 + data.length;
      encodedEntries.add((keyBytes, data));
    }

    final totalLength =
        _v2PrefixLength + database.length + wal.length + attachmentTotal;
    if (totalLength > BackupCipher.maxPlaintextBytes) {
      throw const FormatException('The database backup is too large.');
    }

    final bytes = Uint8List(totalLength);
    bytes.setRange(0, _v2Header.length, _v2Header);
    final headerData = ByteData.sublistView(bytes);
    headerData.setUint64(5, database.length, Endian.big);
    headerData.setUint64(13, wal.length, Endian.big);
    headerData.setUint32(21, encodedEntries.length, Endian.big);

    var offset = _v2PrefixLength;
    bytes.setRange(offset, offset + database.length, database);
    offset += database.length;
    bytes.setRange(offset, offset + wal.length, wal);
    offset += wal.length;

    for (final (keyBytes, data) in encodedEntries) {
      headerData.setUint16(offset, keyBytes.length, Endian.big);
      offset += 2;
      bytes.setRange(offset, offset + keyBytes.length, keyBytes);
      offset += keyBytes.length;
      headerData.setUint64(offset, data.length, Endian.big);
      offset += 8;
      bytes.setRange(offset, offset + data.length, data);
      offset += data.length;
    }
    return bytes;
  }

  static ({Uint8List database, Uint8List? wal}) decode(List<int> bytes) {
    final bundle = decodeBundle(bytes);
    return (database: bundle.database, wal: bundle.wal);
  }

  static ({
    Uint8List database,
    Uint8List? wal,
    Map<String, Uint8List> attachments,
  }) decodeBundle(List<int> bytes) {
    if (bytes.length > BackupCipher.maxPlaintextBytes || !hasHeader(bytes)) {
      throw const FormatException('The database snapshot format is invalid.');
    }

    if (_matchesHeader(bytes, _v1Header)) {
      if (bytes.length < _v1PrefixLength) {
        throw const FormatException('The database snapshot format is invalid.');
      }
      final lengths = ByteData.sublistView(Uint8List.fromList(bytes));
      final databaseLength = lengths.getUint64(5, Endian.big);
      final walLength = lengths.getUint64(13, Endian.big);
      if (databaseLength < 1 ||
          databaseLength > BackupCipher.maxPlaintextBytes ||
          walLength > BackupCipher.maxPlaintextBytes ||
          _v1PrefixLength + databaseLength + walLength != bytes.length) {
        throw const FormatException('The database snapshot lengths are invalid.');
      }

      final databaseEnd = _v1PrefixLength + databaseLength;
      return (
        database: Uint8List.fromList(bytes.sublist(_v1PrefixLength, databaseEnd)),
        wal: walLength == 0
            ? null
            : Uint8List.fromList(bytes.sublist(databaseEnd)),
        attachments: const {},
      );
    }

    if (bytes.length < _v2PrefixLength) {
      throw const FormatException('The database snapshot format is invalid.');
    }
    final raw = Uint8List.fromList(bytes);
    final headerData = ByteData.sublistView(raw);
    final databaseLength = headerData.getUint64(5, Endian.big);
    final walLength = headerData.getUint64(13, Endian.big);
    final attachmentCount = headerData.getUint32(21, Endian.big);
    if (databaseLength < 1 ||
        databaseLength > BackupCipher.maxPlaintextBytes ||
        walLength > BackupCipher.maxPlaintextBytes ||
        _v2PrefixLength + databaseLength + walLength > raw.length) {
      throw const FormatException('The database snapshot lengths are invalid.');
    }

    var offset = _v2PrefixLength;
    final dbBytes = Uint8List.fromList(raw.sublist(offset, offset + databaseLength));
    offset += databaseLength;
    final walBytes = walLength == 0
        ? null
        : Uint8List.fromList(raw.sublist(offset, offset + walLength));
    offset += walLength;

    final attachments = <String, Uint8List>{};
    for (var i = 0; i < attachmentCount; i++) {
      if (offset + 2 > raw.length) {
        throw const FormatException('Corrupt backup attachment header.');
      }
      final keyLen = headerData.getUint16(offset, Endian.big);
      offset += 2;
      if (keyLen == 0 || keyLen > 1024 || offset + keyLen + 8 > raw.length) {
        throw const FormatException('Invalid backup attachment key.');
      }
      final key = utf8.decode(raw.sublist(offset, offset + keyLen));
      offset += keyLen;
      final dataLen = headerData.getUint64(offset, Endian.big);
      offset += 8;
      if (dataLen > BackupCipher.maxPlaintextBytes || offset + dataLen > raw.length) {
        throw const FormatException('Invalid backup attachment length.');
      }
      attachments[key] = Uint8List.fromList(raw.sublist(offset, offset + dataLen));
      offset += dataLen;
    }

    if (offset != raw.length) {
      throw const FormatException('Trailing bytes in backup snapshot.');
    }

    return (database: dbBytes, wal: walBytes, attachments: attachments);
  }
}
