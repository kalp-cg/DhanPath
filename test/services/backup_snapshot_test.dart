import 'package:dhanpath/services/backup_snapshot.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('packages the database and optional WAL as a versioned snapshot', () {
    final database = [83, 81, 76, 105, 116, 101];
    final wal = [87, 65, 76];

    final snapshot = BackupSnapshot.encode(database, wal);
    final files = BackupSnapshot.decode(snapshot);

    expect(BackupSnapshot.hasHeader(snapshot), isTrue);
    expect(files.database, database);
    expect(files.wal, wal);
  });

  test('supports snapshots without a WAL file', () {
    final database = [83, 81, 76, 105, 116, 101];

    final files = BackupSnapshot.decode(BackupSnapshot.encode(database));

    expect(files.database, database);
    expect(files.wal, isNull);
  });

  test('rejects malformed or oversized snapshot lengths', () {
    expect(() => BackupSnapshot.decode([1, 2, 3]), throwsFormatException);

    final valid = BackupSnapshot.encode([1]);
    valid[5] = 0xFF;
    expect(() => BackupSnapshot.decode(valid), throwsFormatException);
  });

  test('packages and decodes v2 snapshots with local receipt attachments', () {
    final db = [83, 81, 76, 105, 116, 101];
    final wal = [87, 65, 76];
    final attachments = {
      'rcpt_1.jpg': [10, 20, 30],
      'manifest.json': [123, 125],
    };

    final encoded = BackupSnapshot.encode(db, wal, attachments);
    final bundle = BackupSnapshot.decodeBundle(encoded);
    expect(BackupSnapshot.hasHeader(encoded), isTrue);
    expect(bundle.database, db);
    expect(bundle.wal, wal);
    expect(bundle.attachments['rcpt_1.jpg'], [10, 20, 30]);
    expect(bundle.attachments['manifest.json'], [123, 125]);
  });
}
