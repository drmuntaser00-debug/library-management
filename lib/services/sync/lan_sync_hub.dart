import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../../data/database/app_database.dart';
import '../../data/database/id_ranges.dart';
import '../../domain/verticals/business_template.dart';
import '../../data/repositories/attendance_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../models/user.dart';
import '../lan/lan_order_server.dart';
import '../network/network_access_policy.dart';
import '../printing/receipt_layout.dart';
import '../printing/printer_service.dart';
import '../security/permissions.dart';
import '../security/password_hasher.dart';
import 'manager_device_binding.dart';
import 'hub_access_policy.dart';
import 'hub_join_html.dart';
import 'hub_permissions.dart';
import 'hub_server_account.dart';
import 'hub_session.dart';
import 'lan_sync_merge.dart';
import 'sync_rate_limiter.dart';
import 'sync_tables.dart';
import 'sync_validation.dart';
import '../../l10n/ui_strings.dart';

/// مركز المزامنة المحلي على نفس الواي فاي (بدون إنترنت).
///
/// جهاز واحد (الكمبيوتر أو الهاتف اللي عليه السيرفر) يشغّل المركز، وباقي
/// الأجهزة تدفع تغييراتها وتسحب تغييرات الآخرين عبر HTTP + بث لحظي WebSocket:
///   GET  /api/sync/stream   بث لحظي بإشعارات التغييرات
///   GET  /api/sync/ping     نبضة جهاز
///   GET  /api/sync/devices  قائمة الأجهزة
///   POST /api/sync/devices/revoke  طرد جهاز
///   POST /api/sync/push     دفع صفوف متغيرة
///   GET  /api/sync/pull     سحب صفوف بعد تاريخ
///   POST /api/auth/login    دخول مستخدم
///   POST /api/attendance/checkin  تسجيل حضور
///   POST /api/print/receipt  طباعة إيصال على طابعة السيرفر
class LanSyncHub {
  LanSyncHub({required AppDatabase appDatabase, required SettingsRepository settingsRepository})
      : _appDatabase = appDatabase,
        _settingsRepository = settingsRepository;

  final AppDatabase _appDatabase;
  final SettingsRepository _settingsRepository;

  static const String kDeviceIdKey = 'lan_sync_device_id';
  static const String kDeviceNameKey = 'lan_sync_device_name';

  /// طباعة إيصال على الطابعة المعرّفة في تطبيق السيرفر (بيضبطها تطبيق السيرفر).
  /// بترجع null لو الطباعة نجحت أو كود الخطأ.
  Future<String?> Function(List<ReceiptLine> lines)? printHandler;

  /// طباعة على طابعة قسم معيّن (المعمل، الصيدلية...). لو مش متظبط، بيستخدم [printHandler].
  Future<String?> Function(String station, List<ReceiptLine> lines)? stationPrintHandler;

  /// شهادة اشتراك السيرفر، بتتبعت للأجهزة اللي داخلة بحساب عشان تشتغل بيها.
  String? Function()? licenseTokenProvider;

  /// إرسال أوامر ESC/POS خام لطابعة السيرفر (ملصقات، QR، فتح درج النقود).
  Future<String?> Function(List<int> bytes)? rawPrintHandler;

  /// عرض ورق طابعة السيرفر (58 أو 80) عشان الجهاز يرتّب الإيصال عليه.
  Future<int> Function()? printerPaperWidth;

  static const int maxPrintLines = 400;

  static const int discoveryPort = 8095;
  static const String discoveryRequest = 'LIBHUB_DISCOVER';

  static const Duration presenceOfflineAfter = Duration(seconds: 45);
  static const Duration presenceSweepInterval = Duration(seconds: 10);
  static const Duration streamPingInterval = Duration(seconds: 20);

  HttpServer? _server;
  String? _ip;
  int _port = 8090;
  String _token = '';
  String _deviceId = '';
  String _deviceName = '';

  final Map<String, Map<String, dynamic>> _devices = <String, Map<String, dynamic>>{};
  final StreamController<void> _updates = StreamController<void>.broadcast();
  final StreamController<Map<String, dynamic>> _changes =
      StreamController<Map<String, dynamic>>.broadcast();
  final HubSessionStore _sessions = HubSessionStore();
  final Set<SyncStreamClient> _streams = <SyncStreamClient>{};

  final SlidingWindowRateLimiter loginLimiter =
      SlidingWindowRateLimiter(maxRequests: 10, window: const Duration(minutes: 5));
  final SlidingWindowRateLimiter pushLimiter =
      SlidingWindowRateLimiter(maxRequests: 240, window: const Duration(minutes: 1));
  final SlidingWindowRateLimiter pullLimiter =
      SlidingWindowRateLimiter(maxRequests: 240, window: const Duration(minutes: 1));
  final SlidingWindowRateLimiter streamLimiter =
      SlidingWindowRateLimiter(maxRequests: 30, window: const Duration(minutes: 1));

  RawDatagramSocket? _discovery;
  Timer? _presenceTimer;
  Timer? _streamPing;
  int _revision = 0;

  bool get isRunning => _server != null;
  HubSessionStore get sessions => _sessions;
  String? get ip => _ip;
  int get port => _port;
  String get token => _token;
  String get deviceId => _deviceId;
  String get deviceName => _deviceName;
  Stream<void> get updates => _updates.stream;
  Stream<Map<String, dynamic>> get changes => _changes.stream;
  int get streamClients => _streams.length;
  int get revision => _revision;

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
    list.sort((a, b) =>
        (b['lastSeen'] as String? ?? '').compareTo(a['lastSeen'] as String? ?? ''));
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
      final leftId = '${device['deviceId'] ?? ''}';
      if (leftId.isNotEmpty) unawaited(_flagOfflineAttendance(leftId, at));
    }
    if (changed) _notify();
  }

  void sweepPresence({DateTime? now}) => _sweepPresence(now: now);

  Future<void> _flagOfflineAttendance(String deviceId, DateTime leftAt) async {
    try {
      await AttendanceRepository(_appDatabase)
          .flagOfflineAfterCheckin(deviceId: deviceId, leftAt: leftAt);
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
    _deviceName = await _settingsRepository.getString(
      kDeviceNameKey,
      fallback: tr('device_short', <String, Object>{'id': saved.length >= 4 ? saved.substring(0, 4) : saved}),
    );
    return _deviceId;
  }

  Future<bool> start({required int port, required String token}) async {
    await stop();
    await ensureDeviceId();
    try {
      await HubServerAccount.ensure(_appDatabase);
    } catch (_) {}
    final safePort = port <= 0 || port > 65535 ? 8090 : port;
    final detected = await LanOrderServer.detectLanIp();
    try {
      final server = await HttpServer.bind(InternetAddress.anyIPv4, safePort, shared: false);
      _server = server;
      _port = safePort;
      _ip = detected ?? '127.0.0.1';
      _token = token;
      final serverDevice = registerDevice(
        _deviceId,
        _deviceName,
        model: 'server',
        user: HubServerAccount.username,
        displayName: HubServerAccount.displayName,
        role: HubServerAccount.marker,
        ip: _ip ?? '',
      );
      serverDevice['isServer'] = true;
      server.listen(_handle, onError: (Object error, StackTrace stack) {}, cancelOnError: false);
      await _startDiscovery();
      _presenceTimer?.cancel();
      _presenceTimer = Timer.periodic(presenceSweepInterval, (_) => _sweepPresence());
      _streamPing?.cancel();
      _streamPing = Timer.periodic(streamPingInterval, (_) => _pingStreams());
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
    _streamPing?.cancel();
    _streamPing = null;
    for (final client in _streams.toList()) {
      try {
        await client.socket.close(WebSocketStatus.goingAway, 'hub_stopped');
      } catch (_) {}
    }
    _streams.clear();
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
    await _changes.close();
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

  /// هل الطلب جاي من جهاز السيرفر نفسه؟
  bool isServerDeviceRequest(HttpRequest request, {String deviceId = ''}) {
    final remote = request.connectionInfo?.remoteAddress.address ?? '';
    final localIp = _ip;
    final fromLocal = HubAccessPolicy.isLocalAddress(remote) ||
        (localIp != null && localIp.isNotEmpty && remote == localIp);
    if (!fromLocal) return false;
    final requested = deviceId.trim();
    if (requested.isEmpty) return true;
    return requested == _deviceId;
  }

  /// هل عنوان العميل مسموح بالوصول للسيرفر؟ (شبكة محلية خاصة افتراضياً،
  /// أو النطاقات المحددة في إعدادات «الأجهزة المسموحة»).
  Future<bool> isNetworkAllowed(String remoteAddress) async {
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

  Future<void> _handle(HttpRequest request) async {
    try {
      final path = request.uri.path;
      final remoteIpCheck = request.connectionInfo?.remoteAddress.address ?? '';
      if (!await isNetworkAllowed(remoteIpCheck)) {
        await _audit(
          request,
          'rejected_network',
          'network not allowed ${SyncValidator.sanitizeText(remoteIpCheck)}',
        );
        await _writeJson(request, 403, <String, dynamic>{'error': 'NETWORK_NOT_ALLOWED'});
        return;
      }
      // تعريف السيرفر للبحث على الشبكة من غير broadcast (الآيفون ما بيبعتش
      // broadcast من غير تصريح خاص من Apple، فبيدوّر بطلب عادي على كل عنوان).
      if (path == '/api/hub/hello' && request.method == 'GET') {
        await _writeJson(request, 200, <String, dynamic>{
          'type': 'LIBHUB',
          'url': 'http://${request.requestedUri.host}:$_port',
          'name': _deviceName,
        });
        return;
      }
      if ((path == '/join' || path == '/join/') && request.method == 'GET') {
        await _serveJoin(request);
        return;
      }
      if (path == '/api/auth/login' && request.method == 'POST') {
        await _handleLogin(request);
        return;
      }
      final auth = _authFor(request);
      if (auth.rejected) {
        await _audit(request, 'rejected_auth', 'unauthorized ${request.method} $path');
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
          await _audit(request, 'rejected_device', 'ping device mismatch ${device.trim()}');
          await _writeJson(request, 403, <String, dynamic>{'error': 'DEVICE_MISMATCH'});
          return;
        }
        if (device.isNotEmpty) _touchDevice(auth, device, name, model, remoteIp);
        await _writeJson(request, 200, <String, dynamic>{
          'ok': true,
          'hubDeviceId': _deviceId,
          'serverAccount': HubServerAccount.username,
          'serverTime': DateTime.now().toIso8601String(),
          'devices': _devices.length,
          'revision': _revision,
          'stream': true,
          if (auth.session != null) ...await _accessJson(auth),
          if (auth.session != null && licenseTokenProvider?.call() != null)
            'license': licenseTokenProvider!.call(),
          'business': await _businessType(),
        });
        return;
      }
      if (path == '/api/business' && request.method == 'POST') {
        final role = auth.role;
        if (role == null || !role.isGeneralManager) {
          await _writeJson(request, 403, <String, dynamic>{'error': 'FORBIDDEN'});
          return;
        }
        final body = await _readBody(request, maxBytes: 4096);
        String business = '';
        try {
          final decoded = body == null ? null : jsonDecode(body);
          business = decoded is Map ? '${decoded['business'] ?? ''}'.trim() : '';
        } catch (_) {}
        if (business.isEmpty || BusinessTemplate.byId(business).id != business) {
          await _writeJson(request, 400, <String, dynamic>{'error': 'INVALID_BUSINESS'});
          return;
        }
        await _settingsRepository.setValue(kBusinessTypeSetting, business);
        _notify();
        await _writeJson(request, 200, <String, dynamic>{'ok': true, 'business': business});
        return;
      }
      if (path == '/api/print/info' && request.method == 'GET') {
        final width = await printerPaperWidth?.call();
        await _writeJson(request, 200, <String, dynamic>{
          'ok': true,
          'available': printHandler != null,
          'paperWidthMm': width ?? 80,
        });
        return;
      }
      if (path == '/api/print/raw' && request.method == 'POST') {
        final handler = rawPrintHandler;
        if (handler == null) {
          await _writeJson(request, 503, <String, dynamic>{'error': 'NO_SERVER_PRINTER'});
          return;
        }
        final body = await _readBody(request, maxBytes: 512 * 1024);
        if (body == null) {
          await _writeJson(request, 413, <String, dynamic>{'error': 'PAYLOAD_TOO_LARGE'});
          return;
        }
        List<int> bytes;
        try {
          final decoded = jsonDecode(body);
          final data = decoded is Map ? decoded['data'] : null;
          if (data is! String || data.isEmpty) {
            await _writeJson(request, 400, <String, dynamic>{'error': 'INVALID_DATA'});
            return;
          }
          bytes = base64Decode(data);
        } catch (_) {
          await _writeJson(request, 400, <String, dynamic>{'error': 'INVALID_JSON'});
          return;
        }
        final error = await handler(bytes);
        await _writeJson(request, error == null ? 200 : 502, <String, dynamic>{
          'ok': error == null,
          if (error != null) 'error': error,
        });
        return;
      }
      if (path == '/api/print/receipt' && request.method == 'POST') {
        final handler = printHandler;
        if (handler == null) {
          await _writeJson(request, 503, <String, dynamic>{'error': 'NO_SERVER_PRINTER'});
          return;
        }
        final body = await _readBody(request, maxBytes: 256 * 1024);
        if (body == null) {
          await _writeJson(request, 413, <String, dynamic>{'error': 'PAYLOAD_TOO_LARGE'});
          return;
        }
        List<ReceiptLine> lines;
        String? station;
        try {
          final decoded = jsonDecode(body);
          final raw = decoded is Map ? decoded['lines'] : null;
          if (raw is! List || raw.isEmpty || raw.length > maxPrintLines) {
            await _writeJson(request, 400, <String, dynamic>{'error': 'INVALID_LINES'});
            return;
          }
          lines = raw.map(ReceiptLine.fromJson).whereType<ReceiptLine>().toList();
          final rawStation = decoded['station'];
          if (rawStation != null) {
            if (rawStation is! String || !PrinterService.isValidStation(rawStation)) {
              await _writeJson(request, 400, <String, dynamic>{'error': 'INVALID_STATION'});
              return;
            }
            station = rawStation;
          }
        } catch (_) {
          await _writeJson(request, 400, <String, dynamic>{'error': 'INVALID_JSON'});
          return;
        }
        final stationHandler = stationPrintHandler;
        final error = (station != null && stationHandler != null)
            ? await stationHandler(station, lines)
            : await handler(lines);
        await _writeJson(request, error == null ? 200 : 502, <String, dynamic>{
          'ok': error == null,
          if (error != null) 'error': error,
        });
        return;
      }
      if (path == '/api/sync/devices' && request.method == 'GET') {
        final device = request.uri.queryParameters['device'] ?? '';
        final name = request.uri.queryParameters['name'] ?? '';
        final model = request.uri.queryParameters['model'] ?? '';
        if (!_deviceAllowed(auth, device)) {
          await _audit(request, 'rejected_device', 'devices device mismatch ${device.trim()}');
          await _writeJson(request, 403, <String, dynamic>{'error': 'DEVICE_MISMATCH'});
          return;
        }
        if (device.isNotEmpty) _touchDevice(auth, device, name, model, remoteIp);
        await _writeJson(request, 200, <String, dynamic>{
          'hubDeviceId': _deviceId,
          'devices': devices,
          'serverTime': DateTime.now().toIso8601String(),
        });
        return;
      }
      if (path == '/api/sync/devices/revoke' && request.method == 'POST') {
        if (!(auth.isMaster || (auth.role?.isGeneralManager ?? false))) {
          await _audit(request, 'rejected_forbidden', 'revoke forbidden');
          await _writeJson(request, 403, <String, dynamic>{'error': 'FORBIDDEN'});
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
        final deviceHint = request.headers.value('x-device-id') ??
            request.uri.queryParameters['device'] ??
            '';
        final limiterKey = 'push:${deviceHint.isEmpty ? remoteIp : deviceHint}';
        final limit = pushLimiter.check(limiterKey);
        if (!limit.allowed) {
          await _audit(request, 'rate_limited', 'push limit $limiterKey');
          await _writeJson(request, 429, <String, dynamic>{
            'error': 'RATE_LIMITED',
            'retryAfter': limit.retryAfterSeconds,
          });
          return;
        }
        if (request.contentLength > SyncLimits.maxPayloadBytes) {
          await _audit(request, 'rejected_payload', 'push too large ${request.contentLength}');
          await _writeJson(request, 413, <String, dynamic>{'error': 'PAYLOAD_TOO_LARGE'});
          return;
        }
        final body = await _readBody(request);
        if (body == null) {
          await _audit(request, 'rejected_payload', 'push too large (chunked)');
          await _writeJson(request, 413, <String, dynamic>{'error': 'PAYLOAD_TOO_LARGE'});
          return;
        }
        dynamic decoded;
        try {
          decoded = jsonDecode(body);
        } catch (_) {
          await _audit(request, 'rejected_json', 'push invalid json');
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
          await _audit(request, 'rejected_device', 'push device mismatch $device');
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
          await _audit(request, 'rejected_payload', 'push rows ${changes.length}');
          await _writeJson(request, 413, <String, dynamic>{'error': 'TOO_MANY_ROWS'});
          return;
        }
        final stats = await applyPushChanges(
          changes,
          deviceId: device,
          deviceName: deviceName,
          role: auth.role,
          branchId: auth.session?.branchId,
          allowedScreens: await _allowedScreensFor(auth),
        );
        if (stats.rejected > 0) {
          await _audit(
            request,
            'push_rejected',
            'device ${SyncValidator.sanitizeText(device)} reasons ${stats.rejectedReasons}',
          );
        }
        final touched = _touchDevice(auth, device, deviceName, '', remoteIp);
        touched['lastPushAt'] = DateTime.now().toIso8601String();
        touched['pushedRows'] = (touched['pushedRows'] as int? ?? 0) + stats.applied;
        _notify();
        await _writeJson(request, 200, <String, dynamic>{
          'ok': true,
          'stats': stats.toJson(),
          'serverTime': DateTime.now().toIso8601String(),
          'revision': _revision,
        });
        return;
      }
      if (path == '/api/sync/pull' && request.method == 'GET') {
        final device = request.uri.queryParameters['device'] ?? '';
        final name = request.uri.queryParameters['name'] ?? '';
        final model = request.uri.queryParameters['model'] ?? '';
        final limit = pullLimiter.check('pull:${device.isEmpty ? remoteIp : device}');
        if (!limit.allowed) {
          await _writeJson(request, 429, <String, dynamic>{
            'error': 'RATE_LIMITED',
            'retryAfter': limit.retryAfterSeconds,
          });
          return;
        }
        if (!_deviceAllowed(auth, device)) {
          await _audit(request, 'rejected_device', 'pull device mismatch $device');
          await _writeJson(request, 403, <String, dynamic>{'error': 'DEVICE_MISMATCH'});
          return;
        }
        final sinceRaw = request.uri.queryParameters['since'] ?? '';
        final parsed = DateTime.tryParse(sinceRaw);
        final now = DateTime.now();
        final since = (parsed == null || parsed.isAfter(now))
            ? DateTime.fromMillisecondsSinceEpoch(0)
            : parsed;
        final changes = await collectChangesSince(
          since,
          role: auth.role,
          allowedScreens: await _allowedScreensFor(auth),
        );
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

  /// صفحة الربط اللي بيفتحها كود QR من كاميرا الموبايل:
  /// GET /join?pin=<pin> — عنوان السيرفر والـ PIN وزرار «افتح التطبيق».
  Future<void> _serveJoin(HttpRequest request) async {
    final pin = (request.uri.queryParameters['pin'] ?? '').trim();
    final address = 'http://${_ip ?? '127.0.0.1'}:$_port';
    var storeName = '';
    try {
      storeName = await _settingsRepository.getString('app_name', fallback: '');
    } catch (_) {}
    final pinValid = pin.isNotEmpty && (_token.isEmpty || pin == _token);
    final html = buildHubJoinHtml(
      hubUrl: address,
      pin: pin,
      deviceName: _deviceName,
      storeName: storeName,
      pinValid: pinValid,
    );
    request.response.statusCode = 200;
    request.response.headers.contentType = ContentType('text', 'html', charset: 'utf-8');
    request.response.headers.set('Cache-Control', 'no-store');
    request.response.write(html);
    await request.response.close();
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

  Future<void> _handleStream(HttpRequest request, _HubAuth auth, String remoteIp) async {
    final device = request.uri.queryParameters['device'] ?? '';
    final name = request.uri.queryParameters['name'] ?? '';
    final model = request.uri.queryParameters['model'] ?? '';
    if (!_deviceAllowed(auth, device)) {
      await _audit(request, 'rejected_device', 'stream device mismatch $device');
      await _writeJson(request, 403, <String, dynamic>{'error': 'DEVICE_MISMATCH'});
      return;
    }
    if (device.isEmpty) {
      await _writeJson(request, 400, <String, dynamic>{'error': 'DEVICE_ID_REQUIRED'});
      return;
    }
    final limit = streamLimiter.check('stream:$device');
    if (!limit.allowed) {
      await _writeJson(request, 429, <String, dynamic>{
        'error': 'RATE_LIMITED',
        'retryAfter': limit.retryAfterSeconds,
      });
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
    final client = SyncStreamClient(
      socket: socket,
      deviceId: device,
      role: auth.role,
      connectedAt: DateTime.now(),
    );
    _streams.add(client);
    _touchDevice(auth, device, name, model, remoteIp)['lastStreamAt'] =
        DateTime.now().toIso8601String();
    _notify();
    socket.add(jsonEncode(<String, dynamic>{
      'type': 'hello',
      'deviceId': _deviceId,
      'serverAccount': HubServerAccount.username,
      'revision': _revision,
      'role': auth.role?.value ?? 'master',
      'serverTime': DateTime.now().toIso8601String(),
    }));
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
      onDone: () => _dropStream(client),
      onError: (_) => _dropStream(client),
      cancelOnError: true,
    );
  }

  void _dropStream(SyncStreamClient client) {
    if (_streams.remove(client)) {
      try {
        unawaited(client.socket.close());
      } catch (_) {}
      _notify();
    }
  }

  void _pingStreams() {
    for (final client in _streams.toList()) {
      try {
        client.socket.add(jsonEncode(<String, dynamic>{
          'type': 'ping',
          'serverTime': DateTime.now().toIso8601String(),
          'revision': _revision,
        }));
      } catch (_) {
        _dropStream(client);
      }
    }
  }

  void _broadcastChange(String table, Object? id) {
    _revision++;
    final payload = <String, dynamic>{
      'type': 'change',
      'table': table,
      'id': id,
      'revision': _revision,
      'serverTime': DateTime.now().toIso8601String(),
    };
    if (!_changes.isClosed) _changes.add(payload);
    final text = jsonEncode(payload);
    for (final client in _streams.toList()) {
      try {
        client.socket.add(text);
      } catch (_) {
        _dropStream(client);
      }
    }
    _notify();
  }

  Future<void> _audit(HttpRequest request, String action, String summary) async {
    try {
      final remote = request.connectionInfo?.remoteAddress.address ?? '';
      final text = SyncValidator.sanitizeText('$remote $summary');
      await _appDatabase.db.insert('audit_logs', <String, Object?>{
        'entity': 'lan_sync',
        'entity_id': request.uri.path,
        'action': action,
        'summary': text.length > 400 ? text.substring(0, 400) : text,
        'created_at': DateTime.now().toIso8601String(),
      });
    } catch (_) {}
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
      user: session?.username ?? HubServerAccount.username,
      displayName: session?.fullName ?? HubServerAccount.displayName,
      role: session?.role.value ?? HubServerAccount.marker,
      ip: ip,
    );
  }

  Future<void> _handleAttendanceCheckin(
    HttpRequest request,
    _HubAuth auth,
    String remoteIp,
  ) async {
    final body = await _readBody(request);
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
      final last = await repo.lastTodayFor(
        userId: userId,
        username: username,
        userName: userName,
        now: now,
      );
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
      _broadcastChange('attendance', id);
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
    String remoteAddress = '',
    bool? fromServerDevice,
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
    final role = UserRole.fromString(row['role'] as String?);
    final onServerDevice = fromServerDevice ??
        HubAccessPolicy.isFromServerDevice(
          remoteAddress: remoteAddress.isNotEmpty ? remoteAddress : ip,
          requestDeviceId: deviceId,
          serverDeviceId: _deviceId,
          serverDeviceIdKnown: _deviceId.isNotEmpty,
        );
    final hash = (row['password_hash'] as String?) ?? '';
    final salt = (row['password_salt'] as String?) ?? '';
    if (hash.isEmpty || !PasswordHasher.verify(password, salt, hash)) return null;
    // حسابات المدير (غير حساب السيرفر) تتقيد بجهاز واحد غير جهاز السيرفر:
    // أول دخول من جهاز يربط الجهاز، وأي جهاز تاني بيترفض.
    var managerDeviceAllowed = false;
    if (HubAccessPolicy.isManagerRole(role) &&
        !onServerDevice &&
        !HubServerAccount.isReservedUsername(trimmed)) {
      final decision = await ManagerDeviceBindingStore(_settingsRepository).checkAndBind(
        username: trimmed,
        deviceId: deviceId,
        deviceName: deviceName,
        now: now,
      );
      if (!decision.allowed) {
        throw HubLoginRejected(decision.code);
      }
      managerDeviceAllowed = true;
    }
    final verdict = HubAccessPolicy.decideForUser(
      username: trimmed,
      role: role,
      fromServerDevice: onServerDevice,
      managerDeviceAllowed: managerDeviceAllowed,
    );
    if (verdict != HubLoginVerdict.allowed) {
      throw HubLoginRejected(HubAccessPolicy.errorCode(verdict));
    }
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
    final remoteIp = request.connectionInfo?.remoteAddress.address ?? '';
    final limit = loginLimiter.check('login:$remoteIp');
    if (!limit.allowed) {
      await _audit(request, 'rate_limited', 'login limit $remoteIp');
      await _writeJson(request, 429, <String, dynamic>{
        'error': 'RATE_LIMITED',
        'retryAfter': limit.retryAfterSeconds,
      });
      return;
    }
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
        ip: remoteIp,
        remoteAddress: remoteIp,
      );
      if (session == null) {
        await _audit(request, 'login_failed', 'bad credentials ${SyncValidator.sanitizeText(username)}');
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
        'isServerAccount': HubServerAccount.isReservedUsername(session.username),
        'expiresAt': session.expiresAt.toIso8601String(),
        ...await _accessJson(_HubAuth.session(session)),
        'idSlot': await idSlotFor(session.deviceId),
        'business': await _businessType(),
        if (licenseTokenProvider?.call() != null) 'license': licenseTokenProvider!.call(),
      });
    } on HubLoginRejected catch (e) {
      await _audit(
        request,
        'login_blocked',
        '${e.code} for ${SyncValidator.sanitizeText(username)} from $remoteIp',
      );
      await _writeJson(request, 403, <String, dynamic>{'error': e.code});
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
        'isServer': deviceId == _deviceId,
        'firstSeen': now,
        'lastSeen': now,
        'joinedAt': now,
        'leftAt': '',
        'lastLoginAt': '',
        'lastPushAt': '',
        'lastPullAt': '',
        'lastStreamAt': '',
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
    if (trimmed == _deviceId) return 0;
    _devices.remove(trimmed);
    final revoked = _sessions.revokeForDevice(trimmed);
    for (final client in _streams.toList()) {
      if (client.deviceId != trimmed) continue;
      try {
        client.socket.add(jsonEncode(<String, dynamic>{
          'type': 'revoked',
          'serverTime': DateTime.now().toIso8601String(),
        }));
        unawaited(client.socket.close(WebSocketStatus.policyViolation, 'revoked'));
      } catch (_) {}
      _dropStream(client);
    }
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
    int? branchId,
    Set<String>? allowedScreens,
  }) async {
    final stats = LanSyncPushStats();
    final db = _appDatabase.db;
    final serverAccountId = await HubServerAccount.idOf(_appDatabase);
    final forceBranch = (role != null && role.isBranchBound) ? branchId : null;
    for (final raw in changes) {
      final validation = SyncValidator.validateChange(raw, forceBranchId: forceBranch);
      if (!validation.ok) {
        stats.rejected++;
        final code = validation.error ?? 'INVALID';
        stats.rejectedReasons[code] = (stats.rejectedReasons[code] ?? 0) + 1;
        continue;
      }
      final table = (raw as Map)['table'].toString();
      final row = validation.row!;
      if (role != null &&
          !HubPermissions.canWriteTable(role, table, allowedScreens: allowedScreens)) {
        stats.rejected++;
        stats.rejectedReasons['FORBIDDEN_TABLE'] =
            (stats.rejectedReasons['FORBIDDEN_TABLE'] ?? 0) + 1;
        continue;
      }
      if (table == 'users' && HubServerAccount.isServerRow(row)) {
        stats.rejected++;
        stats.rejectedReasons['PROTECTED_ACCOUNT'] =
            (stats.rejectedReasons['PROTECTED_ACCOUNT'] ?? 0) + 1;
        continue;
      }
      if (table == 'users' && serverAccountId != null && row['id'] == serverAccountId) {
        stats.rejected++;
        stats.rejectedReasons['PROTECTED_ACCOUNT'] =
            (stats.rejectedReasons['PROTECTED_ACCOUNT'] ?? 0) + 1;
        continue;
      }
      final id = row['id'];
      final incomingUpdated = LanSyncMerge.updatedAtOf(row) ??
          DateTime.tryParse('${row['created_at'] ?? ''}');
      if (incomingUpdated == null) {
        stats.rejected++;
        stats.rejectedReasons['MISSING_UPDATED_AT'] =
            (stats.rejectedReasons['MISSING_UPDATED_AT'] ?? 0) + 1;
        continue;
      }
      try {
        final existing =
            await db.query(table, where: 'id = ?', whereArgs: <Object?>[id], limit: 1);
        final localUpdated = existing.isEmpty
            ? null
            : (LanSyncMerge.updatedAtOf(Map<String, dynamic>.from(existing.first)) ??
                DateTime.tryParse('${existing.first['created_at'] ?? ''}'));
        final apply = LanSyncMerge.shouldApplyIncoming(
          localUpdatedAt: localUpdated,
          incomingUpdatedAt: incomingUpdated,
          preferIncomingOnTie: false,
        );
        final isConflict = localUpdated != null && !incomingUpdated.isAfter(localUpdated);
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
        _broadcastChange(table, id);
      } catch (_) {
        stats.rejected++;
        stats.rejectedReasons['DB_WRITE_FAILED'] =
            (stats.rejectedReasons['DB_WRITE_FAILED'] ?? 0) + 1;
      }
    }
    return stats;
  }

  static const String kIdSlotsKey = 'hub_id_slots_v1';

  /// نوع نشاط المحل المحفوظ على السيرفر (المصدر الواحد لكل الأجهزة).
  Future<String> _businessType() =>
      _settingsRepository.getString(kBusinessTypeSetting, fallback: '');

  /// خانة أرقام الصفوف لكل جهاز (انظر IdRanges). السيرفر نفسه خانته 0،
  /// وكل جهاز جديد بياخد الخانة اللي بعدها وبتفضل ثابتة له.
  Future<int> idSlotFor(String deviceId) async {
    final id = deviceId.trim();
    if (id.isEmpty || id == _deviceId) return 0;
    final raw = await _settingsRepository.getString(kIdSlotsKey, fallback: '');
    var slots = <String, int>{};
    try {
      final decoded = raw.isEmpty ? null : jsonDecode(raw);
      if (decoded is Map) {
        slots = <String, int>{
          for (final entry in decoded.entries)
            if (entry.value is int) '${entry.key}': entry.value as int,
        };
      }
    } catch (_) {}
    final existing = slots[id];
    if (existing != null && existing > 0) return existing;
    var next = 1;
    for (final value in slots.values) {
      if (value >= next) next = value + 1;
    }
    if (next > IdRanges.maxSlot) return 0;
    slots[id] = next;
    await _settingsRepository.setValue(kIdSlotsKey, jsonEncode(slots));
    return next;
  }

  /// الشاشات اللي المدير حددها لصاحب الجلسة (من جدول المستخدمين مباشرة،
  /// عشان أي تعديل من المدير يتطبق فوراً من غير ما الموظف يسجّل دخول تاني).
  Future<Set<String>?> _allowedScreensFor(_HubAuth auth) async {
    final userId = auth.session?.userId;
    if (userId == null) return null;
    try {
      final rows = await _appDatabase.db.query(
        'users',
        columns: <String>['allowed_screens'],
        where: 'id = ?',
        whereArgs: <Object?>[userId],
        limit: 1,
      );
      if (rows.isEmpty) return null;
      return decodeAllowedScreens(rows.first['allowed_screens']);
    } catch (_) {
      return null;
    }
  }

  /// بيانات صلاحيات صاحب الجلسة اللي بترجع للجهاز مع الدخول والنبضة.
  Future<Map<String, dynamic>> _accessJson(_HubAuth auth) async {
    final screens = await _allowedScreensFor(auth);
    final list = screens == null ? null : (screens.toList()..sort());
    return <String, dynamic>{
      'customScreens': list != null,
      'allowedScreens': list,
    };
  }

  Future<List<Map<String, dynamic>>> collectChangesSince(
    DateTime since, {
    UserRole? role,
    Set<String>? allowedScreens,
  }) async {
    final db = _appDatabase.db;
    final iso = since.toIso8601String();
    final changes = <Map<String, dynamic>>[];
    final tables = role == null
        ? SyncTables.entities
        : HubPermissions.readableTables(role, allowedScreens: allowedScreens);
    // طابور العيادة محتاج أسماء الأطباء بس (عشان الاستقبال يختار الطبيب)، من غير
    // باقي بيانات المستخدمين.
    final doctorsOnly = role != null &&
        !tables.contains('users') &&
        effectivePermissions(role, allowedScreens).contains(AppPermission.clinicQueue);
    if (doctorsOnly) {
      try {
        final rows = await db.query(
          'users',
          columns: HubPermissions.doctorDirectoryColumns,
          where: "role = 'doctor' AND updated_at > ?",
          whereArgs: <Object?>[iso],
        );
        for (final row in rows) {
          changes.add(<String, dynamic>{'table': 'users', 'row': Map<String, dynamic>.from(row)});
        }
      } catch (_) {}
    }
    for (final table in tables) {
      try {
        final spec = SyncValidator.specFor(table);
        final column =
            spec == null ? 'updated_at' : (spec.hasUpdatedAt ? 'updated_at' : 'created_at');
        final rows = await db.query(table, where: '$column > ?', whereArgs: <Object?>[iso]);
        for (final row in rows) {
          final copy = Map<String, dynamic>.from(row);
          if (table == 'users') {
            copy.remove('password_hash');
            copy.remove('password_salt');
          }
          changes.add(<String, dynamic>{'table': table, 'row': copy});
        }
      } catch (_) {}
    }
    return changes;
  }

  Future<void> _writeJson(
    HttpRequest request,
    int status,
    Map<String, dynamic> body,
  ) async {
    request.response.statusCode = status;
    request.response.headers.contentType =
        ContentType('application', 'json', charset: 'utf-8');
    request.response.headers.set('Cache-Control', 'no-store');
    request.response.headers.set('X-Content-Type-Options', 'nosniff');
    request.response.write(jsonEncode(body));
    await request.response.close();
  }
}

/// خطأ رفض الدخول بسبب سياسة جهاز السيرفر (يُعاد كرمز HTTP 403).
class HubLoginRejected implements Exception {
  const HubLoginRejected(this.code);

  final String code;

  @override
  String toString() => code;
}

/// اتصال بث لحظي مفتوح (WebSocket) لجهاز واحد.
class SyncStreamClient {
  SyncStreamClient({
    required this.socket,
    required this.deviceId,
    required this.role,
    required this.connectedAt,
  });

  final WebSocket socket;
  final String deviceId;
  final UserRole? role;
  final DateTime connectedAt;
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
