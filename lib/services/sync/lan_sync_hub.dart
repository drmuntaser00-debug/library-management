import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../../data/database/app_database.dart';
import '../../data/repositories/settings_repository.dart';
import '../../models/user.dart';
import '../lan/lan_order_server.dart';
import '../security/password_hasher.dart';
import 'hub_permissions.dart';
import 'hub_session.dart';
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
///   POST /api/auth/login           دخول موظف باسم المستخدم وكلمة المرور واستلام رمز جلسة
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
  final HubSessionStore _sessions = HubSessionStore();

  /// منفذ الاكتشاف التلقائي على الشبكة المحلية (UDP).
  static const int discoveryPort = 8095;
  static const String discoveryRequest = 'LIBHUB_DISCOVER';

  RawDatagramSocket? _discovery;

  bool get isRunning => _server != null;
  HubSessionStore get sessions => _sessions;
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
    _deviceName = await _settingsRepository.getString(kDeviceNameKey, fallback: 'جهاز ${saved.length >= 4 ? saved.substring(0, 4) : saved}');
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
      await _startDiscovery();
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
    _stopDiscovery();
  }

  Future<void> _startDiscovery() async {
    _stopDiscovery();
    try {
      final socket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        discoveryPort,
        reuseAddress: true,
      );
      socket.broadcastEnabled = true;
      socket.listen((event) {
        if (event != RawSocketEvent.read) return;
        final datagram = socket.receive();
        if (datagram == null) return;
        try {
          final text = utf8.decode(datagram.data).trim();
          if (text != discoveryRequest) return;
          final address = _ip ?? '127.0.0.1';
          final reply = jsonEncode(<String, dynamic>{
            'type': 'LIBHUB',
            'url': 'http://$address:$_port',
            'name': _deviceName,
            'deviceId': _deviceId,
          });
          socket.send(utf8.encode(reply), datagram.address, datagram.port);
        } catch (_) {}
      });
      _discovery = socket;
    } catch (_) {
      _discovery = null;
    }
  }

  void _stopDiscovery() {
    final socket = _discovery;
    _discovery = null;
    if (socket != null) {
      try {
        socket.close();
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

  /// المصادقة: رمز جلسة مستخدم (Authorization: Bearer / x-session-token) أو رمز المركز.
  _HubAuth _authFor(HttpRequest request) {
    final header = request.headers.value(HttpHeaders.authorizationHeader) ?? '';
    String? sessionToken;
    if (header.toLowerCase().startsWith('bearer ')) {
      sessionToken = header.substring(7).trim();
    }
    sessionToken ??= request.headers.value('x-session-token');
    sessionToken ??= request.uri.queryParameters['s'];
    if (sessionToken != null && sessionToken.isNotEmpty) {
      final session = _sessions.resolve(sessionToken);
      if (session != null) return _HubAuth.session(session);
      return const _HubAuth.rejected();
    }
    if (_token.isEmpty ||
        request.headers.value('x-sync-token') == _token ||
        request.uri.queryParameters['k'] == _token) {
      return const _HubAuth.master();
    }
    return const _HubAuth.rejected();
  }

  Future<void> _handle(HttpRequest request) async {
    try {
      final path = request.uri.path;
      if (path == '/api/auth/login' && request.method == 'POST') {
        await _handleLogin(request);
        return;
      }
      final auth = _authFor(request);
      if (auth.rejected) {
        await _writeJson(request, 401, <String, dynamic>{'error': 'UNAUTHORIZED'});
        return;
      }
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
        final stats = await applyPushChanges(
          changes,
          deviceId: deviceId,
          deviceName: deviceName,
          role: auth.role,
        );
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
        final changes = await collectChangesSince(since, role: auth.role);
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

  /// دخول موظف: يتحقق من اسم المستخدم وكلمة المرور من جدول users ويرجع رمز جلسة والدور.
  Future<void> _handleLogin(HttpRequest request) async {
    dynamic decoded;
    try {
      final body = await utf8.decoder.bind(request).join();
      decoded = jsonDecode(body);
    } catch (_) {
      decoded = null;
    }
    if (decoded is! Map) {
      await _writeJson(request, 400, <String, dynamic>{'error': 'INVALID_BODY'});
      return;
    }
    final username = (decoded['username'] ?? '').toString().trim();
    final password = (decoded['password'] ?? '').toString();
    if (username.isEmpty || password.isEmpty) {
      await _writeJson(request, 400, <String, dynamic>{'error': 'CREDENTIALS_REQUIRED'});
      return;
    }
    try {
      final rows = await _appDatabase.db.query(
        'users',
        where: 'username = ? AND deleted_at IS NULL AND is_active = 1',
        whereArgs: <Object?>[username],
        limit: 1,
      );
      if (rows.isEmpty) {
        await _writeJson(request, 401, <String, dynamic>{'error': 'INVALID_CREDENTIALS'});
        return;
      }
      final row = rows.first;
      final hash = (row['password_hash'] as String?) ?? '';
      final salt = (row['password_salt'] as String?) ?? '';
      if (hash.isEmpty || !PasswordHasher.verify(password, salt, hash)) {
        await _writeJson(request, 401, <String, dynamic>{'error': 'INVALID_CREDENTIALS'});
        return;
      }
      final role = UserRole.fromString(row['role'] as String?);
      final fullName = (row['full_name'] as String?) ?? username;
      final jobTitle = row['job_title'] as String?;
      final token = _sessions.issue(
        userId: row['id'] is int ? row['id'] as int : int.tryParse('${row['id']}'),
        username: (row['username'] as String?) ?? username,
        role: role,
        fullName: fullName,
        jobTitle: jobTitle,
      );
      final session = _sessions.resolve(token);
      await _writeJson(request, 200, <String, dynamic>{
        'ok': true,
        'token': token,
        'role': role.value,
        'username': username,
        'fullName': fullName,
        'jobTitle': jobTitle ?? '',
        'expiresAt': session?.expiresAt.toIso8601String() ?? '',
      });
    } catch (_) {
      await _writeJson(request, 500, <String, dynamic>{'error': 'LOGIN_FAILED'});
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
    UserRole? role,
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
      if (role != null && !HubPermissions.canWriteTable(role, table)) {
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

  /// كل الصفوف المتغيرة بعد [since] من الجداول المسموحة لدور المستخدم.
  Future<List<Map<String, dynamic>>> collectChangesSince(DateTime since, {UserRole? role}) async {
    final db = _appDatabase.db;
    final iso = since.toIso8601String();
    final changes = <Map<String, dynamic>>[];
    final tables = role == null ? SyncTables.entities : HubPermissions.readableTables(role);
    for (final table in tables) {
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

/// سياق مصادقة طلب على المركز: جلسة مستخدم بدور، أو رمز مركز كامل الصلاحيات، أو مرفوض.
class _HubAuth {
  const _HubAuth.master()
      : rejected = false,
        session = null;

  const _HubAuth.session(HubSession this.session) : rejected = false;

  const _HubAuth.rejected()
      : rejected = true,
        session = null;

  final bool rejected;
  final HubSession? session;

  bool get isMaster => !rejected && session == null;

  UserRole? get role => session?.role;
}
