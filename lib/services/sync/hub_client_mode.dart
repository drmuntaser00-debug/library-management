import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../../data/database/app_database.dart';
import '../../data/repositories/settings_repository.dart';
import 'lan_sync_client.dart';
import 'lan_sync_merge.dart';
import 'sync_tables.dart';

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
    this.jobTitle = '',
  });

  final String hubUrl;
  final String token;
  final String username;
  final String role;
  final String displayName;
  final String jobTitle;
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
        jobTitle: '${decoded['jobTitle'] ?? decoded['job_title'] ?? ''}',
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

  static const String kLastSyncKey = 'hub_client_last_sync_at';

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

  /// يدفع كل تغييرات صندوق الصادر المحلي (طابور أوفلاين) للمركز ثم يسحب
  /// تغييرات المركز المسموحة لدور المستخدم ويطبقها محلياً. عند فشل الاتصال
  /// تبقى البيانات والطابور كما هي ويستمر العمل محلياً.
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
          final request = await client.postUrl(_uri(base, '/api/sync/push')).timeout(timeout);
          request.headers.contentType = ContentType.json;
          request.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${config.token}');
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
          result.serverTime = DateTime.tryParse('${decoded['serverTime'] ?? ''}') ?? DateTime.now();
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

  /// يطبق تغييرات المركز محلياً: الأحدث يفوز وعند التعادل يفوز المركز.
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
      final row = Map<String, dynamic>.from(rowRaw);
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
        final existing = await db.query(table, where: 'id = ?', whereArgs: <Object?>[id], limit: 1);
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
