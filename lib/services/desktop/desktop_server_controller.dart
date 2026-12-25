import '../../data/repositories/settings_repository.dart';
import '../../state/lan_server_state.dart';
import '../../state/lan_sync_state.dart';
import '../lan/lan_addresses.dart';
import '../sync/hub_client_mode.dart';

/// نصوص حالة السيرفر (للتري والشاشة) — دالة نقية قابلة للاختبار.
class DesktopServerStatus {
  DesktopServerStatus._();

  static String tooltip({
    required bool running,
    required int port,
    required int devices,
    required bool english,
  }) {
    if (!running) {
      return english ? 'Server mode is off' : 'وضع السيرفر متوقف';
    }
    if (english) {
      final unit = devices == 1 ? 'device' : 'devices';
      return 'Server running • port $port • $devices $unit';
    }
    final unit = devices == 1 ? 'جهاز' : 'أجهزة';
    return 'السيرفر يعمل • المنفذ $port • $devices $unit';
  }
}

/// متحكم وضع السيرفر المكتبي (ويندوز):
/// - يشغّل معاً مركز المزامنة (LanSyncHub على 8090) وسيرفر المنيو/البوابة
///   (LanOrderServer على 8080) بتبديل واحد.
/// - يحفظ الإعداد في قاعدة البيانات عشان يشتغل تلقائياً مع فتح البرنامج
///   (LanSyncState.load و LanServerState.load بيقرأوا نفس المفاتيح).
class DesktopServerController {
  DesktopServerController({
    required SettingsRepository settingsRepository,
    required LanSyncState lanSync,
    required LanServerState lanServer,
    required HubClientService hubClientService,
  })  : _settingsRepository = settingsRepository,
        _lanSync = lanSync,
        _lanServer = lanServer,
        _hubClientService = hubClientService;

  final SettingsRepository _settingsRepository;
  final LanSyncState _lanSync;
  final LanServerState _lanServer;
  final HubClientService _hubClientService;

  /// نفس مفتاح HubModeState.kHostEnabledKey — وضع الجهاز سيرفر.
  static const String kHostModeEnabledKey = 'hub_host_mode_enabled';

  bool busy = false;
  String? error;

  bool get hubRunning => _lanSync.hubRunning;
  bool get menuRunning => _lanServer.isRunning;
  bool get running => hubRunning || menuRunning;

  String? get hubUrl => _lanSync.hubAddress;
  String? get menuUrl => _lanServer.menuUrl();
  String? get portalUrl => _lanServer.portalUrl();
  String get pin => _lanSync.token;
  int get hubPort => _lanSync.port;
  int get menuPort => _lanServer.activePort;

  Future<List<String>> addresses() => LanAddresses.list();

  /// يشغّل/يوقف وضع السيرفر كله (مركز المزامنة + سيرفر المنيو).
  Future<bool> setServerMode(bool enable, {bool? captivePortal}) async {
    if (busy) return false;
    busy = true;
    error = null;
    try {
      if (enable) {
        final hubPort = _lanSync.port <= 0 || _lanSync.port > 65535 ? 8090 : _lanSync.port;
        final hubOk = await _lanSync.saveConfig(
          enabled: true,
          hubEnabled: true,
          port: hubPort,
          token: _lanSync.token,
          hubUrl: _lanSync.hubUrl,
          deviceName: _lanSync.deviceName,
        );
        final menuPort = _lanServer.port <= 0 || _lanServer.port > 65535 ? 8080 : _lanServer.port;
        final menuOk = await _lanServer.saveConfig(
          enabled: true,
          port: menuPort,
          requireToken: _lanServer.requireToken,
          captivePortal: captivePortal ?? _lanServer.captivePortal,
        );
        if (!hubOk || !menuOk) {
          error = _lanSync.error ?? _lanServer.error ?? 'START_FAILED';
        }
        if (hubOk) {
          await _settingsRepository.setValue(kHostModeEnabledKey, '1');
          try {
            final config = await _hubClientService.loadConfig();
            final address = _lanSync.hubAddress ?? '';
            await _hubClientService.saveConfig(
              config.copyWith(
                mode: HubDeviceMode.host,
                hubUrl: address.isEmpty ? config.hubUrl : address,
              ),
            );
          } catch (_) {}
        }
        return hubOk && menuOk;
      }

      await _lanSync.saveConfig(
        enabled: _lanSync.enabled,
        hubEnabled: false,
        port: _lanSync.port,
        token: _lanSync.token,
        hubUrl: _lanSync.hubUrl,
      );
      await _lanServer.saveConfig(
        enabled: false,
        port: _lanServer.port,
        requireToken: _lanServer.requireToken,
        captivePortal: _lanServer.captivePortal,
      );
      await _settingsRepository.setValue(kHostModeEnabledKey, '0');
      try {
        final config = await _hubClientService.loadConfig();
        if (config.mode == HubDeviceMode.host) {
          await _hubClientService.saveConfig(
            config.copyWith(mode: HubDeviceMode.standalone),
          );
        }
      } catch (_) {}
      if (_lanSync.error != null || _lanServer.error != null) {
        error = _lanSync.error ?? _lanServer.error;
      }
      return error == null;
    } catch (e) {
      error = '$e';
      return false;
    } finally {
      busy = false;
    }
  }

  /// طرد جهاز من على المركز (من شاشة السيرفر).
  int revokeDevice(String deviceId) {
    try {
      return _lanSync.hub.revokeDevice(deviceId);
    } catch (_) {
      return 0;
    }
  }
}
