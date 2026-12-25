import 'dart:io';
import 'dart:ui' show Size;

import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import '../platform/desktop_platform.dart';
import '../../l10n/ui_strings.dart';

/// نصوص قائمة شريط النظام (عربي/إنجليزي حسب لغة التطبيق).
class DesktopTrayLabels {
  const DesktopTrayLabels({
    required this.show,
    required this.startServer,
    required this.stopServer,
    required this.quit,
  });

  final String show;
  final String startServer;
  final String stopServer;
  final String quit;

  factory DesktopTrayLabels.byLanguage(String languageCode) {
    final english = languageCode == 'en';
    return DesktopTrayLabels(
      show: english ? 'Open window' : tr('tray_open'),
      startServer: english ? 'Start server mode' : tr('tray_start'),
      stopServer: english ? 'Stop server mode' : tr('tray_stop'),
      quit: english ? 'Quit' : tr('tray_quit'),
    );
  }
}

/// خدمة شريط النظام (أيقونة التري) + نافذة التطبيق في نسخة ويندوز.
/// تخلي وضع السيرفر شغال في الخلفية لما النافذة تتقفل، وتعرض حالة
/// السيرفر (شغال/متوقف + المنفذ + عدد الأجهزة) في تلميح الأيقونة.
class DesktopTrayService with TrayListener, WindowListener {
  DesktopTrayService._();

  static final DesktopTrayService instance = DesktopTrayService._();

  bool _initialized = false;
  bool _closeToTray = true;
  bool _serverRunning = false;
  DesktopTrayLabels _labels = DesktopTrayLabels.byLanguage('ar');

  Future<void> Function()? onShowWindow;
  Future<void> Function()? onToggleServer;
  Future<void> Function()? onQuit;

  bool get initialized => _initialized;

  /// يهيئ النافذة والتري. [showWindow] = false يعني يبدأ مصغّر في شريط النظام.
  Future<void> init({
    required bool closeToTray,
    required bool showWindow,
  }) async {
    if (!isWindowsDesktopPlatform || _initialized) return;
    try {
      await windowManager.ensureInitialized();
      final options = WindowOptions(
        size: const Size(1280, 800),
        minimumSize: const Size(960, 600),
        center: true,
        title: 'Library Manager - Server',
      );
      windowManager.addListener(this);
      await windowManager.setPreventClose(true);
      _closeToTray = closeToTray;

      await _setTrayIcon();
      trayManager.addListener(this);
      await trayManager.setToolTip('Library Manager - Server');
      await _applyMenu();

      _initialized = true;
      await windowManager.waitUntilReadyToShow(options, () async {
        if (showWindow) {
          await windowManager.show();
          await windowManager.focus();
        }
      });
    } catch (_) {
      _initialized = false;
    }
  }

  Future<void> _setTrayIcon() async {
    final path = await _resolveIconPath();
    if (path == null) return;
    await trayManager.setIcon(path);
  }

  /// أيقونة التري لازم تكون ملف حقيقي على القرص (ويندوز يطلب .ico).
  Future<String?> _resolveIconPath() async {
    try {
      final dir = await getApplicationSupportDirectory();
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final file = File(p.join(dir.path, 'tray_icon.ico'));
      if (!await file.exists()) {
        final data = await rootBundle.load('assets/icons/app_icon.ico');
        await file.writeAsBytes(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          flush: true,
        );
      }
      return file.path;
    } catch (_) {
      return null;
    }
  }

  Future<void> _applyMenu() async {
    if (!isWindowsDesktopPlatform) return;
    try {
      await trayManager.setContextMenu(
        Menu(
          items: <MenuItem>[
            MenuItem(key: 'show', label: _labels.show),
            MenuItem.separator(),
            MenuItem(
              key: 'toggle_server',
              label: _serverRunning ? _labels.stopServer : _labels.startServer,
            ),
            MenuItem.separator(),
            MenuItem(key: 'quit', label: _labels.quit),
          ],
        ),
      );
    } catch (_) {}
  }

  Future<void> setLabels(DesktopTrayLabels labels) async {
    _labels = labels;
    await _applyMenu();
  }

  Future<void> setCloseToTray(bool value) async {
    _closeToTray = value;
  }

  /// يحدّث تلميح الأيقونة وحالة عنصر التشغيل/الإيقاف في القائمة.
  Future<void> updateStatus({
    required bool running,
    required String tooltip,
  }) async {
    if (!isWindowsDesktopPlatform) return;
    final changed = _serverRunning != running;
    _serverRunning = running;
    try {
      await trayManager.setToolTip(tooltip);
      if (changed) await _applyMenu();
    } catch (_) {}
  }

  Future<void> showWindow() async {
    try {
      await windowManager.show();
      await windowManager.focus();
    } catch (_) {}
  }

  Future<void> destroy() async {
    try {
      await windowManager.destroy();
    } catch (_) {}
  }

  // ---- TrayListener ----

  @override
  void onTrayIconMouseDown() {
    onShowWindow?.call();
  }

  @override
  void onTrayIconDoubleClick() {
    onShowWindow?.call();
  }

  @override
  void onTrayIconRightMouseDown() {
    trayManager.popUpContextMenu();
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case 'show':
        onShowWindow?.call();
        break;
      case 'toggle_server':
        onToggleServer?.call();
        break;
      case 'quit':
        onQuit?.call();
        break;
    }
  }

  // ---- WindowListener ----

  @override
  void onWindowClose() {
    if (_closeToTray) {
      windowManager.hide();
    } else {
      onQuit?.call();
    }
  }
}
