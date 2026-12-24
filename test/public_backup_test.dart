import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/services/backup/public_backup_archive.dart';

void main() {
  test('backup file name uses date and time and round trips', () {
    final at = DateTime(2026, 12, 24, 15, 30, 12);
    final name = PublicBackupArchive.backupFileName(at);
    expect(name, 'library_backup_20261224_153012.json');
    expect(PublicBackupArchive.isBackupFileName(name), isTrue);
    expect(PublicBackupArchive.parseBackupDate(name), at);
    expect(PublicBackupArchive.isBackupFileName('notes.json'), isFalse);
    expect(PublicBackupArchive.parseBackupDate('library_backup_bad.json'), isNull);
  });

  test('encryption round trip and wrong pin rejection', () {
    const payload = '{"products":[{"id":1}],"sales":[]}';
    final encrypted = PublicBackupArchive.encrypt(payload, '1234');
    expect(PublicBackupArchive.isEncrypted(encrypted), isTrue);
    expect(encrypted.contains('products'), isFalse);
    expect(PublicBackupArchive.decrypt(encrypted, '1234'), payload);
    expect(
      () => PublicBackupArchive.decrypt(encrypted, '9999'),
      throwsA(isA<FormatException>()),
    );
    expect(PublicBackupArchive.decrypt(payload, '1234'), payload);
  });

  test('backup content is parsed and validated', () {
    final parsed = PublicBackupArchive.parseBackup('{"products":[1,2],"settings":[]}');
    expect(parsed['products'], isA<List>());
    expect(() => PublicBackupArchive.parseBackup('not json'), throwsA(isA<FormatException>()));
    expect(() => PublicBackupArchive.parseBackup('{"a":1}'), throwsA(isA<FormatException>()));
  });

  test('writes, rotates and lists backups newest first', () async {
    final dir = await Directory.systemTemp.createTemp('pally_backup_test_');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final archive = PublicBackupArchive(maxCopies: 3);
    final base = DateTime(2026, 12, 24, 10, 0, 0);
    for (var i = 0; i < 5; i++) {
      await archive.writeBackup(
        directory: dir,
        content: '{"products":[$i]}',
        at: base.add(Duration(minutes: i)),
      );
    }
    final entries = await archive.listBackups(dir);
    expect(entries.length, 3);
    expect(entries.first.name, 'library_backup_20261224_100004.json');
    expect(entries.last.name, 'library_backup_20261224_100002.json');
    expect(entries.every((e) => e.sizeBytes > 0), isTrue);

    final latest = await archive.latestBackup(dir);
    expect(latest, isNotNull);
    expect(await archive.readBackup(latest!), '{"products":[4]}');
  });

  test('encrypted backup needs the pin to read back', () async {
    final dir = await Directory.systemTemp.createTemp('pally_backup_enc_');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final archive = PublicBackupArchive(maxCopies: 2);
    final file = await archive.writeBackup(
      directory: dir,
      content: '{"products":[1]}',
      at: DateTime(2026, 12, 24, 12, 0, 0),
      pin: '4321',
    );
    final raw = await file.readAsString();
    expect(PublicBackupArchive.isEncrypted(raw), isTrue);
    expect(await archive.readBackup(file, pin: '4321'), '{"products":[1]}');
    expect(() => archive.readBackup(file), throwsA(isA<FormatException>()));
    expect(() => archive.readBackup(file, pin: '0000'), throwsA(isA<FormatException>()));
  });

  test('missing directory lists nothing and finds no latest', () async {
    final dir = Directory('${Directory.systemTemp.path}/pally_missing_dir_12345');
    final archive = PublicBackupArchive();
    expect(await archive.listBackups(dir), isEmpty);
    expect(await archive.latestBackup(dir), isNull);
  });
}
