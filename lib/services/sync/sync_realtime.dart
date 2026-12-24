import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../state/app_events.dart';
import 'hub_client_mode.dart';

enum SyncLinkState { idle, connecting, live, reconnecting, offline, revoked }

/// مزامنة لحظية مع مركز البيانات:
/// - اتصال WebSocket دائم على `/api/sync/stream` يستقبل إشعار كل تغيير فوراً.
/// - عند أي إشعار: سحب فوري للفروقات ودمجها ثم إبلاغ الواجهات.
/// - عند أي تغيير محلي: دفع فوري للتغييرات المنتظرة.
/// - إعادة اتصال تلقائي بتراجع تصاعدي، ومزامنة كاملة دورية كشبكة أمان.
class SyncRealtime {
  SyncRealtime({
    required HubClientService service,
    this.reconcileInterval = const Duration(seconds: 45),
    this.changeDebounce = const Duration(milliseconds: 250),
    this.pushDebounce = const Duration(milliseconds: 400),
  }) : _service = service;

  final HubClientService _service;
  final Duration reconcileInterval;
  final Duration changeDebounce;
  final Duration pushDebounce;

  final ValueNotifier<SyncLinkState> state =
      ValueNotifier<SyncLinkState>(SyncLinkState.idle);
  final ValueNotifier<DateTime?> lastSyncAt = ValueNotifier<DateTime?>(null);
  final ValueNotifier<String?> lastError = ValueNotifier<String?>(null);

  WebSocket? _socket;
  StreamSubscription<dynamic>? _socketSub;
  Timer? _reconnectTimer;
  Timer? _reconcileTimer;
  Timer? _changeTimer;
  Timer? _pushTimer;
  int _backoffSeconds = 1;
  bool _started = false;
  bool _pulling = false;
  bool _syncing = false;
  bool _localListenerAttached = false;
  String _deviceId = '';
  String _deviceName = '';

  bool get isLive => state.value == SyncLinkState.live;

  Future<void> start({required String deviceId, required String deviceName}) async {
    _deviceId = deviceId;
    _deviceName = deviceName;
    _started = true;
    _attachLocalListener();
    await _connect();
    _reconcileTimer?.cancel();
    _reconcileTimer = Timer.periodic(reconcileInterval, (_) {
      unawaited(syncNow());
    });
  }

  /// عند رجوع التطبيق للمقدمة: إعادة الاتصال ومزامنة فورية.
  void onAppResumed() {
    if (!_started) return;
    if (_socket == null) {
      _backoffSeconds = 1;
      unawaited(_connect());
    } else {
      unawaited(syncNow());
    }
  }

  void stop() {
    _started = false;
    _reconnectTimer?.cancel();
    _reconcileTimer?.cancel();
    _changeTimer?.cancel();
    _pushTimer?.cancel();
    _detachLocalListener();
    _closeSocket();
    state.value = SyncLinkState.idle;
  }

  void dispose() {
    stop();
    state.dispose();
    lastSyncAt.dispose();
    lastError.dispose();
  }

  Future<void> syncNow() async {
    if (_syncing) return;
    _syncing = true;
    try {
      final result =
          await _service.syncNow(deviceId: _deviceId, deviceName: _deviceName);
      if (result.ok) {
        lastSyncAt.value = result.serverTime ?? DateTime.now();
        lastError.value = null;
        if (result.applied > 0) _notifyUi();
      } else {
        final error = result.error ?? 'SYNC_FAILED';
        lastError.value = error;
        if (error == 'HUB_AUTH_REQUIRED' || error == 'HUB_DEVICE_MISMATCH') {
          state.value = SyncLinkState.revoked;
          _closeSocket();
        }
      }
    } finally {
      _syncing = false;
    }
  }

  Future<void> _connect() async {
    if (!_started) return;
    final config = await _service.loadConfig();
    if (!config.isClient || !config.isConfigured) {
      state.value = SyncLinkState.idle;
      return;
    }
    _closeSocket();
    state.value = _backoffSeconds > 1
        ? SyncLinkState.reconnecting
        : SyncLinkState.connecting;
    final base = Uri.tryParse(config.hubUrl.trim().replaceAll(RegExp(r'/+$'), ''));
    if (base == null || base.host.isEmpty) {
      state.value = SyncLinkState.offline;
      lastError.value = 'HUB_URL_INVALID';
      _scheduleReconnect();
      return;
    }
    final scheme = base.scheme == 'https' ? 'wss' : 'ws';
    final uri = base.replace(
      scheme: scheme,
      path: '${base.path.replaceAll(RegExp(r'/+$'), '')}/api/sync/stream',
      queryParameters: <String, String>{
        'device': _deviceId,
        'name': _deviceName,
      },
    );
    try {
      final socket = await WebSocket.connect(
        uri.toString(),
        headers: <String, dynamic>{
          HttpHeaders.authorizationHeader: 'Bearer ${config.token}',
        },
      ).timeout(const Duration(seconds: 10));
      _socket = socket;
      _backoffSeconds = 1;
      state.value = SyncLinkState.live;
      lastError.value = null;
      _socketSub = socket.listen(
        _onMessage,
        onDone: _onSocketClosed,
        onError: (_) => _onSocketClosed(),
        cancelOnError: true,
      );
      unawaited(syncNow());
    } catch (_) {
      state.value = SyncLinkState.offline;
      lastError.value = 'HUB_UNREACHABLE';
      _scheduleReconnect();
    }
  }

  void _onMessage(dynamic raw) {
    if (raw is! String) return;
    dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return;
    }
    if (decoded is! Map) return;
    final type = '${decoded['type'] ?? ''}';
    if (type == 'revoked') {
      state.value = SyncLinkState.revoked;
      lastError.value = 'HUB_DEVICE_REVOKED';
      _closeSocket();
      return;
    }
    if (type == 'change' || type == 'hello') {
      _schedulePull();
    }
  }

  void _schedulePull() {
    _changeTimer?.cancel();
    _changeTimer = Timer(changeDebounce, () {
      if (_pulling) return;
      _pulling = true;
      unawaited(syncNow().whenComplete(() {
        _pulling = false;
      }));
    });
  }

  void _onSocketClosed() {
    _socket = null;
    _socketSub = null;
    if (!_started) return;
    if (state.value == SyncLinkState.revoked) return;
    state.value = SyncLinkState.reconnecting;
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (!_started) return;
    _reconnectTimer?.cancel();
    final delay = Duration(seconds: _backoffSeconds);
    _backoffSeconds = _backoffSeconds >= 30 ? 30 : _backoffSeconds * 2;
    _reconnectTimer = Timer(delay, () {
      unawaited(_connect());
    });
  }

  void _closeSocket() {
    _socketSub?.cancel();
    _socketSub = null;
    final socket = _socket;
    _socket = null;
    if (socket != null) {
      try {
        socket.close();
      } catch (_) {}
    }
  }

  void _attachLocalListener() {
    if (_localListenerAttached) return;
    _localListenerAttached = true;
    AppEvents.instance.addListener(_onLocalChange);
  }

  void _detachLocalListener() {
    if (!_localListenerAttached) return;
    AppEvents.instance.removeListener(_onLocalChange);
    _localListenerAttached = false;
  }

  void _onLocalChange() {
    _pushTimer?.cancel();
    _pushTimer = Timer(pushDebounce, () {
      unawaited(syncNow());
    });
  }

  void _notifyUi() {
    AppEvents.instance.notifyDataChanged('sync');
  }
}

/// مفتاح النص المناسب لحالة البث للعرض في الإعدادات.
String syncStateKey(SyncLinkState value) {
  switch (value) {
    case SyncLinkState.idle:
      return 'sync_state_idle';
    case SyncLinkState.connecting:
      return 'sync_state_connecting';
    case SyncLinkState.live:
      return 'sync_state_live';
    case SyncLinkState.reconnecting:
      return 'sync_state_reconnecting';
    case SyncLinkState.offline:
      return 'sync_state_offline';
    case SyncLinkState.revoked:
      return 'sync_state_revoked';
  }
}

/// يحوّل نتيجة مزامنة إلى مفتاح نص للعرض.
String syncErrorKey(String? error) {
  switch ((error ?? '').trim()) {
    case '':
      return '';
    case 'HUB_NOT_CONFIGURED':
      return 'sync_err_not_configured';
    case 'HUB_URL_INVALID':
      return 'sync_err_bad_url';
    case 'HUB_UNREACHABLE':
      return 'sync_err_unreachable';
    case 'HUB_AUTH_REQUIRED':
    case 'PUSH_401':
    case 'PULL_401':
      return 'sync_err_auth';
    case 'HUB_DEVICE_MISMATCH':
    case 'PUSH_403':
    case 'PULL_403':
      return 'sync_err_device';
    case 'HUB_DEVICE_REVOKED':
      return 'sync_err_revoked';
    default:
      return 'sync_err_generic';
  }
}
