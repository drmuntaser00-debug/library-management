import 'dart:io' show exit;

import '../../data/repositories/settings_repository.dart';
import '../../state/app_settings_state.dart';
import '../../state/lan_server_state.dart';
import '../../state/lan_sync_state.dart';
import '../lan/lan_addresses.dart';
import '../platform/desktop_platform.dart';
import '../sync/hub_client_mode.dart';
import 'desktop_server_controller.dart';
import 'desktop_settings.dart';
import 'desktop_tray_service.dart';

/// تشغيل النسخة المكتبية (ويندوز):
/// - يجهّز النافذة وأيقونة شريط النظام.
/// - يربط قائمة التري بفتح النافذة وتشغيل/إيقاف وضع السيرفر والخروج.
/// - يحدّث تلميح الأيقونة بحالة السيرفر (شغال/متوقف + المنفذ + عدد الأجهزة).
/// - يخلي إغلاق النافذة يصغّر للتري والسيرفر يفضل شغال (لو الخيار مفعّل).
class DesktopShell {
  DesktopShell._();

  static final DesktopShell instance = DesktopShell._();

  bool _started = false;
  DesktopSettings? _settings;
  DesktopServerController? _controller;
  LanSyncState? _lanSync;
  LanServerState? _lanServer;
  AppSettingsState? _appSettings;
  bool _refreshing = false;

  bool get started => _started;
  DesktopSettings get settings => _settings!;
  DesktopServerController get controller => _controller!;

  Future<void> start({
    required SettingsRepository settingsRepository,
    required LanSyncState lanSync,
    required LanServerState lanServer,
    required HubClientService hubClientService,
    required AppSettingsState appSettings,
  }) async {
    if (!isDesktopPlatform || _started) return;
    _started = true;
    _lanSync = lanSync;
    _lanServer = lanServer;
    _appSettings = appSettings;
    _settings = DesktopSettings(settingsRepository);
    _controller = DesktopServerController(
      settingsRepository: settingsRepository,
      lanSync: lanSync,
      lanServer: lanServer,
      hubClientService: hubClientService,
    );

    if (isWindowsDesktopPlatform) {
      final tray = DesktopTrayService.instance;
      final closeToTray = await _settings!.closeToTray();
      final showWindow = await _settings!.keepWindowOpen();
      tray.onShowWindow = () async {
        await tray.showWindow();
      };
      tray.onToggleServer = () async {
        await _controller!.setServerMode(!_controller!.running);
        await refreshTray();
      };
      tray.onQuit = quit;
      try {
        await tray.init(closeToTray: closeToTray, showWindow: showWindow);
      } catch (_) {}
    }

    lanSync.addListener(_onStateChanged);
    lanServer.addListener(_onStateChanged);
    appSettings.addListener(_onStateChanged);
    await refreshTray();
  }

  void _onStateChanged() {
    refreshTray();
  }

  /// يحدّث تلميح التري وقائمة التري من الحالة الحالية للسيرفرات.
  Future<void> refreshTray() async {
    if (!isWindowsDesktopPlatform || _controller == null) return;
    if (_refreshing) return;
    _refreshing = true;
    try {
      final english = (_appSettings?.languageCode ?? 'ar') == 'en';
      final controller = _controller!;
      final running = controller.running;
      final port = controller.hubRunning ? controller.hubPort : controller.menuPort;
      final devices = _lanSync?.devices.length ?? 0;
      final tray = DesktopTrayService.instance;
      await tray.setLabels(DesktopTrayLabels.byLanguage(english ? 'en' : 'ar'));
      await tray.updateStatus(
        running: running,
        tooltip: DesktopServerStatus.tooltip(
          running: running,
          port: port,
          devices: devices,
          english: english,
        ),
      );
    } catch (_) {
    } finally {
      _refreshing = false;
    }
  }

  /// خروج كامل: يوقف السيرفرات ويقفل النافذة وينهي التطبيق.
  Future<void> quit() async {
    try {
      await _lanSync?.hub.stop();
    } catch (_) {}
    try {
      await _lanServer?.server.stop();
    } catch (_) {}
    try {
      await DesktopTrayService.instance.destroy();
    } catch (_) {}
    await Future<void>.delayed(const Duration(milliseconds: 150));
    exit(0);
  }

  /// عناوين الجهاز الحالية على الشبكة (تُستخدم في شاشة وضع السيرفر).
  Future<List<String>> lanAddresses() => LanAddresses.list();
}
