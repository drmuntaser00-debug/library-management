import 'dart:io' show Platform;

import 'package:launch_at_startup/launch_at_startup.dart';

import '../platform/desktop_platform.dart';

/// تشغيل التطبيق تلقائياً مع الويندوز (اختياري من شاشة وضع السيرفر).
/// يعمل على ويندوز فقط، وأي خطأ يرجع false بدون ما يعطل التطبيق.
class DesktopStartupService {
  DesktopStartupService._();

  static const String appName = 'Library Manager Server';
  static bool _setupDone = false;

  static void _ensureSetup() {
    if (_setupDone || !isWindowsDesktopPlatform) return;
    try {
      launchAtStartup.setup(
        appName: appName,
        appPath: Platform.resolvedExecutable,
      );
      _setupDone = true;
    } catch (_) {
      _setupDone = false;
    }
  }

  static Future<bool> isEnabled() async {
    if (!isWindowsDesktopPlatform) return false;
    try {
      _ensureSetup();
      return await launchAtStartup.isEnabled();
    } catch (_) {
      return false;
    }
  }

  static Future<bool> setEnabled(bool value) async {
    if (!isWindowsDesktopPlatform) return false;
    try {
      _ensureSetup();
      if (value) {
        await launchAtStartup.enable();
      } else {
        await launchAtStartup.disable();
      }
      return await launchAtStartup.isEnabled();
    } catch (_) {
      return false;
    }
  }
}
