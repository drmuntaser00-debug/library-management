import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/database/app_database.dart';
import '../data/repositories/order_repository.dart';
import '../data/repositories/product_repository.dart';
import '../data/repositories/restaurant_table_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../services/lan/lan_order_server.dart';
import '../services/relay/relay_server.dart';
import '../services/sync/hub_client_mode.dart';
import 'lan_sync_state.dart';

/// حالة عقدة التوزيع (Relay): الإعداد (متوقف افتراضيًا) + التشغيل والإيقاف
/// والمنافذ والرمز والحالة، وتستخدمها شاشة الإعدادات وبطاقة Relay.
class RelayState extends ChangeNotifier {
  RelayState({
    required AppDatabase appDatabase,
    required SettingsRepository settingsRepository,
    required HubClientService hubClientService,
    required LanSyncState lanSync,
    required ProductRepository productRepository,
    required RestaurantTableRepository tableRepository,
    required OrderRepository orderRepository,
  })  : _settingsRepository = settingsRepository,
        _hubClient = hubClientService,
        _lanSync = lanSync {
    final menuServer = LanOrderServer(
      productRepository: productRepository,
      tableRepository: tableRepository,
      orderRepository: orderRepository,
      settingsRepository: settingsRepository,
    );
    _server = LanRelayServer(
      appDatabase: appDatabase,
      settingsRepository: settingsRepository,
      hubClient: hubClientService,
      menuServer: menuServer,
    );
    _server.onChange = _onServerChange;
  }

  final SettingsRepository _settingsRepository;
  final HubClientService _hubClient;
  final LanSyncState _lanSync;
  late final LanRelayServer _server;

  static const String kEnabled = 'relay_enabled';
  static const String kPort = 'relay_port';
  static const String kMenuPort = 'relay_menu_port';
  static const String kToken = 'relay_token';

  bool enabled = false;
  bool running = false;
  bool online = false;
  bool upstreamConfigured = false;
  bool busy = false;
  int pending = 0;
  int downstream = 0;
  int port = LanRelayServer.defaultPort;
  int menuPort = LanRelayServer.defaultMenuPort;
  String token = '';
  String upstreamUrl = '';
  String? url;
  String? menuUrl;
  DateTime? lastSyncAt;
  String? lastError;
  String? error;

  LanRelayServer get server => _server;

  /// [autoStart] = false في تطبيق SaaS: عقدة التوزيع بتشتغل من تطبيق «سيرفر الشبكة» بس.
  Future<void> load({bool autoStart = true}) async {
    enabled = await _settingsRepository.getBool(kEnabled, fallback: false);
    final savedPort = await _settingsRepository.getInt(kPort, fallback: LanRelayServer.defaultPort);
    port = savedPort <= 0 || savedPort > 65535 ? LanRelayServer.defaultPort : savedPort;
    final savedMenu = await _settingsRepository.getInt(
      kMenuPort,
      fallback: LanRelayServer.defaultMenuPort,
    );
    menuPort = savedMenu <= 0 || savedMenu > 65535
        ? LanRelayServer.defaultMenuPort
        : savedMenu;
    token = await _settingsRepository.getString(kToken, fallback: '');
    if (token.trim().isEmpty) {
      token = LanRelayServer.generateToken();
      await _settingsRepository.setValue(kToken, token);
    }
    final config = await _hubClient.loadConfig();
    upstreamConfigured = config.isClient && config.isConfigured;
    upstreamUrl = config.hubUrl;
    if (autoStart && enabled) {
      await _start();
    }
    _copyFromServer();
    notifyListeners();
  }

  Future<bool> setEnabled(bool value) async {
    if (busy) return false;
    busy = true;
    error = null;
    notifyListeners();
    try {
      enabled = value;
      await _settingsRepository.setValue(kEnabled, value ? '1' : '0');
      if (value) {
        final ok = await _start();
        if (!ok) {
          enabled = false;
          await _settingsRepository.setValue(kEnabled, '0');
        }
      } else {
        await _server.stop();
      }
    } catch (e) {
      error = '$e';
      enabled = false;
    } finally {
      busy = false;
      _copyFromServer();
      notifyListeners();
    }
    return error == null && (!enabled || running);
  }

  Future<bool> _start() async {
    final config = await _hubClient.loadConfig();
    upstreamConfigured = config.isClient && config.isConfigured;
    upstreamUrl = config.hubUrl;
    var deviceId = _lanSync.deviceId;
    if (deviceId.trim().isEmpty) {
      try {
        deviceId = await _lanSync.hub.ensureDeviceId();
      } catch (_) {}
    }
    final ok = await _server.start(
      port: port,
      menuPort: menuPort,
      token: token,
      deviceId: deviceId,
      deviceName: _lanSync.deviceName,
    );
    if (!ok) {
      error = _server.lastError ?? 'RELAY_START_FAILED';
    }
    _copyFromServer();
    return ok;
  }

  Future<void> syncNow() async {
    await _server.syncNow();
    _copyFromServer();
    notifyListeners();
  }

  void _onServerChange() {
    _copyFromServer();
    notifyListeners();
  }

  void _copyFromServer() {
    running = _server.running;
    online = _server.online;
    pending = _server.pending;
    downstream = _server.downstreamDevices;
    url = _server.url;
    menuUrl = _server.menuUrl;
    lastSyncAt = _server.lastSyncAt;
    lastError = _server.lastError;
    if (_server.upstreamUrl.isNotEmpty) upstreamUrl = _server.upstreamUrl;
  }
}
