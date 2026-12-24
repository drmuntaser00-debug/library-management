import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import '../../data/database/app_database.dart';
import '../../data/repositories/settings_repository.dart';
import 'lan_sync_client.dart';

/// وضع الجهاز تجاه المركز: مستقل، مضيف (مركز ببياناته)، أو عميل للمركز.
enum HubDeviceMode { standalone, host, client }

/// إعدادات وضع المركز المحفوظة على الجهاز.
class HubClientConfig {
  const HubClientConfig({
    this.mode = HubDeviceMode.standalone,
    this.hubUrl = '',
    this.token = '',
    this.username = '',
    this.role = '',
  });

  final HubDeviceMode mode;
  final String hubUrl;
  final String token;
  final String username;
  final String role;

  bool get isClient => mode == HubDeviceMode.client;
  bool get isConfigured => hubUrl.trim().isNotEmpty && token.trim().isNotEmpty;

  HubClientConfig copyWith({
    HubDeviceMode? mode,
    String? hubUrl,
    String? token,
    String? username,
    String? role,
  }) {
    return HubClientConfig(
      mode: mode ?? this.mode,
      hubUrl: hubUrl ?? this.hubUrl,
      token: token ?? this.token,
      username: username ?? this.username,
      role: role ?? this.role,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'mode': mode.name,
        'hub_url': hubUrl,
        'token': token,
        'username': username,
        'role': role,
      };

  String encode() => jsonEncode(toJson());

  factory HubClientConfig.decode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const HubClientConfig();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const HubClientConfig();
      final map = <String, dynamic>{
        for (final entry in decoded.entries) '${entry.key}': entry.value,
      };
      var mode = HubDeviceMode.standalone;
      for (final value in HubDeviceMode.values) {
        if (value.name == map['mode']) mode = value;
      }
      String text(String key) => map[key] is String ? map[key] as String : '';
      return HubClientConfig(
        mode: mode,
        hubUrl: text('hub_url'),
        token: text('token'),
        username: text('username'),
        role: text('role'),
      );
    } catch (_) {
      return const HubClientConfig();
    }
  }
}

/// جلسة دخول عميل على المركز بعد التحقق من اسم المستخدم وكلمة المرور.
class HubClientSession {
  const HubClientSession({
    required this.hubUrl,
    required this.token,
    required this.username,
    this.role = '',
    this.displayName = '',
  });

  final String hubUrl;
  final String token;
  final String username;
  final String role;
  final String displayName;
}

class HubAuthException implements Exception {
  const HubAuthException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// تسجيل دخول عميل المركز بالاسم وكلمة المرور والحصول على رمز جلسة.
class HubClientAuth {
  HubClientAuth._();

  static Future<HubClientSession> login({
    required String hubUrl,
    required String username,
    required String password,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final base = hubUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (base.isEmpty) throw const HubAuthException('HUB_URL_INVALID');
    final uri = Uri.tryParse('$base/api/auth/login');
    if (uri == null) throw const HubAuthException('HUB_URL_INVALID');
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.postUrl(uri).timeout(timeout);
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(<String, String>{
        'username': username.trim(),
        'password': password,
      }));
      final response = await request.close().timeout(timeout);
      final body = await utf8.decoder.bind(response).join().timeout(timeout);
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw const HubAuthException('HUB_AUTH_INVALID');
      }
      if (response.statusCode != 200) {
        throw HubAuthException('HUB_AUTH_${response.statusCode}');
      }
      final decoded = jsonDecode(body);
      if (decoded is! Map) throw const HubAuthException('HUB_AUTH_BAD_RESPONSE');
      final token = '${decoded['token'] ?? ''}'.trim();
      if (token.isEmpty) throw const HubAuthException('HUB_AUTH_NO_TOKEN');
      return HubClientSession(
        hubUrl: base,
        token: token,
        username: username.trim(),
        role: '${decoded['role'] ?? ''}',
        displayName: '${decoded['fullName'] ?? decoded['full_name'] ?? username.trim()}',
      );
    } on HubAuthException {
      rethrow;
    } catch (_) {
      throw const HubAuthException('HUB_UNREACHABLE');
    } finally {
      client.close(force: true);
    }
  }
}

/// تغيير محلي في انتظار الدفع للمركز عند عودة الاتصال.
class PendingSyncChange {
  const PendingSyncChange({
    required this.entity,
    required this.entityId,
    required this.operation,
    this.data = const <String, dynamic>{},
    required this.updatedAt,
  });

  final String entity;
  final String entityId;
  final String operation;
  final Map<String, dynamic> data;
  final DateTime updatedAt;

  String get identity => '$entity|$entityId';

  Map<String, dynamic> toMap() => <String, dynamic>{
        'entity': entity,
        'entityId': entityId,
        'operation': operation,
        'data': data,
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory PendingSyncChange.fromMap(Map<String, dynamic> map) {
    final rawData = map['data'];
    return PendingSyncChange(
      entity: '${map['entity'] ?? ''}',
      entityId: '${map['entityId'] ?? ''}',
      operation: '${map['operation'] ?? 'update'}',
      data: rawData is Map
          ? <String, dynamic>{
              for (final entry in rawData.entries) '${entry.key}': entry.value,
            }
          : <String, dynamic>{},
      updatedAt: DateTime.tryParse('${map['updatedAt'] ?? ''}') ?? DateTime.now(),
    );
  }
}

/// تخزين طابور التغييرات المعلقة (قابل للاستبدال في الاختبارات).
abstract class HubQueueStorage {
  Future<List<String>> read();
  Future<void> write(List<String> items);
}

/// تخزين الطابور في SharedPreferences على الجهاز.
class SharedPreferencesHubQueueStorage implements HubQueueStorage {
  const SharedPreferencesHubQueueStorage();

  static const String storageKey = 'hub_pending_changes_v1';

  @override
  Future<List<String>> read() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getStringList(storageKey) ?? const <String>[];
    } catch (_) {
      return const <String>[];
    }
  }

  @override
  Future<void> write(List<String> items) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(storageKey, items);
    } catch (_) {}
  }
}

/// ذاكرة بسيطة للاختبارات.
class MemoryHubQueueStorage implements HubQueueStorage {
  List<String> _items = <String>[];

  @override
  Future<List<String>> read() async => List<String>.from(_items);

  @override
  Future<void> write(List<String> items) async {
    _items = List<String>.from(items);
  }
}

/// طابور التغييرات المعلقة: يدمج آخر تعديل لكل سجل، ويحفظه محلياً،
/// ولا يفرغه إلا بعد نجاح الإرسال للمركز (عمل بلا إنترنت أولاً).
class HubPendingQueue {
  HubPendingQueue(this._storage, {this.maxEntries = 500});

  final HubQueueStorage _storage;
  final int maxEntries;

  Future<List<PendingSyncChange>> pending() async {
    final raw = await _storage.read();
    final result = <PendingSyncChange>[];
    for (final item in raw) {
      try {
        final decoded = jsonDecode(item);
        if (decoded is Map) {
          result.add(PendingSyncChange.fromMap(
            <String, dynamic>{
              for (final entry in decoded.entries) '${entry.key}': entry.value,
            },
          ));
        }
      } catch (_) {}
    }
    return result;
  }

  Future<int> count() async => (await pending()).length;

  /// يضيف تغييراً؛ لو نفس السجل موجود يستبدله بأحدث نسخة.
  Future<void> enqueue(PendingSyncChange change) async {
    final items = await pending();
    items.removeWhere((item) => item.identity == change.identity);
    items.add(change);
    while (items.length > maxEntries) {
      items.removeAt(0);
    }
    await _save(items);
  }

  Future<void> removeIdentity(String entity, String entityId) async {
    final items = await pending();
    items.removeWhere((item) => item.entity == entity && item.entityId == entityId);
    await _save(items);
  }

  Future<void> clear() => _storage.write(const <String>[]);

  /// يرسل كل المعلّق عبر [sender]؛ عند النجاح يفرغ الطابور، وعند الفشل يبقيه.
  Future<int> flush(Future<void> Function(List<PendingSyncChange> batch) sender) async {
    final items = await pending();
    if (items.isEmpty) return 0;
    try {
      await sender(items);
      await clear();
      return items.length;
    } catch (_) {
      return 0;
    }
  }

  Future<void> _save(List<PendingSyncChange> items) async {
    await _storage.write(
      items.map((item) => jsonEncode(item.toMap())).toList(),
    );
  }
}

/// خدمة وضع عميل المركز: حفظ الإعدادات، الدخول، والمزامنة مع تراجع
/// تلقائي للعمل المحلي عند تعذر الوصول للمركز.
class HubClientService {
  HubClientService({
    required AppDatabase appDatabase,
    required SettingsRepository settingsRepository,
  })  : _appDatabase = appDatabase,
        _settingsRepository = settingsRepository;

  final AppDatabase _appDatabase;
  final SettingsRepository _settingsRepository;

  static const String configKey = 'hub_client_config_v1';

  Future<HubClientConfig> loadConfig() async {
    final raw = await _settingsRepository.getString(configKey, fallback: '');
    return HubClientConfig.decode(raw);
  }

  Future<HubClientConfig> saveConfig(HubClientConfig config) async {
    await _settingsRepository.setValue(configKey, config.encode());
    return config;
  }

  Future<HubClientSession> login({
    required String hubUrl,
    required String username,
    required String password,
  }) async {
    final session = await HubClientAuth.login(
      hubUrl: hubUrl,
      username: username,
      password: password,
    );
    await saveConfig(
      HubClientConfig(
        mode: HubDeviceMode.client,
        hubUrl: session.hubUrl,
        token: session.token,
        username: session.username,
        role: session.role,
      ),
    );
    return session;
  }

  Future<void> disconnect() async {
    final current = await loadConfig();
    await saveConfig(current.copyWith(mode: HubDeviceMode.standalone, token: ''));
  }

  /// يزامن مع المركز إن كان الجهاز في وضع العميل؛ ويرجع النتيجة
  /// (وعند فشل الاتصال تبقى البيانات المحلية والطابور كما هي للعمل أوفلاين).
  Future<LanSyncClientResult> syncNow({
    required String deviceId,
    required String deviceName,
  }) async {
    final config = await loadConfig();
    if (!config.isClient || !config.isConfigured) {
      final result = LanSyncClientResult();
      result.error = 'HUB_NOT_CONFIGURED';
      return result;
    }
    return LanSyncClient.sync(
      hubUrl: config.hubUrl,
      token: config.token,
      deviceId: deviceId,
      deviceName: deviceName,
      appDatabase: _appDatabase,
      settingsRepository: _settingsRepository,
    );
  }
}
