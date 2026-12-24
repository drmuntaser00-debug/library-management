import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../../data/database/app_database.dart';
import '../../data/repositories/settings_repository.dart';
import '../lan/lan_order_server.dart';
import 'lan_sync_merge.dart';
import 'sync_tables.dart';

/// مركز المزامنة المحلي على نفس الواي فاي (بدون إنترنت).
///
/// جهاز واحد (الكاشير/المدير) يشغّل المركز، وباقي الأجهزة تدفع تغييراتها
/// وتسحب تغييرات الآخرين عبر HTTP:
///   GET  /api/sync/ping            فحص/نبضة جهاز
///   GET  /api/sync/devices         قائمة الأجهزة وآخر مزامنة لكل جهاز
///   POST /api/sync/push            دفع صفوف متغيرة (آخر تعديل يفوز)
///   GET  /api/sync/pull?since=..   سحب الصفوف المتغيرة بعد تاريخ
///
/// متوقف افتراضياً ولا يفتح أي منفذ إلا عند تشغيله صراحة من الإعدادات.
class LanSyncHub {
  LanSyncHub({required AppDatabase appDatabase, required SettingsRepository settingsRepository})
      : _appDatabase = appDatabase,
        _settingsRepository = settingsRepository;

  final AppDatabase _appDatabase;
  final SettingsRepository _settingsRepository;

  static const String kDeviceIdKey = 'lan_sync_device_id';
  static const String kDeviceNameKey = 'lan_sync_device_name';

  HttpServer? _server;
  String? _ip;
  int _port = 8090;
  String _token = '';
  String _deviceId = '';
  String _deviceName = '';

  final Map<String, Map<String, dynamic>> _devices = <String, Map<String, dynamic>>{};
  final StreamController<void> _updates = StreamController<void>.broadcast();

  bool get isRunning => _server != null;
  String? get ip => _ip;
  int get port => _port;
  String get token => _token;
  String get deviceId => _deviceId;
  String get deviceName => _deviceName;
  Stream<void> get updates => _updates.stream;

  /// لقطات الأجهزة المعروفة مرتبة بآخر ظهور.
  List<Map<String, dynamic>> get devices {
    final list = _devices.values.map((e) => Map<String, dynamic>.from(e)).toList();
    list.sort((a, b) => (b['lastSeen'] as String? ?? '').compareTo(a['lastSeen'] as String? ?? ''));
    return list;
  }

  Future<String> ensureDeviceId() async {
    if (_deviceId.isNotEmpty) return _deviceId;
    var saved = await _settingsRepository.getString(kDeviceIdKey, fallback: '');
    if (saved.isEmpty) {
      saved = _generateId();
      await _settingsRepository.setValue(kDeviceIdKey, saved);
    }
    _deviceId = saved;
    _deviceName = await _settingsRepository.getString(kDeviceNameKey, fallback: 'جهاز ${saved.substring(0, 4)}');
    return _deviceId;
  }

  Future<bool> start({required int port, required String token}) async {
    await stop();
    await ensureDeviceId();
    final safePort = port <= 0 || port > 65535 ? 8090 : port;
    final detected = await LanOrderServer.detectLanIp();
    try {
      final server = await HttpServer.bind(InternetAddress.anyIPv4, safePort, shared: false);
      _server = server;
      _port = safePort;
      _ip = detected ?? '127.0.0.1';
      _token = token;
      server.listen(_handle, onError: (Object error, StackTrace stack) {}, cancelOnError: false);
      return true;
    } catch (_) {
      _server = null;
      return false;
    }
  }

  Future<void> stop() async {
    final server = _server;
    _server = null;
    if (server != null) {
      try {
        await server.close(force: true);
      } catch (_) {}
    }
  }

  Future<void> dispose() async {
    await stop();
    await _updates.close();
  }

  static String _generateId() {
    final random = Random.secure();
    final bytes = List<int>.generate(8, (_) => random.nextInt(256));
    final buffer = StringBuffer();
    for (final b in bytes) {
      buffer.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  bool _authorized(HttpRequest request) {
    if (_token.isEmpty) return true;
    if (request.headers.value('x-sync-token') == _token) return true;
    return request.uri.queryParameters['k'] == _token;
  }

  Future<void> _handle(HttpRequest request) async {
    try {
      if (!_authorized(request)) {
        await _writeJson(request, 403, <String, dynamic>{'error': 'FORBIDDEN'});
        return;
      }
      final path = request.uri.path;
      if (path == '/api/sync/ping' && request.method == 'GET') {
        final device = request.uri.queryParameters['device'] ?? '';
        final name = request.uri.queryParameters['name'] ?? '';
        if (device.isNotEmpty) registerDevice(device, name);
        await _writeJson(request, 200, <String, dynamic>{
          'ok': true,
          'hubDeviceId': _deviceId,
          'serverTime': DateTime.now().toIso8601String(),
          'devices': _devices.length,
        });
        return;
      }
      if (path == '/api/sync/devices' && request.method == 'GET') {
        final device = request.uri.queryParameters['device'] ?? '';
        final name = request.uri.queryParameters['name'] ?? '';
        if (device.isNotEmpty) registerDevice(device, name);
        await _writeJson(request, 200, <String, dynamic>{
          'hubDeviceId': _deviceId,
          'devices': devices,
          'serverTime': DateTime.now().toIso8601String(),
        });
        return;
      }
      if (path == '/api/sync/push' && request.method == 'POST') {
        final body = await utf8.decoder.bind(request).join();
        dynamic decoded;
        try {
          decoded = jsonDecode(body);
        } catch (_) {
          await _writeJson(request, 400, <String, dynamic>{'error': 'INVALID_JSON'});
          return;
        }
        if (decoded is! Map) {
          await _writeJson(request, 400, <String, dynamic>{'error': 'INVALID_BODY'});
          return;
        }
        final data = Map<String, dynamic>.from(decoded);
        final deviceId = data['deviceId']?.toString() ?? '';
        final deviceName = data['deviceName']?.toString() ?? '';
        if (deviceId.isEmpty) {
          await _writeJson(request, 400, <String, dynamic>{'error': 'DEVICE_ID_REQUIRED'});
          return;
        }
        final rawChanges = data['changes'];
        final changes = rawChanges is List ? rawChanges : const <dynamic>[];
        final stats = await applyPushChanges(changes, deviceId: deviceId, deviceName: deviceName);
        final device = registerDevice(deviceId, deviceName);
        device['lastPushAt'] = DateTime.now().toIso8601String();
        device['pushedRows'] = (device['pushedRows'] as int? ?? 0) + stats.applied;
        _notify();
        await _writeJson(request, 200, <String, dynamic>{
          'ok': true,
          'stats': stats.toJson(),
          'serverTime': DateTime.now().toIso8601String(),
        });
        return;
      }
      if (path == '/api/sync/pull' && request.method == 'GET') {
        final device = request.uri.queryParameters['device'] ?? '';
        final name = request.uri.queryParameters['name'] ?? '';
        final sinceRaw = request.uri.queryParameters['since'] ?? '';
        final since = DateTime.tryParse(sinceRaw) ?? DateTime.fromMillisecondsSinceEpoch(0);
        final changes = await collectChangesSince(since);
        if (device.isNotEmpty) {
          final d = registerDevice(device, name);
          d['lastPullAt'] = DateTime.now().toIso8601String();
          d['pulledRows'] = (d['pulledRows'] as int? ?? 0) + changes.length;
          _notify();
        }
        await _writeJson(request, 200, <String, dynamic>{
          'ok': true,
          'changes': changes,
          'serverTime': DateTime.now().toIso8601String(),
        });
        return;
      }
      await _writeJson(request, 404, <String, dynamic>{'error': 'NOT_FOUND'});
    } catch (_) {
      try {
        await _writeJson(request, 500, <String, dynamic>{'error': 'SERVER_ERROR'});
      } catch (_) {}
    }
  }

  /// يسجّل جهازاً في قائمة الأجهزة (نبضة/دفع/سحب) ويحدّث آخر ظهور.
  Map<String, dynamic> registerDevice(String deviceId, String name) {
    final now = DateTime.now().toIso8601String();
    final existing = _devices[deviceId];
    if (existing == null) {
      final created = <String, dynamic>{
        'deviceId': deviceId,
        'name': name.isEmpty ? deviceId : name,
        'firstSeen': now,
        'lastSeen': now,
        'lastPushAt': '',
        'lastPullAt': '',
        'pushedRows': 0,
        'pulledRows': 0,
      };
      _devices[deviceId] = created;
      return created;
    }
    existing['lastSeen'] = now;
    if (name.isNotEmpty) existing['name'] = name;
    return existing;
  }

  void _notify() {
    if (!_updates.isClosed) _updates.add(null);
  }

  /// تطبيق دفعة تغييرات قادمة من جهاز (المركز مرجعي عند التعارض).
  Future<LanSyncPushStats> applyPushChanges(
    List<dynamic> changes, {
    required String deviceId,
    String deviceName = '',
  }) async {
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
        // المركز مرجعي: عند نفس الطابع الزمني تبقى نسخته هو.
        final apply = LanSyncMerge.shouldApplyIncoming(
          localUpdatedAt: localUpdated,
          incomingUpdatedAt: incomingUpdated,
          preferIncomingOnTie: false,
        );
        final isConflict = localUpdated != null &&
            !incomingUpdated.isAfter(localUpdated);
        if (isConflict) stats.conflicts++;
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

  /// كل الصفوف المتغيرة بعد [since] من الجداول المسموحة.
  Future<List<Map<String, dynamic>>> collectChangesSince(DateTime since) async {
    final db = _appDatabase.db;
    final iso = since.toIso8601String();
    final changes = <Map<String, dynamic>>[];
    for (final table in SyncTables.entities) {
      try {
        final rows = await db.query(table, where: 'updated_at > ?', whereArgs: <Object?>[iso]);
        for (final row in rows) {
          changes.add(<String, dynamic>{'table': table, 'row': Map<String, dynamic>.from(row)});
        }
      } catch (_) {
        // جدول غير موجود في هذه النسخة — نتجاهله.
      }
    }
    return changes;
  }

  Future<void> _writeJson(HttpRequest request, int status, Map<String, dynamic> body) async {
    request.response.statusCode = status;
    request.response.headers.contentType = ContentType('application', 'json', charset: 'utf-8');
    request.response.headers.set('Cache-Control', 'no-store');
    request.response.write(jsonEncode(body));
    await request.response.close();
  }
}
