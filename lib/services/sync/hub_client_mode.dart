import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../../data/database/app_database.dart';
import '../../data/database/id_ranges.dart';
import '../../data/repositories/settings_repository.dart';
import 'lan_sync_client.dart';
import 'lan_sync_merge.dart';
import 'sync_tables.dart';
import 'sync_validation.dart';

enum HubDeviceMode { standalone, host, client }

class HubClientConfig {
  const HubClientConfig({
    this.mode = HubDeviceMode.standalone,
    this.hubUrl = '',
    this.token = '',
    this.username = '',
    this.role = '',
    this.branchId,
    this.displayName = '',
    this.jobTitle = '',
    this.pin = '',
    this.allowedScreens,
  });

  final HubDeviceMode mode;
  final String hubUrl;
  final String token;
  final String username;
  final String role;
  final int? branchId;
  final String displayName;
  final String jobTitle;
  final String pin;

  /// الشاشات اللي المدير حددها لصاحب الحساب على السيرفر (null = حسب الدور).
  final List<String>? allowedScreens;

  bool get isClient => mode == HubDeviceMode.client;
  bool get isConfigured => hubUrl.trim().isNotEmpty && token.trim().isNotEmpty;

  HubClientConfig copyWith({
    HubDeviceMode? mode,
    String? hubUrl,
    String? token,
    String? username,
    String? role,
    int? branchId,
    bool clearBranch = false,
    String? displayName,
    String? jobTitle,
    String? pin,
    List<String>? allowedScreens,
    bool clearAllowedScreens = false,
  }) {
    return HubClientConfig(
      mode: mode ?? this.mode,
      hubUrl: hubUrl ?? this.hubUrl,
      token: token ?? this.token,
      username: username ?? this.username,
      role: role ?? this.role,
      branchId: clearBranch ? null : (branchId ?? this.branchId),
      displayName: displayName ?? this.displayName,
      jobTitle: jobTitle ?? this.jobTitle,
      pin: pin ?? this.pin,
      allowedScreens:
          clearAllowedScreens ? null : (allowedScreens ?? this.allowedScreens),
    );
  }

  HubClientSession toSession() => HubClientSession(
        hubUrl: hubUrl,
        token: token,
        username: username,
        role: role,
        displayName: displayName.isEmpty ? username : displayName,
        jobTitle: jobTitle,
        branchId: branchId,
        allowedScreens: allowedScreens,
      );

  Map<String, Object?> toJson() => <String, Object?>{
        'mode': mode.name,
        'hub_url': hubUrl,
        'token': token,
        'username': username,
        'role': role,
        'branch_id': branchId,
        'display_name': displayName,
        'job_title': jobTitle,
        'pin': pin,
        'allowed_screens': allowedScreens,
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
      int? integer(String key) {
        final value = map[key];
        if (value is int) return value;
        return int.tryParse('${value ?? ''}');
      }
      return HubClientConfig(
        mode: mode,
        hubUrl: text('hub_url'),
        token: text('token'),
        username: text('username'),
        role: text('role'),
        branchId: integer('branch_id'),
        displayName: text('display_name'),
        jobTitle: text('job_title'),
        pin: text('pin'),
        allowedScreens: parseAllowedScreensJson(map['allowed_screens']),
      );
    } catch (_) {
      return const HubClientConfig();
    }
  }
}

class HubClientSession {
  const HubClientSession({
    required this.hubUrl,
    required this.token,
    required this.username,
    this.role = '',
    this.displayName = '',
    this.jobTitle = '',
    this.branchId,
    this.userId,
    this.allowedScreens,
    this.idSlot,
    this.business = '',
    this.license,
  });

  final String hubUrl;
  final String token;
  final String username;
  final String role;
  final String displayName;
  final String jobTitle;
  final int? branchId;
  final int? userId;

  /// الشاشات اللي المدير حددها (null = حسب الدور).
  final List<String>? allowedScreens;

  /// خانة أرقام الصفوف اللي السيرفر ادّاها للجهاز ده (انظر IdRanges).
  final int? idSlot;

  /// نوع نشاط المحل المحفوظ على السيرفر (فاضي لو لسه ما اتحددش).
  final String business;

  /// شهادة اشتراك المحل من السيرفر (الأجهزة المتصلة بتشتغل بيها).
  final String? license;
}

/// قراءة قائمة الشاشات من رد السيرفر أو من الإعدادات المحفوظة.
List<String>? parseAllowedScreensJson(Object? raw) {
  if (raw is! List) return null;
  return raw.map((e) => '$e'.trim()).where((e) => e.isNotEmpty).toList();
}

class HubAuthException implements Exception {
  const HubAuthException(this.message);
  final String message;
  @override
  String toString() => message;
}

class HubClientAuth {
  HubClientAuth._();

  static Future<HubClientSession> login({
    required String hubUrl,
    required String username,
    required String password,
    String deviceId = '',
    String deviceName = '',
    String deviceModel = '',
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final base = hubUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (base.isEmpty) throw const HubAuthException('HUB_URL_INVALID');
    final uri = Uri.tryParse('$base/api/auth/login');
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw const HubAuthException('HUB_URL_INVALID');
    }
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.postUrl(uri).timeout(timeout);
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(<String, String>{
        'username': username.trim(),
        'password': password,
        'deviceId': deviceId.trim(),
        'deviceName': deviceName.trim(),
        'deviceModel': deviceModel.trim(),
      }));
      final response = await request.close().timeout(timeout);
      final body = await utf8.decoder.bind(response).join().timeout(timeout);
      if (response.statusCode == 401) {
        throw const HubAuthException('HUB_AUTH_INVALID');
      }
      if (response.statusCode == 403) {
        String code = 'HUB_AUTH_INVALID';
        try {
          final decoded = jsonDecode(body);
          if (decoded is Map && '${decoded['error'] ?? ''}'.isNotEmpty) {
            code = '${decoded['error']}';
          }
        } catch (_) {}
        throw HubAuthException(code);
      }
      if (response.statusCode != 200) {
        throw HubAuthException('HUB_AUTH_${response.statusCode}');
      }
      final decoded = jsonDecode(body);
      if (decoded is! Map) throw const HubAuthException('HUB_AUTH_BAD_RESPONSE');
      final token = '${decoded['token'] ?? ''}'.trim();
      if (token.isEmpty) throw const HubAuthException('HUB_AUTH_NO_TOKEN');
      int? integer(dynamic value) {
        if (value is int) return value;
        return int.tryParse('${value ?? ''}');
      }
      return HubClientSession(
        hubUrl: base,
        token: token,
        username: username.trim(),
        role: '${decoded['role'] ?? ''}',
        displayName: '${decoded['fullName'] ?? decoded['full_name'] ?? username.trim()}',
        jobTitle: '${decoded['jobTitle'] ?? decoded['job_title'] ?? ''}',
        branchId: integer(decoded['branchId'] ?? decoded['branch_id']),
        userId: integer(decoded['userId'] ?? decoded['user_id']),
        allowedScreens: decoded['customScreens'] == true
            ? (parseAllowedScreensJson(decoded['allowedScreens']) ?? const <String>[])
            : null,
        idSlot: integer(decoded['idSlot']),
        business: '${decoded['business'] ?? ''}'.trim(),
        license: decoded['license'] is String ? decoded['license'] as String : null,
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

abstract class HubQueueStorage {
  Future<List<String>> read();
  Future<void> write(List<String> items);
}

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

class MemoryHubQueueStorage implements HubQueueStorage {
  List<String> _items = <String>[];

  @override
  Future<List<String>> read() async => List<String>.from(_items);

  @override
  Future<void> write(List<String> items) async {
    _items = List<String>.from(items);
  }
}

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
    String deviceId = '',
    String deviceName = '',
    String deviceModel = '',
    String pin = '',
  }) async {
    final previous = await loadConfig();
    final session = await HubClientAuth.login(
      hubUrl: hubUrl,
      username: username,
      password: password,
      deviceId: deviceId,
      deviceName: deviceName,
      deviceModel: deviceModel,
    );
    await saveConfig(
      HubClientConfig(
        mode: HubDeviceMode.client,
        hubUrl: session.hubUrl,
        token: session.token,
        username: session.username,
        role: session.role,
        branchId: session.branchId,
        displayName: session.displayName,
        jobTitle: session.jobTitle,
        pin: pin.trim().isNotEmpty ? pin.trim() : previous.pin,
        allowedScreens: session.allowedScreens,
      ),
    );
    final slot = session.idSlot;
    if (slot != null && slot > 0) {
      await IdRanges.apply(_appDatabase.db, slot);
    }
    onLicense?.call(session.license);
    return session;
  }

  Future<void> disconnect() async {
    final current = await loadConfig();
    await saveConfig(current.copyWith(mode: HubDeviceMode.standalone, token: ''));
    onDisconnected?.call();
  }

  /// شهادة اشتراك المحل وصلت من السيرفر (عند الدخول ومع كل نبضة).
  void Function(String? license)? onLicense;

  /// الجهاز اتفصل عن السيرفر.
  void Function()? onDisconnected;

  static const String kLastSyncKey = 'hub_client_last_sync_at';

  Timer? _heartbeatTimer;

  void startHeartbeat({
    required String deviceId,
    required String deviceName,
    required String deviceModel,
    Duration interval = const Duration(seconds: 25),
    void Function(String? error)? onError,
  }) {
    stopHeartbeat();
    Future<void> tick() async {
      String? error;
      try {
        error = await heartbeat(
          deviceId: deviceId,
          deviceName: deviceName,
          deviceModel: deviceModel,
        );
      } catch (_) {
        error = 'HUB_UNREACHABLE';
      }
      if (error != null) onError?.call(error);
    }

    tick();
    _heartbeatTimer = Timer.periodic(interval, (_) {
      tick();
    });
  }

  /// إشعار بتغيير الشاشات المسموحة (المدير عدّلها من السيرفر).
  void Function(List<String>? allowedScreens)? onAccessChanged;

  /// إشعار بنوع النشاط المحفوظ على السيرفر.
  void Function(String business)? onBusinessChanged;

  /// المدير غيّر نوع النشاط من الإعدادات: يتحفظ على السيرفر لكل الأجهزة.
  Future<bool> pushBusiness(String business, {Duration timeout = const Duration(seconds: 8)}) async {
    final config = await loadConfig();
    if (!config.isClient || !config.isConfigured) return false;
    final base = Uri.tryParse(config.hubUrl.trim().replaceAll(RegExp(r'/+$'), ''));
    if (base == null || !base.hasScheme) return false;
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.postUrl(_uri(base, '/api/business')).timeout(timeout);
      request.headers.contentType = ContentType.json;
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${config.token}');
      request.write(jsonEncode(<String, String>{'business': business}));
      final response = await request.close().timeout(timeout);
      await response.drain<void>().timeout(timeout);
      return response.statusCode == 200;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _applyAccessUpdate(HubClientConfig config, String body) async {
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map) return;
      final business = '${decoded['business'] ?? ''}'.trim();
      if (business.isNotEmpty) onBusinessChanged?.call(business);
      if (decoded['license'] is String) onLicense?.call(decoded['license'] as String);
      if (!decoded.containsKey('customScreens')) return;
      final next = decoded['customScreens'] == true
          ? (parseAllowedScreensJson(decoded['allowedScreens']) ?? const <String>[])
          : null;
      final current = config.allowedScreens;
      final same = (current == null && next == null) ||
          (current != null &&
              next != null &&
              current.length == next.length &&
              current.toSet().containsAll(next));
      if (same) return;
      await saveConfig(next == null
          ? config.copyWith(clearAllowedScreens: true)
          : config.copyWith(allowedScreens: next));
      onAccessChanged?.call(next);
    } catch (_) {}
  }

  void stopHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
  }

  Future<String?> heartbeat({
    required String deviceId,
    required String deviceName,
    required String deviceModel,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final config = await loadConfig();
    if (!config.isClient || !config.isConfigured) return 'HUB_NOT_CONFIGURED';
    final base = Uri.tryParse(config.hubUrl.trim().replaceAll(RegExp(r'/+$'), ''));
    if (base == null || !base.hasScheme) return 'HUB_URL_INVALID';
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final uri = _uri(base, '/api/sync/ping', query: <String, String>{
        'device': deviceId,
        'name': deviceName,
        'model': deviceModel,
      });
      final request = await client.getUrl(uri).timeout(timeout);
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${config.token}');
      final response = await request.close().timeout(timeout);
      final body = await utf8.decoder.bind(response).join().timeout(timeout);
      if (response.statusCode == 401 || response.statusCode == 403) {
        return response.statusCode == 403 ? 'HUB_DEVICE_MISMATCH' : 'HUB_AUTH_REQUIRED';
      }
      if (response.statusCode != 200) return 'PING_${response.statusCode}';
      await _applyAccessUpdate(config, body);
      return null;
    } catch (_) {
      return 'HUB_UNREACHABLE';
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, dynamic>> checkInAtGate({
    required String siteId,
    required String deviceId,
    required String deviceName,
    required String deviceModel,
    Duration timeout = const Duration(seconds: 12),
  }) async {
    final config = await loadConfig();
    if (!config.isClient || !config.isConfigured) {
      return <String, dynamic>{'ok': false, 'error': 'HUB_NOT_CONFIGURED'};
    }
    final base = Uri.tryParse(config.hubUrl.trim().replaceAll(RegExp(r'/+$'), ''));
    if (base == null || !base.hasScheme) {
      return <String, dynamic>{'ok': false, 'error': 'HUB_URL_INVALID'};
    }
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final uri = _uri(base, '/api/attendance/checkin');
      final request = await client.postUrl(uri).timeout(timeout);
      request.headers.contentType = ContentType.json;
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${config.token}');
      request.write(jsonEncode(<String, dynamic>{
        'siteId': siteId,
        'deviceId': deviceId,
        'deviceName': deviceName,
        'deviceModel': deviceModel,
      }));
      final response = await request.close().timeout(timeout);
      final body = await utf8.decoder.bind(response).join().timeout(timeout);
      if (response.statusCode == 401 || response.statusCode == 403) {
        return <String, dynamic>{
          'ok': false,
          'error': response.statusCode == 403 ? 'HUB_DEVICE_MISMATCH' : 'HUB_AUTH_REQUIRED',
        };
      }
      if (response.statusCode != 200) {
        return <String, dynamic>{'ok': false, 'error': 'CHECKIN_${response.statusCode}'};
      }
      final decoded = jsonDecode(body);
      if (decoded is! Map) {
        return <String, dynamic>{'ok': false, 'error': 'CHECKIN_BAD_RESPONSE'};
      }
      return <String, dynamic>{
        for (final entry in decoded.entries) '${entry.key}': entry.value,
      };
    } catch (_) {
      return <String, dynamic>{'ok': false, 'error': 'HUB_UNREACHABLE'};
    } finally {
      client.close(force: true);
    }
  }

  Future<int> pendingCount() async {
    try {
      final rows = await _appDatabase.db.rawQuery(
        'SELECT COUNT(*) AS c FROM sync_outbox WHERE synced_at IS NULL',
      );
      return (rows.first['c'] as int?) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<DateTime?> lastSyncAt() async {
    final raw = await _settingsRepository.getString(kLastSyncKey, fallback: '');
    return DateTime.tryParse(raw);
  }

  Future<LanSyncClientResult> syncNow({
    required String deviceId,
    required String deviceName,
  }) async {
    final config = await loadConfig();
    final result = LanSyncClientResult();
    if (!config.isClient || !config.isConfigured) {
      result.error = 'HUB_NOT_CONFIGURED';
      return result;
    }
    final base = Uri.tryParse(config.hubUrl.trim().replaceAll(RegExp(r'/+$'), ''));
    if (base == null || !base.hasScheme) {
      result.error = 'HUB_URL_INVALID';
      return result;
    }
    const timeout = Duration(seconds: 15);
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      var pushedCount = 0;
      while (true) {
        final rows = await _appDatabase.db.query(
          'sync_outbox',
          where: 'synced_at IS NULL',
          orderBy: 'id ASC',
          limit: 200,
        );
        if (rows.isEmpty) break;
        final changes = <Map<String, dynamic>>[];
        final doneIds = <Object?>[];
        for (final row in rows) {
          final entity = row['entity'] as String?;
          final entityId = row['entity_id'] as String?;
          final operation = (row['operation'] as String?) ?? 'upsert';
          doneIds.add(row['id']);
          if (entity == null || entityId == null || operation == 'delete') continue;
          if (!SyncTables.entities.contains(entity)) continue;
          final idValue = int.tryParse(entityId) ?? entityId;
          final existing = await _appDatabase.db.query(
            entity,
            where: 'id = ?',
            whereArgs: <Object?>[idValue],
            limit: 1,
          );
          if (existing.isEmpty) continue;
          changes.add(<String, dynamic>{
            'table': entity,
            'row': Map<String, dynamic>.from(existing.first),
          });
        }
        if (changes.isNotEmpty) {
          final request =
              await client.postUrl(_uri(base, '/api/sync/push')).timeout(timeout);
          request.headers.contentType = ContentType.json;
          request.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${config.token}');
          request.headers.set('x-device-id', deviceId);
          request.write(jsonEncode(<String, dynamic>{
            'deviceId': deviceId,
            'deviceName': deviceName,
            'changes': changes,
          }));
          final response = await request.close().timeout(timeout);
          final body = await utf8.decoder.bind(response).join().timeout(timeout);
          if (response.statusCode == 401 || response.statusCode == 403) {
            result.error = 'HUB_AUTH_REQUIRED';
            return result;
          }
          if (response.statusCode == 429) {
            result.error = 'HUB_RATE_LIMITED';
            return result;
          }
          if (response.statusCode != 200) {
            result.error = 'PUSH_${response.statusCode}';
            return result;
          }
          pushedCount += changes.length;
          if (body.trim().isNotEmpty) {
            final decoded = jsonDecode(body);
            if (decoded is Map && decoded['stats'] is Map) {
              final stats = decoded['stats'] as Map;
              result.conflicts += (stats['conflicts'] as num?)?.toInt() ?? 0;
            }
          }
        }
        final nowIso = DateTime.now().toIso8601String();
        await _appDatabase.db.transaction((txn) async {
          for (final id in doneIds) {
            await txn.update(
              'sync_outbox',
              <String, Object?>{'synced_at': nowIso},
              where: 'id = ?',
              whereArgs: <Object?>[id],
            );
          }
        });
        if (rows.length < 200) break;
      }
      result.pushed = pushedCount;

      final previous = await lastSyncAt();
      final since = (previous ?? DateTime.fromMillisecondsSinceEpoch(0))
          .subtract(const Duration(minutes: 2));
      final pullUri = _uri(base, '/api/sync/pull', query: <String, String>{
        'since': since.toIso8601String(),
        'device': deviceId,
        'name': deviceName,
      });
      final pullRequest = await client.getUrl(pullUri).timeout(timeout);
      pullRequest.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${config.token}');
      final pullResponse = await pullRequest.close().timeout(timeout);
      final pullBody = await utf8.decoder.bind(pullResponse).join().timeout(timeout);
      if (pullResponse.statusCode == 401 || pullResponse.statusCode == 403) {
        result.error = 'HUB_AUTH_REQUIRED';
        return result;
      }
      if (pullResponse.statusCode == 429) {
        result.error = 'HUB_RATE_LIMITED';
        return result;
      }
      if (pullResponse.statusCode != 200) {
        result.error = 'PULL_${pullResponse.statusCode}';
        return result;
      }
      if (pullBody.trim().isNotEmpty) {
        final decoded = jsonDecode(pullBody);
        if (decoded is Map) {
          final changes = decoded['changes'];
          if (changes is List) {
            result.pulled = changes.length;
            final stats = await _applyRemoteChanges(changes);
            result.applied = stats.applied;
            result.skipped = stats.skipped;
            result.conflicts += stats.conflicts;
          }
          result.serverTime =
              DateTime.tryParse('${decoded['serverTime'] ?? ''}') ?? DateTime.now();
        }
      }
      result.serverTime ??= DateTime.now();
      await _settingsRepository.setValue(kLastSyncKey, result.serverTime!.toIso8601String());
    } catch (error) {
      result.error = '$error';
    } finally {
      client.close(force: true);
    }
    return result;
  }

  Future<LanSyncPushStats> _applyRemoteChanges(List<dynamic> changes) async {
    final stats = LanSyncPushStats();
    final db = _appDatabase.db;
    for (final raw in changes) {
      if (raw is! Map) {
        stats.rejected++;
        continue;
      }
      final table = raw['table']?.toString() ?? '';
      final rowRaw = raw['row'];
      if (!SyncTables.entities.contains(table) || rowRaw is! Map) {
        stats.rejected++;
        continue;
      }
      final row = SyncValidator.sanitizeIncomingRow(table, Map<String, dynamic>.from(rowRaw));
      final id = row['id'];
      if (id == null) {
        stats.rejected++;
        continue;
      }
      final incomingUpdated = LanSyncMerge.updatedAtOf(row);
      if (incomingUpdated == null) {
        stats.rejected++;
        continue;
      }
      try {
        final existing =
            await db.query(table, where: 'id = ?', whereArgs: <Object?>[id], limit: 1);
        final localUpdated = existing.isEmpty
            ? null
            : LanSyncMerge.updatedAtOf(Map<String, dynamic>.from(existing.first));
        final apply = LanSyncMerge.shouldApplyIncoming(
          localUpdatedAt: localUpdated,
          incomingUpdatedAt: incomingUpdated,
          preferIncomingOnTie: true,
        );
        if (localUpdated != null && !apply) {
          stats.conflicts++;
          stats.skipped++;
          continue;
        }
        if (!apply) {
          stats.skipped++;
          continue;
        }
        if (existing.isEmpty) {
          if (table == 'users') {
            // صف مستخدم من السيرفر بيوصل من غير كلمة السر (زي دليل الأطباء):
            // قيمة فاضية بتخلّي الدخول المحلي بيه مستحيل.
            row.putIfAbsent('password_hash', () => '');
            row.putIfAbsent('password_salt', () => '');
          }
          await db.insert(table, row, conflictAlgorithm: ConflictAlgorithm.abort);
        } else {
          await db.update(table, row, where: 'id = ?', whereArgs: <Object?>[id]);
        }
        stats.applied++;
      } catch (_) {
        stats.rejected++;
      }
    }
    return stats;
  }

  static Uri _uri(Uri base, String path, {Map<String, String>? query}) {
    final prefix = base.path.replaceAll(RegExp(r'/+$'), '');
    return base.replace(
      path: '$prefix$path',
      queryParameters: query == null || query.isEmpty ? null : query,
    );
  }
}
