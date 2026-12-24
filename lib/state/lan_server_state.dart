import 'package:flutter/foundation.dart';

import '../data/repositories/settings_repository.dart';
import '../services/lan/lan_order_server.dart';

/// حالة سيرفر الشبكة المحلية: الإعدادات + التشغيل/الإيقاف + العنوان.
class LanServerState extends ChangeNotifier {
  LanServerState({required this.server, required this.settingsRepository});

  final LanOrderServer server;
  final SettingsRepository settingsRepository;

  static const String kEnabled = 'lan_server_enabled';
  static const String kPort = 'lan_server_port';
  static const String kRequireToken = 'lan_server_require_token';
  static const String kWifiSsid = 'lan_wifi_ssid';
  static const String kWifiPassword = 'lan_wifi_password';

  bool enabled = false;
  int port = 8080;
  bool requireToken = true;
  String wifiSsid = '';
  String wifiPassword = '';
  bool busy = false;
  String? error;

  bool get isRunning => server.isRunning;
  String? get ip => server.ip;
  String? get token => server.token;
  int get activePort => server.port;

  Future<void> load() async {
    enabled = await settingsRepository.getBool(kEnabled, fallback: false);
    final savedPort = await settingsRepository.getInt(kPort, fallback: 8080);
    port = savedPort <= 0 || savedPort > 65535 ? 8080 : savedPort;
    requireToken = await settingsRepository.getBool(kRequireToken, fallback: true);
    wifiSsid = await settingsRepository.getString(kWifiSsid, fallback: '');
    wifiPassword = await settingsRepository.getString(kWifiPassword, fallback: '');
    if (enabled) {
      await server.start(port: port, requireToken: requireToken);
    }
    notifyListeners();
  }

  Future<bool> saveConfig({
    required bool enabled,
    required int port,
    required bool requireToken,
    String? wifiSsid,
    String? wifiPassword,
  }) async {
    final safePort = port <= 0 || port > 65535 ? 8080 : port;
    this.enabled = enabled;
    this.port = safePort;
    this.requireToken = requireToken;
    if (wifiSsid != null) this.wifiSsid = wifiSsid.trim();
    if (wifiPassword != null) this.wifiPassword = wifiPassword;
    error = null;
    await settingsRepository.setValues(<String, String>{
      kEnabled: enabled ? '1' : '0',
      kPort: '$safePort',
      kRequireToken: requireToken ? '1' : '0',
      if (wifiSsid != null) kWifiSsid: this.wifiSsid,
      if (wifiPassword != null) kWifiPassword: this.wifiPassword,
    });
    busy = true;
    notifyListeners();
    try {
      if (enabled) {
        final ok = await server.start(port: safePort, requireToken: requireToken);
        if (!ok) {
          error = 'START_FAILED';
          this.enabled = false;
          await settingsRepository.setValue(kEnabled, '0');
        }
      } else {
        await server.stop();
      }
    } finally {
      busy = false;
      notifyListeners();
    }
    return error == null;
  }

  String? menuUrl({int? tableId}) => server.menuUrl(tableId: tableId);
}
