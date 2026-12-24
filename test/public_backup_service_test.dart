import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/repositories/auth_repository.dart';
import 'package:library_management/data/repositories/settings_repository.dart';
import 'package:library_management/services/backup/backup_service.dart';
import 'package:library_management/services/backup/public_backup_archive.dart';
import 'package:library_management/services/backup/public_backup_channel.dart';
import 'package:library_management/services/backup/public_backup_service.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late Directory tempDir;
  late Directory backupDir;
  late AppDatabase db;
  late SettingsRepository settings;
  late PublicBackupService service;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('public_backup_service_');
    backupDir = Directory(p.join(tempDir.path, 'downloads'));
    db = await AppDatabase.open(
      path: p.join(tempDir.path, 'app.db'),
      factory: databaseFactoryFfi,
    );
    settings = SettingsRepository(db);
    service = PublicBackupService(
      appDatabase: db,
      settingsRepository: settings,
      bridge: DirectoryPublicBackupBridge(backupDir),
    );
  });

  tearDown(() async {
    await db.close();
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  test('autoBackupDue is true when never backed up or older than 24h', () {
    final now = DateTime(2026, 12, 24, 12);
    expect(PublicBackupService.autoBackupDue(null, now), isTrue);
    expect(PublicBackupService.autoBackupDue(now.subtract(const Duration(hours: 23)), now), isFalse);
    expect(PublicBackupService.autoBackupDue(now.subtract(const Duration(hours: 24)), now), isTrue);
  });

  test('saveNow writes outside app storage, encrypts with pin and rotates', () async {
    await AuthRepository(db).createUser(username: 'owner', password: 'secret1');
    await service.saveSettings(auto: true, keep: 2, pin: '1234');
    for (var i = 0; i < 3; i++) {
      await service.saveNow();
      await Future<void>.delayed(const Duration(milliseconds: 1100));
    }
    final files = await service.list();
    expect(files.length, 2);
    final raw = await File(files.first.path).readAsString();
    expect(PublicBackupArchive.isEncrypted(raw), isTrue);
    expect(raw.contains('"tables"'), isFalse);

    final content = await service.read(files.first, pin: '1234');
    final decoded = jsonDecode(content) as Map<String, dynamic>;
    expect(decoded['tables'], isA<Map>());
    expect((decoded['tables'] as Map).containsKey('users'), isTrue);
    await expectLater(service.read(files.first, pin: '0000'), throwsA(isA<FormatException>()));
    expect(await BackupService(db).lastBackupAt(), isNotNull);
  });

  test('encrypted backup requires pin when no pin is saved locally', () async {
    await service.saveNow(pin: '9999');
    final files = await service.list();
    expect(files, isNotEmpty);
    await expectLater(service.read(files.first), throwsA(isA<FormatException>()));
    final content = await service.read(files.first, pin: '9999');
    expect(content.contains('"tables"'), isTrue);
  });

  test('autoBackupIfDue respects toggle and 24h interval', () async {
    await AuthRepository(db).createUser(username: 'owner', password: 'secret1');
    expect(await service.autoBackupIfDue(), isTrue);
    expect((await service.list()).length, 1);
    expect(await service.autoBackupIfDue(), isFalse);
    expect(await service.autoBackupIfDue(now: DateTime.now().add(const Duration(hours: 25))), isTrue);
    expect((await service.list()).length, 2);

    await service.saveSettings(auto: false, keep: 5, pin: '');
    expect(await service.autoBackupIfDue(now: DateTime.now().add(const Duration(days: 5))), isFalse);
  });
}
