import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../../data/database/app_database.dart';
import '../../data/repositories/settings_repository.dart';
import '../../models/user.dart';
import '../lan/lan_order_server.dart';
import '../network/network_access_policy.dart';
import '../sync/hub_client_mode.dart';
import '../sync/hub_server_account.dart';
import '../sync/lan_sync_hub.dart';
import '../sync/sync_validation.dart';

/// جلسة دخول محفوظة على العقدة (سواء صدرت من السيرفر الرئيسي أو محليًا).
class RelaySessionInfo {
  RelaySessionInfo({
    required this.token,
    required this.username,
    required this.role,
    this.fullName = '',
    this.jobTitle = '',
    this.branchId,
    this.userId,
    this.deviceId = '',
    this.deviceName = '',
    required this.expiresAt,
  });

  final String token;
  final String username;
  final UserRole role;
  final String fullName;
  final String jobTitle;
  final int? branchId;
  final int? userId;
  final String deviceId;
  final String deviceName;
  final DateTime expiresAt;

  bool isExpired(DateTime now) => !now.isBefore(expiresAt);

  Map<String, dynamic> toJson() => <String, dynamic>{
        'token': token,
        'username': username,
        'role': role.value,
        'fullName': fullName,
        'jobTitle': jobTitle,
        'branchId': branchId,
        'userId': userId,
        'deviceId': deviceId,
        'deviceName': deviceName,
        'expiresAt': expiresAt.toIso8601String(),
      };

  static RelaySessionInfo? fromJson(Map<String, dynamic> map) {
    final token = '${map['token'] ?? ''}'.trim();
    if (token.isEmpty) return null;
    final expiresAt = DateTime.tryParse('${map['expiresAt'] ?? ''}');
    if (expiresAt == null) return null;
    int? integer(dynamic value) {
      if (value is int) return value;
      return int.tryParse('${value ?? ''}');
    }

    return RelaySessionInfo(
      token: token,
      username: '${map['username'] ?? ''}',
      role: UserRole.fromString('${map['role'] ?? ''}'),
      fullName: '${map['fullName'] ?? ''}',
      jobTitle: '${map['jobTitle'] ?? ''}',
      branchId: integer(map['branchId']),
      userId: integer(map['userId']),
      deviceId: '${map['deviceId'] ?? ''}',
      deviceName: '${map['deviceName'] ?? ''}',
      expiresAt: expiresAt,
    );
  }
}

/// عقدة توزيع (Relay) على موبايل موظف لما تغطية الواي فاي تبقى ضعيفة:
/// - بتشغّل نفس نقاط مركز المزامنة محليًا (push / pull / stream / login / ping)
///   على منفذ خاص (8091 افتراضي) فوق النسخة المحلية من قاعدة البيانات.
/// - بتشغّل منيو الشبكة والبوابة (LanOrderServer) على منفذ تاني (8088 افتراضي).
/// - بتحتفظ بالتعديلات في قاعدة البيانات المحلية وطابور sync_outbox، وبتحوّلها
///   للسيرفر الرئيسي عبر HubClientService.syncNow أول ما الاتصال يرجع، وبتسحب
///   تغييرات السيرفر الرئيسي وتوزّعها على الأجهزة القريبة بالبث اللحظي.
class LanRelayServer {
  LanRelayServer({
    required AppDatabase appDatabase,
    required SettingsRepository settingsRepository,
    required HubClientService hubClient,
    required LanOrderServer menuServer,
  })  : _appDatabase = appDatabase,
        _settingsRepository = settingsRepository,
        _hubClient = hubClient,
        _menuServer = menuServer,
        _hubHelper = LanSyncHub(
          appDatabase: appDatabase,
          settingsRepository: settingsRepository,
        );

  final AppDatabase _appDatabase;
  final SettingsRepository _settingsRepository;
  final HubClientService _hubClient;
  final LanOrderServer _menuServer;
  final LanSyncHub _hubHelper;

  static const String kSessionStoreKey = 'relay_sessions_v1';
  static const int defaultPort = 8091;
  static const int defaultMenuPort = 8088;
  static const Duration sessionTtl = Duration(hours: 12);

  void Function()? onChange;

  HttpServer? _server;
  WebSocket? _upstreamSocket;
  StreamSubscription<dynamic>? _upstreamSub;
  Timer? _reconnectTimer;
  Timer? _syncTimer;
  Timer? _pingTimer;
  Timer? _sweepTimer;
  Timer? _syncDebounce;

  bool _running = false;
  bool _syncing = false;
  bool _online = false;
  int _revision = 0;
  int _upstreamBackoff = 5;
  String _token = '';
  String? _ip;
  int _port = defaultPort;
  int _menuPort = defaultMenuPort;
  String _deviceId = '';
  String _deviceName = '';
  String _upstreamUrl = '';
  String? _lastError;
  DateTime? _lastSyncAt;
  int _pending = 0;

  final Map<String, RelaySessionInfo> _sessions = <String, RelaySessionInfo>{};
  final Map<String, Map<String, dynamic>> _devices = <String, Map<String, dynamic>>{};
  final Set<WebSocket> _streams = <WebSocket>{};

  bool get isRunning => _running;
  bool get running => _running;
  bool get online => _online;
  String? get ip => _ip;
  int get port => _port;
  int get menuPort => _menuPort;
  String get token => _token;
  int get revision => _revision;
  int get pending => _pending;
  String? get lastError => _lastError;
  DateTime? get lastSyncAt => _lastSyncAt;
  String get upstreamUrl => _upstreamUrl;
  int get downstreamDevices => _devices.length;

  String? get url {
    if (!_running || _ip == null) return null;
    return 'http://$_ip:$_port';
  }

  String? get menuUrl => _running ? _menuServer.menuUrl() : null;

  List<Map<String, dynamic>> get devices {
    _sweepDevices();
    final list = _devices.values.map((e) => Map<String, dynamic>.from(e)).toList();
    list.sort((a, b) =>
        (b['lastSeen'] as String? ?? '').compareTo(a['lastSeen'] as String? ?? ''));
    return list;
  }

  Future<bool> start({
    required int port,
    required int menuPort,
    required String token,
    required String deviceId,
    required String deviceName,
  }) async {
    await stop();
    _port = port <= 0 || port > 65535 ? defaultPort : port;
    _menuPort = menuPort <= 0 || menuPort > 65535 ? defaultMenuPort : menuPort;
    _token = token.trim();
    _deviceId = deviceId.trim();
    _deviceName = deviceName.trim();
    final detected = await LanOrderServer.detectLanIp();
    try {
      final server = await HttpServer.bind(InternetAddress.anyIPv4, _port, shared: false);
      _server = server;
      _ip = detected ?? '127.0.0.1';
      _revision = 0;
      _lastError = null;
      await _loadSessions();
      _registerSelf();
      server.listen(_handle, onError: (Object error, StackTrace stack) {}, cancelOnError: false);
      if (_menuPort != _port) {
        await _menuServer.start(
          port: _menuPort,
          requireToken: true,
          captivePortal: false,
        );
      }
      _running = true;
      _pingTimer = Timer.periodic(const Duration(seconds: 20), (_) => _pingStreams());
      _sweepTimer = Timer.periodic(const Duration(seconds: 10), (_) => _sweepDevices());
      _syncTimer = Timer.periodic(const Duration(seconds: 12), (_) {
        unawaited(_syncUpstream());
      });
      unawaited(_syncUpstream());
      unawaited(_connectUpstreamStream());
      _notify();
      return true;
    } catch (_) {
      _server = null;
      _running = false;
      _lastError = 'RELAY_START_FAILED';
      try {
        await _menuServer.stop();
      } catch (_) {}
      _notify();
      return false;
    }
  }

  Future<void> stop() async {
    _running = false;
    _online = false;
    _pingTimer?.cancel();
    _pingTimer = null;
    _sweepTimer?.cancel();
    _sweepTimer = null;
    _syncTimer?.cancel();
    _syncTimer = null;
    _syncDebounce?.cancel();
    _syncDebounce = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _closeUpstream();
    for (final socket in _streams.toList()) {
      try {
        await socket.close(WebSocketStatus.goingAway, 'relay_stopped');
      } catch (_) {}
    }
    _streams.clear();
    _devices.clear();
    final server = _server;
    _server = null;
    if (server != null) {
      try {
        await server.close(force: true);
      } catch (_) {}
    }
    try {
      await _menuServer.stop();
    } catch (_) {}
    _notify();
  }

  Future<void> dispose() async {
    await stop();
  }

  /// مزامنة فورية مع السيرفر الرئيسي (دفع المنتظر + سحب الجديد).
  Future<void> syncNow() => _syncUpstream();

  // ---------------------------------------------------------------------------
  // الجلسات
  // ---------------------------------------------------------------------------

  Future<void> _loadSessions() async {
    _sessions.clear();
    try {
      final raw = await _settingsRepository.getString(kSessionStoreKey, fallback: '');
      if (raw.trim().isEmpty) return;
      final decoded = jsonDecode(raw);
      final now = DateTime.now();
      if (decoded is List) {
        for (final item in decoded) {
          if (item is! Map) continue;
          final session = RelaySessionInfo.fromJson(
            <String, dynamic>{for (final e in item.entries) '${e.key}': e.value},
          );
          if (session == null || session.isExpired(now)) continue;
          _sessions[session.token] = session;
        }
      }
    } catch (_) {}
  }

  Future<void> _saveSessions() async {
    try {
      final now = DateTime.now();
      _sessions.removeWhere((_, session) => session.isExpired(now));
      final list = _sessions.values.map((s) => s.toJson()).toList();
      await _settingsRepository.setValue(kSessionStoreKey, jsonEncode(list));
    } catch (_) {}
  }

  RelaySessionInfo? _resolveSession(String token) {
    final session = _sessions[token];
    if (session == null) return null;
    if (session.isExpired(DateTime.now())) {
      _sessions.remove(token);
      return null;
    }
    return session;
  }

  _RelayAuth _authFor(HttpRequest request) {
    final header = request.headers.value(HttpHeaders.authorizationHeader) ?? '';
    String? sessionToken;
    if (header.toLowerCase().startsWith('bearer ')) {
      sessionToken = header.substring(7).trim();
    }
    sessionToken ??= request.headers.value('x-session-token');
    if (sessionToken == null || sessionToken.isEmpty) {
      sessionToken = request.uri.queryParameters['s'];
    }
    if (sessionToken != null && sessionToken.isNotEmpty) {
      final session = _resolveSession(sessionToken);
      if (session != null) return _RelayAuth.session(session);
      return const _RelayAuth.rejected();
    }
    if (_token.isEmpty ||
        request.headers.value('x-sync-token') == _token ||
        request.uri.queryParameters['k'] == _token) {
      return const _RelayAuth.master();
    }
    return const _RelayAuth.rejected();
  }

  bool _deviceAllowed(_RelayAuth auth, String deviceId) {
    final session = auth.session;
    if (session == null || session.deviceId.isEmpty) return true;
    return deviceId.trim() == session.deviceId;
  }

  Future<bool> _isNetworkAllowed(String remoteAddress) async {
    try {
      final allowlist = await _settingsRepository.getString(
        NetworkAccessPolicy.settingKey,
        fallback: '',
      );
      return NetworkAccessPolicy.isAllowed(remoteAddress, allowlist: allowlist);
    } catch (_) {
      return NetworkAccessPolicy.isAllowed(remoteAddress);
    }
  }

  // ---------------------------------------------------------------------------
  // HTTP
  // ---------------------------------------------------------------------------

  Future<void> _handle(HttpRequest request) async {
    try {
      final path = request.uri.path;
      final remoteIpCheck = request.connectionInfo?.remoteAddress.address ?? '';
      if (!await _isNetworkAllowed(remoteIpCheck)) {
        await _writeJson(request, 403, <String, dynamic>{'error': 'NETWORK_NOT_ALLOWED'});
        return;
      }
      if (path == '/api/auth/login' && request.method == 'POST') {
        await _handleLogin(request);
        return;
      }
      if (path == '/api/relay/status' && request.method == 'GET') {
        await _writeJson(request, 200, <String, dynamic>{
          'ok': true,
          'relay': true,
          'running': _running,
          'online': _online,
          'pending': _pending,
          'downstream': _devices.length,
          'revision': _revision,
          'lastSyncAt': _lastSyncAt?.toIso8601String(),
          'serverTime': DateTime.now().toIso8601String(),
        });
        return;
      }
      final auth = _authFor(request);
      if (auth.rejected) {
        await _writeJson(request, 401, <String, dynamic>{'error': 'UNAUTHORIZED'});
        return;
      }
      final remoteIp = request.connectionInfo?.remoteAddress.address ?? '';
      if (path == '/api/sync/stream' && request.method == 'GET') {
        await _handleStream(request, auth, remoteIp);
        return;
      }
      if (path == '/api/sync/ping' && request.method == 'GET') {
        final device = request.uri.queryParameters['device'] ?? '';
        final name = request.uri.queryParameters['name'] ?? '';
        final model = request.uri.queryParameters['model'] ?? '';
        if (!_deviceAllowed(auth, device)) {
          await _writeJson(request, 403, <String, dynamic>{'error': 'DEVICE_MISMATCH'});
          return;
        }
        if (device.isNotEmpty) _touchDevice(auth, device, name, model, remoteIp);
        await _writeJson(request, 200, <String, dynamic>{
          'ok': true,
          'relay': true,
          'hubDeviceId': _deviceId,
          'serverAccount': HubServerAccount.username,
          'serverTime': DateTime.now().toIso8601String(),
          'devices': _devices.length,
          'revision': _revision,
          'stream': true,
          'online': _online,
          'pending': _pending,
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
        if (device.isNotEmpty) _touchDevice(auth, device, name, model, remoteIp);
        await _writeJson(request, 200, <String, dynamic>{
          'hubDeviceId': _deviceId,
          'devices': devices,
          'serverTime': DateTime.now().toIso8601String(),
          'relay': true,
        });
        return;
      }
      if (path == '/api/sync/devices/revoke' && request.method == 'POST') {
        if (!(auth.isMaster || (auth.role?.isGeneralManager ?? false))) {
          await _writeJson(request, 403, <String, dynamic>{'error': 'FORBIDDEN'});
          return;
        }
        final body = await _readBody(request);
        dynamic decoded;
        try {
          decoded = body == null ? null : jsonDecode(body);
        } catch (_) {
          decoded = null;
        }
        final deviceId = decoded is Map ? '${decoded['deviceId'] ?? ''}'.trim() : '';
        if (deviceId.isEmpty) {
          await _writeJson(request, 400, <String, dynamic>{'error': 'DEVICE_ID_REQUIRED'});
          return;
        }
        if (deviceId == _deviceId) {
          await _writeJson(request, 400, <String, dynamic>{'error': 'CANNOT_REVOKE_SERVER_DEVICE'});
          return;
        }
        _devices.remove(deviceId);
        var revoked = 0;
        _sessions.removeWhere((_, session) {
          final match = session.deviceId == deviceId;
          if (match) revoked++;
          return match;
        });
        await _saveSessions();
        for (final socket in _streams.toList()) {
          // نغلق أي بث تابع للجهاز المطرود عبر إشعار بإلغاء.
          try {
            socket.add(jsonEncode(<String, dynamic>{'type': 'revoked'}));
          } catch (_) {}
        }
        _notify();
        await _writeJson(request, 200, <String, dynamic>{
          'ok': true,
          'deviceId': deviceId,
          'revokedSessions': revoked,
        });
        return;
      }
      if (path == '/api/sync/push' && request.method == 'POST') {
        await _handlePush(request, auth, remoteIp);
        return;
      }
      if (path == '/api/sync/pull' && request.method == 'GET') {
        await _handlePull(request, auth, remoteIp);
        return;
      }
      if (path == '/api/attendance/checkin' && request.method == 'POST') {
        await _proxyAttendanceCheckin(request);
        return;
      }
      await _writeJson(request, 404, <String, dynamic>{'error': 'NOT_FOUND'});
    } catch (_) {
      try {
        await _writeJson(request, 500, <String, dynamic>{'error': 'SERVER_ERROR'});
      } catch (_) {}
    }
  }

  Future<String?> _readBody(HttpRequest request, {int? maxBytes}) async {
    final limit = maxBytes ?? SyncLimits.maxPayloadBytes;
    final builder = BytesBuilder(copy: false);
    var total = 0;
    await for (final chunk in request) {
      total += chunk.length;
      if (total > limit) return null;
      builder.add(chunk);
    }
    return utf8.decode(builder.takeBytes(), allowMalformed: true);
  }

  Future<void> _handleLogin(HttpRequest request) async {
    final remoteIp = request.connectionInfo?.remoteAddress.address ?? '';
    final body = await _readBody(request, maxBytes: 16 * 1024);
    if (body == null) {
      await _writeJson(request, 413, <String, dynamic>{'error': 'PAYLOAD_TOO_LARGE'});
      return;
    }
    dynamic decoded;
    try {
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
    final deviceId = '${decoded['deviceId'] ?? ''}'.trim();
    final deviceName = '${decoded['deviceName'] ?? ''}'.trim();
    final deviceModel = '${decoded['deviceModel'] ?? ''}'.trim();
    if (username.isEmpty || password.isEmpty) {
      await _writeJson(request, 400, <String, dynamic>{'error': 'CREDENTIALS_REQUIRED'});
      return;
    }
    // 1) محاولة الدخول على السيرفر الرئيسي أولاً (عشان الجهاز ياخد جلسة معتمدة).
    final config = await _hubClient.loadConfig();
    if (config.isClient && config.isConfigured && config.hubUrl.trim().isNotEmpty) {
      try {
        final session = await HubClientAuth.login(
          hubUrl: config.hubUrl,
          username: username,
          password: password,
          deviceId: deviceId,
          deviceName: deviceName,
          deviceModel: deviceModel,
        );
        final info = RelaySessionInfo(
          token: session.token,
          username: session.username,
          role: UserRole.fromString(session.role),
          fullName: session.displayName,
          jobTitle: session.jobTitle,
          branchId: session.branchId,
          userId: session.userId,
          deviceId: deviceId,
          deviceName: deviceName,
          expiresAt: DateTime.now().add(sessionTtl),
        );
        _sessions[info.token] = info;
        await _saveSessions();
        if (deviceId.isNotEmpty) {
          _touchDevice(_RelayAuth.session(info), deviceId, deviceName, deviceModel, remoteIp);
          final d = _devices[deviceId];
          if (d != null) d['lastLoginAt'] = DateTime.now().toIso8601String();
        }
        _notify();
        await _writeJson(request, 200, <String, dynamic>{
          'ok': true,
          'token': info.token,
          'role': info.role.value,
          'username': info.username,
          'fullName': info.fullName,
          'jobTitle': info.jobTitle,
          'branchId': info.branchId,
          'userId': info.userId,
          'deviceId': deviceId,
          'isServerAccount': HubServerAccount.isReservedUsername(info.username),
          'expiresAt': info.expiresAt.toIso8601String(),
          'relay': true,
        });
        return;
      } on HubAuthException catch (e) {
        if (e.message != 'HUB_UNREACHABLE') {
          final status = e.message == 'HUB_AUTH_INVALID' || e.message == 'HUB_AUTH_401' ? 401 : 403;
          await _writeJson(request, status, <String, dynamic>{'error': e.message});
          return;
        }
        // السيرفر الرئيسي مش متاح: نجرب التحقق المحلي من نسخة المستخدمين.
      } catch (_) {
        // نجرب المحلي.
      }
    }
    try {
      final session = await _hubHelper.verifyLogin(
        username: username,
        password: password,
        deviceId: deviceId,
        deviceName: deviceName,
        deviceModel: deviceModel,
        ip: remoteIp,
        remoteAddress: remoteIp,
      );
      if (session == null) {
        await _writeJson(request, 401, <String, dynamic>{'error': 'INVALID_CREDENTIALS'});
        return;
      }
      final info = RelaySessionInfo(
        token: session.token,
        username: session.username,
        role: session.role,
        fullName: session.fullName,
        jobTitle: session.jobTitle ?? '',
        branchId: session.branchId,
        userId: session.userId,
        deviceId: deviceId,
        deviceName: deviceName,
        expiresAt: session.expiresAt,
      );
      _sessions[info.token] = info;
      await _saveSessions();
      _notify();
      await _writeJson(request, 200, <String, dynamic>{
        'ok': true,
        'token': info.token,
        'role': info.role.value,
        'username': info.username,
        'fullName': info.fullName,
        'jobTitle': info.jobTitle,
        'branchId': info.branchId,
        'userId': info.userId,
        'deviceId': deviceId,
        'isServerAccount': HubServerAccount.isReservedUsername(info.username),
        'expiresAt': info.expiresAt.toIso8601String(),
        'relay': true,
        'local': true,
      });
    } on HubLoginRejected catch (e) {
      await _writeJson(request, 403, <String, dynamic>{'error': e.code});
    } catch (_) {
      await _writeJson(request, 503, <String, dynamic>{'error': 'RELAY_OFFLINE'});
    }
  }

  Future<void> _handlePush(HttpRequest request, _RelayAuth auth, String remoteIp) async {
    if (request.contentLength > SyncLimits.maxPayloadBytes) {
      await _writeJson(request, 413, <String, dynamic>{'error': 'PAYLOAD_TOO_LARGE'});
      return;
    }
    final body = await _readBody(request);
    if (body == null) {
      await _writeJson(request, 413, <String, dynamic>{'error': 'PAYLOAD_TOO_LARGE'});
      return;
    }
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
    final device = data['deviceId']?.toString().trim() ?? '';
    final deviceName = data['deviceName']?.toString() ?? '';
    if (!_deviceAllowed(auth, device)) {
      await _writeJson(request, 403, <String, dynamic>{'error': 'DEVICE_MISMATCH'});
      return;
    }
    if (device.isEmpty) {
      await _writeJson(request, 400, <String, dynamic>{'error': 'DEVICE_ID_REQUIRED'});
      return;
    }
    final rawChanges = data['changes'];
    final changes = rawChanges is List ? rawChanges : const <dynamic>[];
    if (changes.length > SyncLimits.maxRowsPerPush) {
      await _writeJson(request, 413, <String, dynamic>{'error': 'TOO_MANY_ROWS'});
      return;
    }
    final stats = await _hubHelper.applyPushChanges(
      changes,
      deviceId: device,
      deviceName: deviceName,
      role: auth.role,
      branchId: auth.session?.branchId,
    );
    final touched = _touchDevice(auth, device, deviceName, '', remoteIp);
    touched['lastPushAt'] = DateTime.now().toIso8601String();
    touched['pushedRows'] = (touched['pushedRows'] as int? ?? 0) + stats.applied;
    if (stats.applied > 0) {
      _revision++;
      _broadcast(<String, dynamic>{
        'type': 'change',
        'table': '*',
        'id': null,
        'revision': _revision,
        'serverTime': DateTime.now().toIso8601String(),
        'relay': true,
      });
      _scheduleUpstreamSync();
    }
    _notify();
    await _writeJson(request, 200, <String, dynamic>{
      'ok': true,
      'stats': stats.toJson(),
      'serverTime': DateTime.now().toIso8601String(),
      'revision': _revision,
      'relay': true,
      'online': _online,
    });
  }

  Future<void> _handlePull(HttpRequest request, _RelayAuth auth, String remoteIp) async {
    final device = request.uri.queryParameters['device'] ?? '';
    final name = request.uri.queryParameters['name'] ?? '';
    final model = request.uri.queryParameters['model'] ?? '';
    if (!_deviceAllowed(auth, device)) {
      await _writeJson(request, 403, <String, dynamic>{'error': 'DEVICE_MISMATCH'});
      return;
    }
    final sinceRaw = request.uri.queryParameters['since'] ?? '';
    final parsed = DateTime.tryParse(sinceRaw);
    final now = DateTime.now();
    final since = (parsed == null || parsed.isAfter(now))
        ? DateTime.fromMillisecondsSinceEpoch(0)
        : parsed;
    final changes = await _hubHelper.collectChangesSince(since, role: auth.role);
    if (device.isNotEmpty) {
      final d = _touchDevice(auth, device, name, model, remoteIp);
      d['lastPullAt'] = now.toIso8601String();
      d['pulledRows'] = (d['pulledRows'] as int? ?? 0) + changes.length;
      _notify();
    }
    await _writeJson(request, 200, <String, dynamic>{
      'ok': true,
      'changes': changes,
      'serverTime': now.toIso8601String(),
      'revision': _revision,
      'relay': true,
      'online': _online,
    });
  }

  Future<void> _handleStream(HttpRequest request, _RelayAuth auth, String remoteIp) async {
    final device = request.uri.queryParameters['device'] ?? '';
    final name = request.uri.queryParameters['name'] ?? '';
    final model = request.uri.queryParameters['model'] ?? '';
    if (!_deviceAllowed(auth, device)) {
      await _writeJson(request, 403, <String, dynamic>{'error': 'DEVICE_MISMATCH'});
      return;
    }
    if (device.isEmpty) {
      await _writeJson(request, 400, <String, dynamic>{'error': 'DEVICE_ID_REQUIRED'});
      return;
    }
    if (!WebSocketTransformer.isUpgradeRequest(request)) {
      await _writeJson(request, 400, <String, dynamic>{'error': 'UPGRADE_REQUIRED'});
      return;
    }
    WebSocket socket;
    try {
      socket = await WebSocketTransformer.upgrade(request);
    } catch (_) {
      return;
    }
    _streams.add(socket);
    _touchDevice(auth, device, name, model, remoteIp)['lastStreamAt'] =
        DateTime.now().toIso8601String();
    try {
      socket.add(jsonEncode(<String, dynamic>{
        'type': 'hello',
        'deviceId': _deviceId,
        'serverAccount': HubServerAccount.username,
        'revision': _revision,
        'role': auth.role?.value ?? 'master',
        'serverTime': DateTime.now().toIso8601String(),
        'relay': true,
        'online': _online,
      }));
    } catch (_) {}
    socket.listen(
      (dynamic message) {
        if (message is String && message == 'ping') {
          try {
            socket.add(jsonEncode(<String, dynamic>{
              'type': 'pong',
              'serverTime': DateTime.now().toIso8601String(),
            }));
          } catch (_) {}
        }
      },
      onDone: () => _dropStream(socket),
      onError: (_) => _dropStream(socket),
      cancelOnError: true,
    );
    _notify();
  }

  Future<void> _proxyAttendanceCheckin(HttpRequest request) async {
    final body = await _readBody(request, maxBytes: 16 * 1024);
    if (body == null) {
      await _writeJson(request, 413, <String, dynamic>{'error': 'PAYLOAD_TOO_LARGE'});
      return;
    }
    final config = await _hubClient.loadConfig();
    if (!config.isClient || !config.isConfigured) {
      await _writeJson(request, 503, <String, dynamic>{'error': 'RELAY_NOT_CONFIGURED'});
      return;
    }
    final base = Uri.tryParse(config.hubUrl.trim().replaceAll(RegExp(r'/+$'), ''));
    if (base == null || !base.hasScheme) {
      await _writeJson(request, 503, <String, dynamic>{'error': 'HUB_URL_INVALID'});
      return;
    }
    const timeout = Duration(seconds: 12);
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final prefix = base.path.replaceAll(RegExp(r'/+$'), '');
      final uri = base.replace(path: '$prefix/api/attendance/checkin');
      final forward = await client.postUrl(uri).timeout(timeout);
      forward.headers.contentType = ContentType.json;
      forward.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${config.token}');
      if (_deviceId.isNotEmpty) forward.headers.set('x-device-id', _deviceId);
      forward.write(body);
      final response = await forward.close().timeout(timeout);
      final text = await utf8.decoder.bind(response).join().timeout(timeout);
      request.response.statusCode = response.statusCode;
      request.response.headers.contentType =
          ContentType('application', 'json', charset: 'utf-8');
      request.response.write(text);
      await request.response.close();
    } catch (_) {
      await _writeJson(request, 503, <String, dynamic>{'error': 'RELAY_OFFLINE'});
    } finally {
      client.close(force: true);
    }
  }

  // ---------------------------------------------------------------------------
  // التحويل للسيرفر الرئيسي (النسخة المحلية + الطابور)
  // ---------------------------------------------------------------------------

  Future<void> _syncUpstream() async {
    if (!_running || _syncing) return;
    _syncing = true;
    try {
      final config = await _hubClient.loadConfig();
      if (!config.isClient || !config.isConfigured) {
        _online = false;
        _upstreamUrl = '';
        _pending = 0;
        _lastError = 'HUB_NOT_CONFIGURED';
        _notify();
        return;
      }
      _upstreamUrl = config.hubUrl;
      final deviceId = _deviceId.isEmpty ? await _hubHelper.ensureDeviceId() : _deviceId;
      final deviceName = _deviceName.isEmpty ? 'relay' : _deviceName;
      final result = await _hubClient.syncNow(deviceId: deviceId, deviceName: deviceName);
      if (!result.ok) {
        _online = false;
        _lastError = result.error;
        _notify();
        return;
      }
      _online = true;
      _lastError = null;
      _lastSyncAt = result.serverTime ?? DateTime.now();
      _pending = await _hubClient.pendingCount();
      if (result.applied > 0 || result.pushed > 0) {
        _revision++;
        _broadcast(<String, dynamic>{
          'type': 'change',
          'table': '*',
          'id': null,
          'revision': _revision,
          'serverTime': DateTime.now().toIso8601String(),
          'relay': true,
        });
      }
      _notify();
    } catch (_) {
      _online = false;
      _notify();
    } finally {
      _syncing = false;
    }
  }

  void _scheduleUpstreamSync() {
    _syncDebounce?.cancel();
    _syncDebounce = Timer(const Duration(milliseconds: 400), () {
      unawaited(_syncUpstream());
    });
  }

  Future<void> _connectUpstreamStream() async {
    if (!_running) return;
    final config = await _hubClient.loadConfig();
    if (!config.isClient || !config.isConfigured) {
      _scheduleReconnect();
      return;
    }
    final base = Uri.tryParse(config.hubUrl.trim().replaceAll(RegExp(r'/+$'), ''));
    if (base == null || base.host.isEmpty) {
      _scheduleReconnect();
      return;
    }
    final scheme = base.scheme == 'https' ? 'wss' : 'ws';
    final uri = base.replace(
      scheme: scheme,
      path: '${base.path.replaceAll(RegExp(r'/+$'), '')}/api/sync/stream',
      queryParameters: <String, String>{'device': _deviceId, 'name': _deviceName},
    );
    try {
      final socket = await WebSocket.connect(
        uri.toString(),
        headers: <String, dynamic>{
          HttpHeaders.authorizationHeader: 'Bearer ${config.token}',
        },
      ).timeout(const Duration(seconds: 10));
      if (!_running) {
        try {
          await socket.close();
        } catch (_) {}
        return;
      }
      _upstreamSocket = socket;
      _upstreamBackoff = 5;
      _upstreamSub = socket.listen(
        (dynamic raw) {
          if (raw is! String) return;
          try {
            final decoded = jsonDecode(raw);
            if (decoded is Map &&
                (decoded['type'] == 'change' || decoded['type'] == 'hello')) {
              _scheduleUpstreamSync();
            }
          } catch (_) {}
        },
        onDone: _onUpstreamClosed,
        onError: (_) => _onUpstreamClosed(),
        cancelOnError: true,
      );
      _scheduleUpstreamSync();
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _onUpstreamClosed() {
    _upstreamSocket = null;
    _upstreamSub = null;
    if (_running) _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (!_running) return;
    _reconnectTimer?.cancel();
    final delay = Duration(seconds: _upstreamBackoff);
    _upstreamBackoff = _upstreamBackoff >= 30 ? 30 : _upstreamBackoff * 2;
    _reconnectTimer = Timer(delay, () {
      unawaited(_connectUpstreamStream());
    });
  }

  void _closeUpstream() {
    _upstreamSub?.cancel();
    _upstreamSub = null;
    final socket = _upstreamSocket;
    _upstreamSocket = null;
    if (socket != null) {
      try {
        socket.close();
      } catch (_) {}
    }
  }

  // ---------------------------------------------------------------------------
  // الأجهزة والبث
  // ---------------------------------------------------------------------------

  void _registerSelf() {
    final now = DateTime.now().toIso8601String();
    _devices[_deviceId] = <String, dynamic>{
      'deviceId': _deviceId,
      'name': _deviceName.isEmpty ? 'relay' : _deviceName,
      'model': 'relay',
      'user': HubServerAccount.username,
      'role': HubServerAccount.marker,
      'online': true,
      'isServer': true,
      'isRelay': true,
      'lastSeen': now,
    };
  }

  Map<String, dynamic> _touchDevice(
    _RelayAuth auth,
    String deviceId,
    String name,
    String model,
    String ip,
  ) {
    final now = DateTime.now().toIso8601String();
    final existing = _devices[deviceId];
    if (existing == null) {
      final created = <String, dynamic>{
        'deviceId': deviceId,
        'name': name.isEmpty ? deviceId : name,
        'model': model,
        'user': auth.session?.username ?? HubServerAccount.username,
        'role': auth.role?.value ?? HubServerAccount.marker,
        'online': true,
        'isServer': false,
        'isRelay': false,
        'firstSeen': now,
        'lastSeen': now,
      };
      _devices[deviceId] = created;
      return created;
    }
    existing['online'] = true;
    existing['lastSeen'] = now;
    if (name.isNotEmpty) existing['name'] = name;
    if (model.isNotEmpty) existing['model'] = model;
    if (auth.session != null) {
      existing['user'] = auth.session!.username;
      existing['role'] = auth.session!.role.value;
    }
    return existing;
  }

  void _sweepDevices() {
    final now = DateTime.now();
    var changed = false;
    for (final device in _devices.values) {
      if (device['deviceId'] == _deviceId) continue;
      if (device['online'] != true) continue;
      final lastSeen = DateTime.tryParse('${device['lastSeen'] ?? ''}');
      if (lastSeen == null) continue;
      if (now.difference(lastSeen) <= const Duration(seconds: 45)) continue;
      device['online'] = false;
      changed = true;
    }
    if (changed) _notify();
  }

  void _broadcast(Map<String, dynamic> payload) {
    final text = jsonEncode(payload);
    for (final socket in _streams.toList()) {
      try {
        socket.add(text);
      } catch (_) {
        _dropStream(socket);
      }
    }
  }

  void _pingStreams() {
    final text = jsonEncode(<String, dynamic>{
      'type': 'ping',
      'serverTime': DateTime.now().toIso8601String(),
      'revision': _revision,
      'relay': true,
    });
    for (final socket in _streams.toList()) {
      try {
        socket.add(text);
      } catch (_) {
        _dropStream(socket);
      }
    }
  }

  void _dropStream(WebSocket socket) {
    if (_streams.remove(socket)) {
      try {
        socket.close();
      } catch (_) {}
      _notify();
    }
  }

  void _notify() {
    try {
      onChange?.call();
    } catch (_) {}
  }

  Future<void> _writeJson(HttpRequest request, int status, Map<String, dynamic> body) async {
    request.response.statusCode = status;
    request.response.headers.contentType =
        ContentType('application', 'json', charset: 'utf-8');
    request.response.headers.set('Cache-Control', 'no-store');
    request.response.headers.set('X-Content-Type-Options', 'nosniff');
    request.response.write(jsonEncode(body));
    await request.response.close();
  }

  static String generateToken() {
    final random = Random.secure();
    final bytes = List<int>.generate(12, (_) => random.nextInt(256));
    final buffer = StringBuffer();
    for (final b in bytes) {
      buffer.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }
}

class _RelayAuth {
  const _RelayAuth.master()
      : rejected = false,
        session = null;

  const _RelayAuth.session(RelaySessionInfo this.session) : rejected = false;

  const _RelayAuth.rejected()
      : rejected = true,
        session = null;

  final bool rejected;
  final RelaySessionInfo? session;

  bool get isMaster => !rejected && session == null;
  UserRole? get role => session?.role;
}