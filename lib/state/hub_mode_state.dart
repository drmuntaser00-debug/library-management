import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../data/repositories/settings_repository.dart';
import '../services/sync/hub_client_mode.dart';
import '../services/sync/hub_discovery.dart';
import '../services/sync/hub_login_flow.dart';
import '../services/sync/lan_sync_client.dart';
import 'lan_sync_state.dart';

class HubModeState extends ChangeNotifier {
  HubModeState({
    required HubClientService service,
    required LanSyncState lanSync,
    required SettingsRepository settingsRepository,
  })  : _service = service,
        _lanSync = lanSync,
        _settingsRepository = settingsRepository;

  final HubClientService _service;
  final LanSyncState _lanSync;
  final SettingsRepository _settingsRepository;

  static const String kHostEnabledKey = 'hub_host_mode_enabled';

  HubClientConfig config = const HubClientConfig();
  HubClientSession? lastSession;
  String? error;
  bool busy = false;
  int pendingCount = 0;
  DateTime? lastSyncAt;
  bool _hostRequested = false;
  List<Map<String, dynamic>> hubDevices = <Map<String, dynamic>>[];

  LanSyncState get lanSync => _lanSync;
  bool get hostActive => _lanSync.hubRunning;
  bool get hostRequested => _hostRequested;
  String? get hostAddress => _lanSync.hubAddress;
  String get pin => _lanSync.token;
  bool get clientActive => config.isClient && config.isConfigured;

  Future<void> load() async {
    config = await _service.loadConfig();
    pendingCount = await _service.pendingCount();
    lastSyncAt = await _service.lastSyncAt();
    _hostRequested = await _settingsRepository.getBool(kHostEnabledKey, fallback: false) ||
        _lanSync.hubRunning;
    notifyListeners();
  }

  /// نتيجة آخر بحث (عشان نقول للمستخدم لو صلاحية الشبكة المحلية مقفولة).
  HubDiscoveryResult? lastDiscovery;

  Future<List<String>> discover() async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      final result = await HubDiscovery.discoverDetailed();
      lastDiscovery = result;
      return result.urls;
    } catch (e) {
      error = '$e';
      return const <String>[];
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> enableHost() async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      final ok = await _lanSync.saveConfig(
        enabled: true,
        hubEnabled: true,
        port: _lanSync.port <= 0 || _lanSync.port > 65535 ? 8090 : _lanSync.port,
        token: _lanSync.token,
        hubUrl: _lanSync.hubUrl,
        deviceName: _lanSync.deviceName,
      );
      if (!ok || !_lanSync.hubRunning) {
        error = _lanSync.error ?? 'START_FAILED';
        _hostRequested = false;
      } else {
        _hostRequested = true;
        await _settingsRepository.setValue(kHostEnabledKey, '1');
        final address = _lanSync.hubAddress ?? '';
        await _service.saveConfig(config.copyWith(
          mode: HubDeviceMode.host,
          hubUrl: address.isEmpty ? config.hubUrl : address,
        ));
        config = await _service.loadConfig();
      }
    } catch (e) {
      error = '$e';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> disableHost() async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      await _lanSync.saveConfig(
        enabled: _lanSync.enabled,
        hubEnabled: false,
        port: _lanSync.port <= 0 || _lanSync.port > 65535 ? 8090 : _lanSync.port,
        token: _lanSync.token,
        hubUrl: _lanSync.hubUrl,
      );
      _hostRequested = false;
      await _settingsRepository.setValue(kHostEnabledKey, '0');
      if (config.mode == HubDeviceMode.host) {
        await _service.saveConfig(config.copyWith(mode: HubDeviceMode.standalone));
        config = await _service.loadConfig();
      }
      if (_lanSync.error != null) error = _lanSync.error;
    } catch (e) {
      error = '$e';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<bool> login({
    required String hubUrl,
    required String username,
    required String password,
    String deviceId = '',
    String deviceName = '',
    String deviceModel = '',
    String pin = '',
  }) async {
    busy = true;
    error = null;
    lastSession = null;
    notifyListeners();
    try {
      final url = normalizeHubUrl(hubUrl);
      if (url.isEmpty) {
        error = 'HUB_URL_INVALID';
        return false;
      }
      final session = await _service.login(
        hubUrl: url,
        username: username,
        password: password,
        deviceId: deviceId,
        deviceName: deviceName,
        deviceModel: deviceModel,
        pin: pin,
      );
      lastSession = session;
      config = await _service.loadConfig();
      pendingCount = await _service.pendingCount();
      lastSyncAt = await _service.lastSyncAt();
      return true;
    } on HubAuthException catch (e) {
      error = e.message;
      return false;
    } catch (e) {
      error = '$e';
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<LanSyncClientResult?> syncNow() async {
    if (!clientActive) {
      error = 'HUB_NOT_CONFIGURED';
      notifyListeners();
      return null;
    }
    busy = true;
    error = null;
    notifyListeners();
    try {
      final result = await _service.syncNow(
        deviceId: _lanSync.deviceId,
        deviceName: _lanSync.deviceName,
      );
      if (result.ok) {
        lastSyncAt = result.serverTime ?? DateTime.now();
      } else {
        error = result.error;
      }
      pendingCount = await _service.pendingCount();
      return result;
    } catch (e) {
      error = '$e';
      return LanSyncClientResult()..error = '$e';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<int> revokeDevice(String deviceId) async {
    final revoked = _lanSync.hub.revokeDevice(deviceId);
    hubDevices = _lanSync.hub.devices;
    notifyListeners();
    return revoked;
  }

  Future<String?> heartbeat() async {
    return _service.heartbeat(
      deviceId: _lanSync.deviceId,
      deviceName: _lanSync.deviceName,
      deviceModel: _lanSync.deviceModel,
    );
  }

  Future<void> disconnectClient() async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      await _service.disconnect();
      config = await _service.loadConfig();
      lastSession = null;
      pendingCount = await _service.pendingCount();
    } catch (e) {
      error = '$e';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<List<Map<String, dynamic>>> fetchHubDevices({
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final current = await _service.loadConfig();
    if (!current.isClient || !current.isConfigured) return const <Map<String, dynamic>>[];
    final base = Uri.tryParse(current.hubUrl.trim().replaceAll(RegExp(r'/+$'), ''));
    if (base == null || !base.hasScheme) return const <Map<String, dynamic>>[];
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final prefix = base.path.replaceAll(RegExp(r'/+$'), '');
      final uri = base.replace(path: '$prefix/api/sync/devices');
      final request = await client.getUrl(uri).timeout(timeout);
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${current.token}');
      final response = await request.close().timeout(timeout);
      final body = await utf8.decoder.bind(response).join().timeout(timeout);
      if (response.statusCode != 200) return const <Map<String, dynamic>>[];
      final decoded = jsonDecode(body);
      if (decoded is! Map) return const <Map<String, dynamic>>[];
      final list = decoded['devices'];
      if (list is! List) return const <Map<String, dynamic>>[];
      hubDevices = list
          .whereType<Map>()
          .map((item) => <String, dynamic>{
                for (final entry in item.entries) '${entry.key}': entry.value,
              })
          .toList();
      notifyListeners();
      return hubDevices;
    } catch (_) {
      return const <Map<String, dynamic>>[];
    } finally {
      client.close(force: true);
    }
  }
}
