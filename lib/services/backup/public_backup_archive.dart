import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// أرشفة النسخ الاحتياطية خارج مساحة التطبيق الخاصة (مجلد عام يختاره المستخدم):
/// تسمية بالتاريخ والوقت، تدوير آخر N نسخ، وفك استعادة، وتشفير اختياري بـ PIN.
/// كل العمليات على ملفات محلية بلا إنترنت.
class BackupArchiveEntry {
  const BackupArchiveEntry({
    required this.name,
    required this.path,
    required this.sizeBytes,
    this.modifiedAt,
  });

  final String name;
  final String path;
  final int sizeBytes;
  final DateTime? modifiedAt;
}

class PublicBackupArchive {
  PublicBackupArchive({this.maxCopies = 10});

  /// أقصى عدد نسخ يُحتفظ بها في المجلد العام (الأقدم يُحذف تلقائياً).
  final int maxCopies;

  static const String filePrefix = 'library_backup_';
  static const String fileSuffix = '.json';
  static const String encryptedPrefix = 'LIBENC1:';

  /// اسم نسخة بتاريخ ووقت: library_backup_20261224_153012.json
  static String backupFileName(DateTime at) {
    String two(int value) => value.toString().padLeft(2, '0');
    final stamp = '${at.year}${two(at.month)}${two(at.day)}_'
        '${two(at.hour)}${two(at.minute)}${two(at.second)}';
    return '$filePrefix$stamp$fileSuffix';
  }

  /// هل الاسم يتبع نمط نسخ التطبيق؟
  static bool isBackupFileName(String name) =>
      name.startsWith(filePrefix) && name.endsWith(fileSuffix);

  /// تاريخ النسخة المستخرج من اسمها (أو null).
  static DateTime? parseBackupDate(String name) {
    if (!isBackupFileName(name)) return null;
    final core = name.substring(filePrefix.length, name.length - fileSuffix.length);
    final parts = core.split('_');
    if (parts.length != 2) return null;
    final date = parts[0];
    final time = parts[1];
    if (date.length != 8 || time.length != 6) return null;
    final year = int.tryParse(date.substring(0, 4));
    final month = int.tryParse(date.substring(4, 6));
    final day = int.tryParse(date.substring(6, 8));
    final hour = int.tryParse(time.substring(0, 2));
    final minute = int.tryParse(time.substring(2, 4));
    final second = int.tryParse(time.substring(4, 6));
    if (year == null || month == null || day == null || hour == null || minute == null || second == null) {
      return null;
    }
    return DateTime(year, month, day, hour, minute, second);
  }

  /// تشفير محتوى النسخة بـ PIN مبتدئ بكلمة سر مشتقة (SHA-256) + XOR بسيط
  /// مع ترويسة تحمل هوية التحقق. ليس بديلاً عن AES لكنه يحمي النسخة المحلية.
  static String encrypt(String json, String pin) {
    final payload = utf8.encode(json);
    final key = _deriveKey(pin);
    final out = List<int>.generate(payload.length, (i) => payload[i] ^ key[i % key.length]);
    final tag = _tag(payload, key);
    return '$encryptedPrefix$tag:${base64Encode(out)}';
  }

  static bool isEncrypted(String content) => content.startsWith(encryptedPrefix);

  /// فك التشفير بـ PIN؛ يرمي FormatException لو الـ PIN غلط أو المحتوى تالف.
  static String decrypt(String content, String pin) {
    if (!isEncrypted(content)) return content;
    final body = content.substring(encryptedPrefix.length);
    final split = body.indexOf(':');
    if (split <= 0) throw const FormatException('BACKUP_BAD_FORMAT');
    final tag = body.substring(0, split);
    final data = base64Decode(body.substring(split + 1));
    final key = _deriveKey(pin);
    final decoded = List<int>.generate(data.length, (i) => data[i] ^ key[i % key.length]);
    if (_tag(decoded, key) != tag) {
      throw const FormatException('BACKUP_BAD_PIN');
    }
    return utf8.decode(decoded);
  }

  static List<int> _deriveKey(String pin) {
    final digest = sha256.convert(utf8.encode('pally-backup:$pin'));
    return digest.bytes;
  }

  static String _tag(List<int> payload, List<int> key) {
    final digest = sha256.convert(<int>[...key, ...payload.take(32)]);
    return digest.toString().substring(0, 12);
  }

  /// يكتب نسخة جديدة في المجلد العام ويرجع الملف، ويدوّر النسخ القديمة.
  Future<File> writeBackup({
    required Directory directory,
    required String content,
    DateTime? at,
    String? pin,
  }) async {
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    final data = (pin != null && pin.trim().isNotEmpty)
        ? encrypt(content, pin.trim())
        : content;
    final file = File('${directory.path}${Platform.pathSeparator}${backupFileName(at ?? DateTime.now())}');
    await file.writeAsString(data, flush: true);
    await rotate(directory);
    return file;
  }

  /// يحذف أقدم النسخ بحيث يبقى [maxCopies] فقط.
  Future<int> rotate(Directory directory) async {
    final files = await _backupFiles(directory);
    if (files.length <= maxCopies) return 0;
    final excess = files.length - maxCopies;
    var removed = 0;
    for (final file in files.take(excess)) {
      try {
        await file.delete();
        removed++;
      } catch (_) {}
    }
    return removed;
  }

  Future<List<BackupArchiveEntry>> listBackups(Directory directory) async {
    final files = await _backupFiles(directory);
    final entries = <BackupArchiveEntry>[];
    for (final file in files) {
      var size = 0;
      try {
        size = await file.length();
      } catch (_) {}
      final name = file.uri.pathSegments.isEmpty ? file.path : file.uri.pathSegments.last;
      entries.add(
        BackupArchiveEntry(
          name: name,
          path: file.path,
          sizeBytes: size,
          modifiedAt: parseBackupDate(name) ?? await file.lastModified().catchError((_) => DateTime.now()),
        ),
      );
    }
    return entries.reversed.toList();
  }

  /// أحدث نسخة موجودة (لاستعادة أول تشغيل بعد التثبيت).
  Future<File?> latestBackup(Directory directory) async {
    final files = await _backupFiles(directory);
    return files.isEmpty ? null : files.last;
  }

  Future<List<File>> _backupFiles(Directory directory) async {
    if (!await directory.exists()) return <File>[];
    final files = <File>[];
    await for (final entity in directory.list()) {
      if (entity is File) {
        final name = entity.uri.pathSegments.isEmpty ? entity.path : entity.uri.pathSegments.last;
        if (isBackupFileName(name)) files.add(entity);
      }
    }
    files.sort((a, b) {
      final da = parseBackupDate(_nameOf(a)) ?? DateTime.fromMillisecondsSinceEpoch(0);
      final db = parseBackupDate(_nameOf(b)) ?? DateTime.fromMillisecondsSinceEpoch(0);
      return da.compareTo(db);
    });
    return files;
  }

  static String _nameOf(File file) =>
      file.uri.pathSegments.isEmpty ? file.path : file.uri.pathSegments.last;

  /// يحوّل ملف نسخة إلى نص JSON جاهز للاستعادة (يفك التشفير إن كان مشفراً).
  Future<String> readBackup(File file, {String? pin}) async {
    final content = await file.readAsString();
    if (!isEncrypted(content)) return content;
    if (pin == null || pin.trim().isEmpty) {
      throw const FormatException('BACKUP_PIN_REQUIRED');
    }
    return decrypt(content, pin.trim());
  }

  /// يحلل النص ويتحقق أنه نسخة صالحة (يحتوي جداول على الأقل).
  static Map<String, dynamic> parseBackup(String content) {
    final decoded = jsonDecode(content);
    if (decoded is! Map) throw const FormatException('BACKUP_BAD_FORMAT');
    final map = <String, dynamic>{
      for (final entry in decoded.entries) '${entry.key}': entry.value,
    };
    final hasTables = map.keys.any((key) => map[key] is List);
    if (!hasTables) throw const FormatException('BACKUP_BAD_FORMAT');
    return map;
  }
}
