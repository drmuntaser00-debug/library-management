import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../../data/database/app_database.dart';
import '../../data/repositories/attendance_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../models/user.dart';
import '../lan/lan_order_server.dart';
import '../security/password_hasher.dart';
import 'hub_permissions.dart';
import 'hub_session.dart';
import 'lan_sync_merge.dart';
import 'sync_tables.dart';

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

  static const int discoveryPort = 8095;
  static const String discoveryRequest = 'LIBHUB_DISCOVER';

  static const Duration presenceOfflineAfter = Duration(seconds: 45);
  static const Duration presenceSweepInterval = Duration(seconds: 10);

  RawDatagramSocket? _discovery;
  Timer? _presenceTimer;

  bool get isRunning => _server != null;
  HubSessionStore get sessions => _sessions;
  String? get ip => _ip;
  int get port => _port;
  String get token => _token;
  String get deviceId => _deviceId;
  String get deviceName => _deviceName;
  Stream<void> get updates => _updates.stream;

  List<Map<String, dynamic>> get devices {
    _sweepPresence();
    final list = _devices.values.map((e) {
      final copy = Map<String, dynamic>.from(e);
      final log = e['presenceLog'];
      if (log is List) {
        copy['presenceLog'] = log
            .whereType<Map>()
            .map((item) => <String, dynamic>{
                  for (final entry in item.entries) '${entry.key}': entry.value,
                })
            .toList();
      }
      return copy;
    }).toList();
    list.sort((a, b) => (b['lastSeen'] as String? ?? '').compareTo(a['lastSeen'] as String? ?? ''));
    return list;
  }

  void _sweepPresence({DateTime? now}) {
    final at = now ?? DateTime.now();
    final atIso = at.toIso8601String();
    var changed = false;
    for (final device in _devices.values) {
      if (device['online'] != true) continue;
      final lastSeen = DateTime.tryParse('${device['lastSeen'] ?? ''}');
      if (lastSeen == null) continue;
      if (at.difference(lastSeen) <= presenceOfflineAfter) continue;
      device['online'] = false;
      device['leftAt'] = atIso;
      final log = device['presenceLog'];
      if (log is List) {
        log.add(<String, dynamic>{'type': 'left', 'at': atIso});
        while (log.length > 50) {
          log.removeAt(0);
        }
      }
      changed = true;
      final deviceId = '${device['deviceId'] ?? ''}';
      if (deviceId.isNotEmpty) {
        unawaited(_flagOfflineAttendance(deviceId, at));
      }
    }
    if (changed) _notify();
  }

  void sweepPresence({DateTime? now}) => _sweepPresence(now: now);

  Future<void> _flagOfflineAttendance(String deviceId, DateTime leftAt) async {
    try {
      await AttendanceRepository(_appDatabase).flagOfflineAfterCheckin(
        deviceId: deviceId,
        leftAt: leftAt,
      );
    } catch (_) {}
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
      _presenceTimer?.cancel();
      _presenceTimer = Timer.periodic(presenceSweepInterval, (_) => _sweepPresence());
      return true;
    } catch (_) {
      _server = null;
      return false;
    }
  }

  Future<void> stop() async {
    final server = _server;
    _server = null;
    _presenceTimer?.cancel();
    _presenceTimer = null;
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
      final remoteIp = request.connectionInfo?.remoteAddress.address ?? '';
      if (path == '/api/sync/ping' && request.method == 'GET') {
        final device = request.uri.queryParameters['device'] ?? '';
        final name = request.uri.queryParameters['name'] ?? '';
        final model = request.uri.queryParameters['model'] ?? '';
        if (!_deviceAllowed(auth, device)) {
          await _writeJson(request, 403, <String, dynamic>{'error': 'DEVICE_MISMATCH'});
          return;
        }
        if (device.isNotEmpty) {
          _touchDevice(auth, device, name, model, remoteIp);
        }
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
        final model = request.uri.queryParameters['model'] ?? '';
        if (!_deviceAllowed(auth, device)) {
          await _writeJson(request, 403, <String, dynamic>{'error': 'DEVICE_MISMATCH'});
          return;
        }
        if (device.isNotEmpty) {
          _touchDevice(auth, device, name, model, remoteIp);
        }
        await _writeJson(request, 200, <String, dynamic>{
          'hubDeviceId': _deviceId,
          'devices': devices,
          'serverTime': DateTime.now().toIso8601String(),
        });
        return;
      }
      if (path == '/api/sync/devices/revoke' && request.method == 'POST') {
        if (!(auth.isMaster || (auth.role?.isGeneralManager ?? false))) {
          await _writeJson(request, 403, <String, dynamic>{'error': 'FORBIDDEN'});
          return;
        }
        final body = await utf8.decoder.bind(request).join();
        dynamic decoded;
        try {
          decoded = jsonDecode(body);
        } catch (_) {
          decoded = null;
        }
        final deviceId = decoded is Map ? '${decoded['deviceId'] ?? ''}'.trim() : '';
        if (deviceId.isEmpty) {
          await _writeJson(request, 400, <String, dynamic>{'error': 'DEVICE_ID_REQUIRED'});
          return;
        }
        final revoked = revokeDevice(deviceId);
        await _writeJson(request, 200, <String, dynamic>{
          'ok': true,
          'deviceId': deviceId,
          'revokedSessions': revoked,
        });
        return;
      }
      if (path == '/api/attendance/checkin' && request.method == 'POST') {
        await _handleAttendanceCheckin(request, auth, remoteIp);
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
        if (!_deviceAllowed(auth, deviceId)) {
          await _writeJson(request, 403, <String, dynamic>{'error': 'DEVICE_MISMATCH'});
          return;
        }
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
        final device = _touchDevice(auth, deviceId, deviceName, '', remoteIp);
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
        final model = request.uri.queryParameters['model'] ?? '';
        if (!_deviceAllowed(auth, device)) {
          await _writeJson(request, 403, <String, dynamic>{'error': 'DEVICE_MISMATCH'});
          return;
        }
        final sinceRaw = request.uri.queryParameters['since'] ?? '';
        final since = DateTime.tryParse(sinceRaw) ?? DateTime.fromMillisecondsSinceEpoch(0);
        final changes = await collectChangesSince(since, role: auth.role);
        if (device.isNotEmpty) {
          final d = _touchDevice(auth, device, name, model, remoteIp);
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

  bool _deviceAllowed(_HubAuth auth, String deviceId) {
    final session = auth.session;
    if (session == null || session.deviceId.isEmpty) return true;
    return deviceId.trim() == session.deviceId;
  }

  Map<String, dynamic> _touchDevice(
    _HubAuth auth,
    String deviceId,
    String name,
    String model,
    String ip,
  ) {
    final session = auth.session;
    return registerDevice(
      deviceId,
      name.isNotEmpty ? name : (session?.deviceName ?? ''),
      model: model.isNotEmpty ? model : (session?.deviceModel ?? ''),
      user: session?.username ?? '',
      displayName: session?.fullName ?? '',
      role: session?.role.value ?? '',
      ip: ip,
    );
  }

  Future<void> _handleAttendanceCheckin(
    HttpRequest request,
    _HubAuth auth,
    String remoteIp,
  ) async {
    final body = await utf8.decoder.bind(request).join();
    dynamic decoded;
    try {
      decoded = jsonDecode(body);
    } catch (_) {
      decoded = null;
    }
    final data = decoded is Map
        ? <String, dynamic>{
            for (final entry in decoded.entries) '${entry.key}': entry.value,
          }
        : <String, dynamic>{};
    final session = auth.session;
    final deviceId = '${data['deviceId'] ?? session?.deviceId ?? ''}'.trim();
    if (!_deviceAllowed(auth, deviceId)) {
      await _writeJson(request, 403, <String, dynamic>{'error': 'DEVICE_MISMATCH'});
      return;
    }
    if (deviceId.isEmpty) {
      await _writeJson(request, 400, <String, dynamic>{'error': 'DEVICE_ID_REQUIRED'});
      return;
    }
    if (session == null && auth.isMaster) {
      final username = '${data['username'] ?? ''}'.trim();
      if (username.isEmpty) {
        await _writeJson(request, 400, <String, dynamic>{'error': 'USER_REQUIRED'});
        return;
      }
    }
    final siteId = '${data['siteId'] ?? ''}'.trim();
    final deviceName = '${data['deviceName'] ?? session?.deviceName ?? ''}'.trim();
    final deviceModel = '${data['deviceModel'] ?? session?.deviceModel ?? ''}'.trim();
    final userId = session?.userId;
    final username = session?.username ?? '${data['username'] ?? ''}'.trim();
    final userName = session?.fullName.trim().isNotEmpty == true
        ? session!.fullName.trim()
        : (session?.username ?? '${data['userName'] ?? username}'.trim());
    final repo = AttendanceRepository(_appDatabase);
    final now = DateTime.now();
    try {
      final last = await repo.lastTodayFor(userId: userId, username: username, userName: userName, now: now);
      if (last != null && last.isCheckIn) {
        await _writeJson(request, 200, <String, dynamic>{
          'ok': true,
          'alreadyCheckedIn': true,
          'serverTime': now.toIso8601String(),
          'record': <String, dynamic>{
            'id': last.id,
            'at': last.at.toIso8601String(),
            'userName': last.userName,
          },
        });
        return;
      }
      final id = await repo.record(
        userId: userId,
        username: username,
        userName: userName.isEmpty ? username : userName,
        type: 'check_in',
        method: 'qr',
        at: now,
        deviceId: deviceId,
        deviceName: deviceName,
        deviceModel: deviceModel,
        ip: remoteIp,
        siteId: siteId,
      );
      _touchDevice(auth, deviceId, deviceName, deviceModel, remoteIp);
      _notify();
      await _writeJson(request, 200, <String, dynamic>{
        'ok': true,
        'alreadyCheckedIn': false,
        'serverTime': now.toIso8601String(),
        'record': <String, dynamic>{
          'id': id,
          'at': now.toIso8601String(),
          'userName': userName.isEmpty ? username : userName,
          'deviceId': deviceId,
        },
      });
    } catch (_) {
      await _writeJson(request, 500, <String, dynamic>{'error': 'CHECKIN_FAILED'});
    }
  }

  Future<HubSession?> verifyLogin({
    required String username,
    required String password,
    String deviceId = '',
    String deviceName = '',
    String deviceModel = '',
    String ip = '',
    DateTime? now,
  }) async {
    final trimmed = username.trim();
    if (trimmed.isEmpty || password.isEmpty) return null;
    final rows = await _appDatabase.db.query(
      'users',
      where: 'username = ? AND deleted_at IS NULL AND is_active = 1',
      whereArgs: <Object?>[trimmed],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    final hash = (row['password_hash'] as String?) ?? '';
    final salt = (row['password_salt'] as String?) ?? '';
    if (hash.isEmpty || !PasswordHasher.verify(password, salt, hash)) return null;
    final role = UserRole.fromString(row['role'] as String?);
    final fullName = (row['full_name'] as String?) ?? trimmed;
    final jobTitle = row['job_title'] as String?;
    final branchRaw = row['branch_id'];
    final branchId = branchRaw is int ? branchRaw : int.tryParse('${branchRaw ?? ''}');
    final userIdRaw = row['id'];
    final userId = userIdRaw is int ? userIdRaw : int.tryParse('${userIdRaw ?? ''}');
    final at = now ?? DateTime.now();
    final token = _sessions.issue(
      userId: userId,
      username: (row['username'] as String?) ?? trimmed,
      role: role,
      fullName: fullName,
      jobTitle: jobTitle,
      branchId: branchId,
      deviceId: deviceId.trim(),
      deviceName: deviceName.trim(),
      deviceModel: deviceModel.trim(),
      now: at,
    );
    if (deviceId.trim().isNotEmpty) {
      final device = registerDevice(
        deviceId.trim(),
        deviceName.trim(),
        model: deviceModel.trim(),
        user: trimmed,
        displayName: fullName,
        role: role.value,
        ip: ip,
      );
      device['lastLoginAt'] = at.toIso8601String();
    }
    return _sessions.resolve(token, now: at);
  }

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
      final session = await verifyLogin(
        username: username,
        password: password,
        deviceId: '${decoded['deviceId'] ?? ''}',
        deviceName: '${decoded['deviceName'] ?? ''}',
        deviceModel: '${decoded['deviceModel'] ?? ''}',
        ip: request.connectionInfo?.remoteAddress.address ?? '',
      );
      if (session == null) {
        await _writeJson(request, 401, <String, dynamic>{'error': 'INVALID_CREDENTIALS'});
        return;
      }
      await _writeJson(request, 200, <String, dynamic>{
        'ok': true,
        'token': session.token,
        'role': session.role.value,
        'username': session.username,
        'fullName': session.fullName,
        'jobTitle': session.jobTitle ?? '',
        'branchId': session.branchId,
        'userId': session.userId,
        'deviceId': session.deviceId,
        'expiresAt': session.expiresAt.toIso8601String(),
      });
    } catch (_) {
      await _writeJson(request, 500, <String, dynamic>{'error': 'LOGIN_FAILED'});
    }
  }

  Map<String, dynamic> registerDevice(
    String deviceId,
    String name, {
    String model = '',
    String user = '',
    String displayName = '',
    String role = '',
    String ip = '',
  }) {
    final now = DateTime.now().toIso8601String();
    final existing = _devices[deviceId];
    if (existing == null) {
      final created = <String, dynamic>{
        'deviceId': deviceId,
        'name': name.isEmpty ? deviceId : name,
        'model': model,
        'user': user,
        'displayName': displayName,
        'role': role,
        'ip': ip,
        'online': true,
        'firstSeen': now,
        'lastSeen': now,
        'joinedAt': now,
        'leftAt': '',
        'lastLoginAt': '',
        'lastPushAt': '',
        'lastPullAt': '',
        'pushedRows': 0,
        'pulledRows': 0,
        'presenceLog': <Map<String, dynamic>>[
          <String, dynamic>{'type': 'joined', 'at': now},
        ],
      };
      _devices[deviceId] = created;
      return created;
    }
    final wasOffline = existing['online'] != true;
    existing['lastSeen'] = now;
    existing['online'] = true;
    if (name.isNotEmpty) existing['name'] = name;
    if (model.isNotEmpty) existing['model'] = model;
    if (user.isNotEmpty) existing['user'] = user;
    if (displayName.isNotEmpty) existing['displayName'] = displayName;
    if (role.isNotEmpty) existing['role'] = role;
    if (ip.isNotEmpty) existing['ip'] = ip;
    if (wasOffline) {
      existing['joinedAt'] = now;
      existing['leftAt'] = '';
      final log = existing['presenceLog'];
      if (log is List) {
        log.add(<String, dynamic>{'type': 'joined', 'at': now});
        while (log.length > 50) {
          log.removeAt(0);
        }
      }
    }
    return existing;
  }

  int revokeDevice(String deviceId) {
    final trimmed = deviceId.trim();
    if (trimmed.isEmpty) return 0;
    _devices.remove(trimmed);
    final revoked = _sessions.revokeForDevice(trimmed);
    _notify();
    return revoked;
  }

  void _notify() {
    if (!_updates.isClosed) _updates.add(null);
  }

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

  Future<List<Map<String, dynamic>>> collectChangesSince(DateTime since, {UserRole? role}) async {
    final db = _appDatabase.db;
    final iso = since.toIso8601String();
    final changes = <Map<String, dynamic>>[];
    final tables = role == null ? SyncTables.entities : HubPermissions.readableTables(role);
    for (final table in tables) {
      try {
        final rows = await db.query(table, where: 'updated_at > ?', whereArgs: <Object?>[iso]);
        for (final row in rows) {
          final copy = Map<String, dynamic>.from(row);
          if (table == 'users' && role != null) {
            copy.remove('password_hash');
            copy.remove('password_salt');
          }
          changes.add(<String, dynamic>{'table': table, 'row': copy});
        }
      } catch (_) {}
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
