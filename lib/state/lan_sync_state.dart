import 'dart:math';

import 'package:flutter/foundation.dart';

import '../data/database/app_database.dart';
import '../data/repositories/settings_repository.dart';
import '../services/sync/device_identity.dart';
import '../services/sync/lan_sync_client.dart';
import '../services/sync/lan_sync_hub.dart';
import '../l10n/ui_strings.dart';

class LanSyncState extends ChangeNotifier {
  LanSyncState({required this.hub, required this.settingsRepository, required AppDatabase appDatabase})
      : _appDatabase = appDatabase;

  final LanSyncHub hub;
  final SettingsRepository settingsRepository;
  final AppDatabase _appDatabase;

  static const String kEnabled = 'lan_sync_enabled';
  static const String kHubEnabled = 'lan_sync_hub_enabled';
  static const String kPort = 'lan_sync_port';
  static const String kToken = 'lan_sync_token';
  static const String kHubUrl = 'lan_sync_hub_url';
  static const String kLastSync = LanSyncClient.kLastSyncKey;
  static const String kDeviceName = 'lan_sync_device_name';

  bool enabled = false;
  bool hubEnabled = false;
  int port = 8090;
  String token = '';
  String hubUrl = '';
  String deviceId = '';
  String deviceName = '';
  String deviceModel = '';
  DateTime? lastSyncAt;
  String? error;
  bool busy = false;
  List<Map<String, dynamic>> devices = <Map<String, dynamic>>[];

  bool get hubRunning => hub.isRunning;
  String? get hubIp => hub.ip;
  String? get hubAddress {
    if (!hub.isRunning || hub.ip == null) return null;
    return 'http://${hub.ip}:${hub.port}';
  }

  String? get hubUrlWithToken {
    final address = hubAddress;
    if (address == null) return null;
    return token.isEmpty ? address : '$address?k=$token';
  }

  /// [autoStart] = false في تطبيق SaaS: المركز بيشتغل من تطبيق «سيرفر الشبكة» بس.
  Future<void> load({bool autoStart = true}) async {
    enabled = await settingsRepository.getBool(kEnabled, fallback: false);
    hubEnabled = await settingsRepository.getBool(kHubEnabled, fallback: false);
    final savedPort = await settingsRepository.getInt(kPort, fallback: 8090);
    port = savedPort <= 0 || savedPort > 65535 ? 8090 : savedPort;
    token = await settingsRepository.getString(kToken, fallback: '');
    if (token.isEmpty) {
      token = _generateToken();
      await settingsRepository.setValue(kToken, token);
    }
    hubUrl = await settingsRepository.getString(kHubUrl, fallback: '');
    deviceId = await hub.ensureDeviceId();
    deviceName = await settingsRepository.getString(
      kDeviceName,
      fallback: tr('device_short', <String, Object>{'id': deviceId.length >= 4 ? deviceId.substring(0, 4) : deviceId}),
    );
    final savedModel = await settingsRepository.getString(DeviceIdentity.modelKey, fallback: '');
    deviceModel = savedModel.trim().isEmpty ? DeviceIdentity.describeCurrent() : savedModel.trim();
    if (savedModel.trim().isEmpty) {
      await settingsRepository.setValue(DeviceIdentity.modelKey, deviceModel);
    }
    lastSyncAt = DateTime.tryParse(await settingsRepository.getString(kLastSync, fallback: ''));
    hub.updates.listen((_) {
      devices = hub.devices;
      notifyListeners();
    });
    if (autoStart && enabled && hubEnabled) {
      await hub.start(port: port, token: token);
    }
    devices = hub.devices;
    notifyListeners();
  }

  Future<bool> saveConfig({
    required bool enabled,
    required bool hubEnabled,
    required int port,
    required String token,
    required String hubUrl,
    String? deviceName,
  }) async {
    final safePort = port <= 0 || port > 65535 ? 8090 : port;
    final safeToken = token.trim().isEmpty ? _generateToken() : token.trim();
    this.enabled = enabled;
    this.hubEnabled = hubEnabled;
    this.port = safePort;
    this.token = safeToken;
    this.hubUrl = hubUrl.trim();
    error = null;
    await settingsRepository.setValues(<String, String>{
      kEnabled: enabled ? '1' : '0',
      kHubEnabled: hubEnabled ? '1' : '0',
      kPort: '$safePort',
      kToken: safeToken,
      kHubUrl: this.hubUrl,
      if (deviceName != null && deviceName.trim().isNotEmpty) kDeviceName: deviceName.trim(),
    });
    if (deviceName != null && deviceName.trim().isNotEmpty) this.deviceName = deviceName.trim();
    busy = true;
    notifyListeners();
    try {
      if (enabled && hubEnabled) {
        final ok = await hub.start(port: safePort, token: safeToken);
        if (!ok) {
          error = 'START_FAILED';
          this.hubEnabled = false;
          await settingsRepository.setValue(kHubEnabled, '0');
        }
      } else {
        await hub.stop();
      }
    } finally {
      busy = false;
      devices = hub.devices;
      notifyListeners();
    }
    return error == null;
  }

  Future<LanSyncClientResult?> syncNow() async {
    if (!enabled) {
      error = 'SYNC_DISABLED';
      notifyListeners();
      return null;
    }
    final target = hubUrl.trim().isNotEmpty ? hubUrl.trim() : (hubAddress ?? '');
    if (target.isEmpty) {
      error = 'HUB_NOT_CONFIGURED';
      notifyListeners();
      return null;
    }
    busy = true;
    error = null;
    notifyListeners();
    try {
      final result = await LanSyncClient.sync(
        hubUrl: target,
        token: token,
        deviceId: deviceId,
        deviceName: deviceName,
        appDatabase: _appDatabase,
        settingsRepository: settingsRepository,
      );
      if (result.ok) {
        lastSyncAt = result.serverTime ?? DateTime.now();
      } else {
        error = result.error;
      }
      return result;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> refreshDevices() async {
    devices = hub.devices;
    notifyListeners();
  }

  static String _generateToken() {
    final random = Random.secure();
    final bytes = List<int>.generate(12, (_) => random.nextInt(256));
    final buffer = StringBuffer();
    for (final b in bytes) {
      buffer.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }
}
