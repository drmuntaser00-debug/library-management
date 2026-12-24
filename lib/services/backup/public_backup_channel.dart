import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'public_backup_archive.dart';

/// ملف نسخة احتياطية موجود في المجلد العام (مجلد التنزيلات على أندرويد).
class PublicBackupFile {
  const PublicBackupFile({
    required this.name,
    required this.path,
    required this.sizeBytes,
    required this.modifiedAt,
  });

  final String name;

  /// مسار الملف أو رابط content:// على أندرويد.
  final String path;
  final int sizeBytes;
  final DateTime modifiedAt;

  String get sizeLabel {
    if (sizeBytes < 1024) return '$sizeBytes B';
    final kb = sizeBytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    return '${(kb / 1024).toStringAsFixed(1)} MB';
  }
}

/// واجهة تخزين النسخ الخارجي (قابلة للاستبدال في الاختبارات).
abstract class PublicBackupBridge {
  Future<PublicBackupFile> save(String name, String content);
  Future<List<PublicBackupFile>> list();
  Future<String> read(String path);
  Future<void> delete(String path);
}

/// الجسر الأصلي على أندرويد: MediaStore Downloads على أندرويد 10+ ومجلد
/// التنزيلات العام مع صلاحية التخزين على أندرويد 8-9.
class MethodChannelPublicBackupBridge implements PublicBackupBridge {
  const MethodChannelPublicBackupBridge();

  static const MethodChannel _channel = MethodChannel('pally/library_management/public_backup');

  @override
  Future<PublicBackupFile> save(String name, String content) async {
    final map = await _channel.invokeMapMethod<String, dynamic>(
      'saveBackup',
      <String, dynamic>{'name': name, 'content': content},
    );
    return _fromMap(map ?? const <String, dynamic>{});
  }

  @override
  Future<List<PublicBackupFile>> list() async {
    final raw = await _channel.invokeListMethod<dynamic>('listBackups') ?? const <dynamic>[];
    final files = <PublicBackupFile>[];
    for (final item in raw) {
      if (item is Map) {
        files.add(_fromMap(<String, dynamic>{
          for (final entry in item.entries) '${entry.key}': entry.value,
        }));
      }
    }
    return files;
  }

  @override
  Future<String> read(String path) async {
    final text = await _channel.invokeMethod<String>('readBackup', <String, dynamic>{'path': path});
    return text ?? '';
  }

  @override
  Future<void> delete(String path) async {
    await _channel.invokeMethod<bool>('deleteBackup', <String, dynamic>{'path': path});
  }

  static PublicBackupFile _fromMap(Map<String, dynamic> map) {
    final modified = map['modified'];
    final DateTime modifiedAt;
    if (modified is num) {
      modifiedAt = DateTime.fromMillisecondsSinceEpoch(modified.toInt());
    } else {
      modifiedAt = DateTime.tryParse('${map['modified'] ?? ''}') ?? DateTime.fromMillisecondsSinceEpoch(0);
    }
    final size = map['size'];
    return PublicBackupFile(
      name: '${map['name'] ?? ''}',
      path: '${map['path'] ?? ''}',
      sizeBytes: size is num ? size.toInt() : int.tryParse('$size') ?? 0,
      modifiedAt: modifiedAt,
    );
  }
}

/// جسر مجلد محلي (احتياطي على المنصات غير أندرويد والاختبارات).
class DirectoryPublicBackupBridge implements PublicBackupBridge {
  DirectoryPublicBackupBridge(this.directory);

  final Directory directory;

  @override
  Future<PublicBackupFile> save(String name, String content) async {
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    final file = File('${directory.path}${Platform.pathSeparator}$name');
    await file.writeAsString(content, flush: true);
    final stat = await file.stat();
    return PublicBackupFile(
      name: name,
      path: file.path,
      sizeBytes: stat.size,
      modifiedAt: stat.modified,
    );
  }

  @override
  Future<List<PublicBackupFile>> list() async {
    if (!await directory.exists()) return const <PublicBackupFile>[];
    final files = <PublicBackupFile>[];
    await for (final entity in directory.list()) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.isEmpty ? entity.path : entity.uri.pathSegments.last;
      if (!PublicBackupArchive.isBackupFileName(name)) continue;
      final stat = await entity.stat();
      files.add(
        PublicBackupFile(
          name: name,
          path: entity.path,
          sizeBytes: stat.size,
          modifiedAt: PublicBackupArchive.parseBackupDate(name) ?? stat.modified,
        ),
      );
    }
    return files;
  }

  @override
  Future<String> read(String path) => File(path).readAsString();

  @override
  Future<void> delete(String path) async {
    final file = File(path);
    if (await file.exists()) await file.delete();
  }
}

/// اختيار الجسر المناسب للمنصة الحالية.
class PublicBackupPlatform {
  PublicBackupPlatform._();

  static Future<PublicBackupBridge> resolve() async {
    if (!kIsWeb && Platform.isAndroid) {
      return const MethodChannelPublicBackupBridge();
    }
    final dir = await getApplicationDocumentsDirectory();
    return DirectoryPublicBackupBridge(
      Directory('${dir.path}${Platform.pathSeparator}LibraryManagerBackups'),
    );
  }
}
