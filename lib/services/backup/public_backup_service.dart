import '../../data/database/app_database.dart';
import '../../data/repositories/settings_repository.dart';
import 'backup_service.dart';
import 'public_backup_archive.dart';
import 'public_backup_channel.dart';

/// خدمة النسخ الاحتياطي خارج مساحة التطبيق: حفظ وتدوير آخر N نسخ،
/// تشفير اختياري بـ PIN، استعادة، ونسخة تلقائية يومية.
class PublicBackupService {
  PublicBackupService({
    required AppDatabase appDatabase,
    required SettingsRepository settingsRepository,
    PublicBackupBridge? bridge,
  })  : _appDatabase = appDatabase,
        _settingsRepository = settingsRepository,
        _bridge = bridge;

  final AppDatabase _appDatabase;
  final SettingsRepository _settingsRepository;
  PublicBackupBridge? _bridge;

  static const String kPinKey = 'backup_public_pin';
  static const String kAutoKey = 'backup_public_auto';
  static const String kKeepKey = 'backup_public_keep';
  static const int defaultKeep = 10;
  static const int autoIntervalHours = 24;

  Future<PublicBackupBridge> _resolveBridge() async {
    final existing = _bridge;
    if (existing != null) return existing;
    final created = await PublicBackupPlatform.resolve();
    _bridge = created;
    return created;
  }

  Future<String> loadPin() => _settingsRepository.getString(kPinKey, fallback: '');

  Future<bool> autoEnabled() => _settingsRepository.getBool(kAutoKey, fallback: true);

  Future<int> keepCount() async {
    final value = await _settingsRepository.getInt(kKeepKey, fallback: defaultKeep);
    return value < 1 ? defaultKeep : value;
  }

  Future<void> saveSettings({
    required bool auto,
    required int keep,
    required String pin,
  }) async {
    final safeKeep = keep < 1 ? defaultKeep : keep;
    await _settingsRepository.setValues(<String, String>{
      kAutoKey: auto ? '1' : '0',
      kKeepKey: '$safeKeep',
      kPinKey: pin.trim(),
    });
  }

  /// هل حان وقت النسخة التلقائية الدورية؟
  static bool autoBackupDue(DateTime? last, DateTime now, {int intervalHours = autoIntervalHours}) {
    if (last == null) return true;
    return now.difference(last).inHours >= intervalHours;
  }

  /// إنشاء نسخة الآن في المجلد العام (مع التشفير إن وُجد PIN) وتدوير القديم.
  Future<PublicBackupFile> saveNow({
    BackupService? backupService,
    String? pin,
    DateTime? at,
  }) async {
    final service = backupService ?? BackupService(_appDatabase);
    final json = await service.exportToJson();
    final savedPin = await loadPin();
    final effectivePin = (pin ?? savedPin).trim();
    final content = effectivePin.isEmpty ? json : PublicBackupArchive.encrypt(json, effectivePin);
    final bridge = await _resolveBridge();
    final when = at ?? DateTime.now();
    final file = await bridge.save(PublicBackupArchive.backupFileName(when), content);
    await service.markBackupDone(when);
    await _rotate(bridge, await keepCount());
    return file;
  }

  Future<int> _rotate(PublicBackupBridge bridge, int keep) async {
    final files = await bridge.list();
    if (files.length <= keep) return 0;
    files.sort((a, b) => a.name.compareTo(b.name));
    var removed = 0;
    for (final file in files.take(files.length - keep)) {
      try {
        await bridge.delete(file.path);
        removed++;
      } catch (_) {}
    }
    return removed;
  }

  /// كل النسخ في المجلد العام، الأحدث أولاً.
  Future<List<PublicBackupFile>> list() async {
    try {
      final bridge = await _resolveBridge();
      final files = await bridge.list();
      files.sort((a, b) => b.name.compareTo(a.name));
      return files;
    } catch (_) {
      return const <PublicBackupFile>[];
    }
  }

  Future<PublicBackupFile?> latest() async {
    final files = await list();
    return files.isEmpty ? null : files.first;
  }

  Future<void> delete(PublicBackupFile file) async {
    final bridge = await _resolveBridge();
    await bridge.delete(file.path);
  }

  /// قراءة محتوى نسخة (يفك التشفير بالـ PIN المحفوظ أو المعطى).
  Future<String> read(PublicBackupFile file, {String? pin}) async {
    final bridge = await _resolveBridge();
    final content = await bridge.read(file.path);
    if (!PublicBackupArchive.isEncrypted(content)) return content;
    final effectivePin = (pin ?? await loadPin()).trim();
    if (effectivePin.isEmpty) {
      throw const FormatException('BACKUP_PIN_REQUIRED');
    }
    return PublicBackupArchive.decrypt(content, effectivePin);
  }

  /// يفك تشفير محتوى نسخة (مثلاً ملف مختار من خارج التطبيق) بالـ PIN المعطى.
  String decodeContent(String content, {String? pin}) {
    if (!PublicBackupArchive.isEncrypted(content)) return content;
    final effectivePin = (pin ?? '').trim();
    if (effectivePin.isEmpty) {
      throw const FormatException('BACKUP_PIN_REQUIRED');
    }
    return PublicBackupArchive.decrypt(content, effectivePin);
  }

  /// النسخة التلقائية اليومية: تعمل لو مفعّلة والآخر نسخة أقدم من 24 ساعة.
  Future<bool> autoBackupIfDue({DateTime? now}) async {
    try {
      if (!await autoEnabled()) return false;
      final at = now ?? DateTime.now();
      final last = await BackupService(_appDatabase).lastBackupAt();
      if (!autoBackupDue(last, at)) return false;
      await saveNow(at: at);
      return true;
    } catch (_) {
      return false;
    }
  }
}
