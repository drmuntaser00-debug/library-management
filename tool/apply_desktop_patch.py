#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""تعديلات نسخة الكمبيوتر (ويندوز / وضع السيرفر) — سكربت مرة واحدة (idempotent).

يشغّله workflow «Desktop patch (one-off)» على main:
  python3 tool/apply_desktop_patch.py
ثم الـ workflow نفسه يعمل commit + push.
"""

import os
import struct
import sys

CHANGED = []
SKIPPED = []


def patch_text(path, marker, edits):
    if not os.path.exists(path):
        raise SystemExit("missing file: %s" % path)
    with open(path, encoding="utf-8") as fh:
        text = fh.read()
    if marker in text:
        SKIPPED.append(path)
        return
    for old, new in edits:
        count = text.count(old)
        if count != 1:
            raise SystemExit("anchor count %d in %s: %r" % (count, path, old[:80]))
        text = text.replace(old, new, 1)
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(text)
    CHANGED.append(path)


# ---------------------------------------------------------------- pubspec
patch_text(
    "pubspec.yaml",
    "tray_manager:",
    [
        (
            "  # اختيار ملف نسخة احتياطية من خارج التطبيق للاستعادة\n"
            "  file_picker: ^10.1.0\n",
            "  # اختيار ملف نسخة احتياطية من خارج التطبيق للاستعادة\n"
            "  file_picker: ^10.1.0\n"
            "\n"
            "  # نسخة الكمبيوتر (ويندوز): مكتبة SQLite المحلية + أيقونة شريط النظام + النافذة + التشغيل التلقائي\n"
            "  sqlite3_flutter_libs: ^0.5.41\n"
            "  tray_manager: ^0.5.3\n"
            "  window_manager: ^0.5.2\n"
            "  launch_at_startup: ^0.5.1\n",
        )
    ],
)

# ---------------------------------------------------------------- app.dart
patch_text(
    "lib/app.dart",
    "DesktopShell.instance",
    [
        (
            "import 'l10n/app_strings.dart';\n"
            "import 'screens/splash_screen.dart';\n"
            "import 'services/notifications/local_notification_service.dart';\n"
            "import 'services/notifications/notification_navigation.dart';\n"
            "import 'services/sync/sync_realtime.dart';\n"
            "import 'state/app_settings_state.dart';\n"
            "import 'theme/app_theme.dart';\n",
            "import 'data/repositories/settings_repository.dart';\n"
            "import 'l10n/app_strings.dart';\n"
            "import 'screens/splash_screen.dart';\n"
            "import 'services/desktop/desktop_shell.dart';\n"
            "import 'services/notifications/local_notification_service.dart';\n"
            "import 'services/notifications/notification_navigation.dart';\n"
            "import 'services/platform/desktop_platform.dart';\n"
            "import 'services/sync/hub_client_mode.dart';\n"
            "import 'services/sync/sync_realtime.dart';\n"
            "import 'state/app_settings_state.dart';\n"
            "import 'state/lan_server_state.dart';\n"
            "import 'state/lan_sync_state.dart';\n"
            "import 'theme/app_theme.dart';\n",
        ),
        (
            "    WidgetsBinding.instance.addPostFrameCallback((_) => _openPendingNotification());\n",
            "    WidgetsBinding.instance.addPostFrameCallback((_) {\n"
            "      _openPendingNotification();\n"
            "      _startDesktopShell();\n"
            "    });\n",
        ),
        (
            "  void _openPendingNotification() {\n",
            "  /// تشغيل نسخة الكمبيوتر (ويندوز): شريط النظام + نافذة وضع السيرفر.\n"
            "  void _startDesktopShell() {\n"
            "    if (!isDesktopPlatform || DesktopShell.instance.started) return;\n"
            "    try {\n"
            "      DesktopShell.instance\n"
            "          .start(\n"
            "            settingsRepository: Provider.of<SettingsRepository>(context, listen: false),\n"
            "            lanSync: Provider.of<LanSyncState>(context, listen: false),\n"
            "            lanServer: Provider.of<LanServerState>(context, listen: false),\n"
            "            hubClientService: Provider.of<HubClientService>(context, listen: false),\n"
            "            appSettings: Provider.of<AppSettingsState>(context, listen: false),\n"
            "          )\n"
            "          .catchError((_) {});\n"
            "    } catch (_) {}\n"
            "  }\n"
            "\n"
            "  void _openPendingNotification() {\n",
        ),
    ],
)

# ---------------------------------------------------------------- app_nav.dart
patch_text(
    "lib/navigation/app_nav.dart",
    "desktopOnly",
    [
        (
            "import '../screens/customer_display_screen.dart';\n"
            "import '../screens/daily_summary_screen.dart';\n",
            "import '../screens/customer_display_screen.dart';\n"
            "import '../screens/desktop/server_console_screen.dart';\n"
            "import '../screens/daily_summary_screen.dart';\n",
        ),
        (
            "import '../services/security/permissions.dart';\n"
            "import '../state/app_settings_state.dart';\n",
            "import '../services/platform/desktop_platform.dart';\n"
            "import '../services/security/permissions.dart';\n"
            "import '../state/app_settings_state.dart';\n",
        ),
        (
            "  })  : section = section,\n"
            "        builder = null,\n"
            "        gatedBySection = null,\n"
            "        when = null;\n",
            "  })  : section = section,\n"
            "        builder = null,\n"
            "        gatedBySection = null,\n"
            "        when = null,\n"
            "        desktopOnly = false;\n",
        ),
        (
            "    this.permission,\n"
            "    this.gatedBySection,\n"
            "    this.when,\n"
            "  }) : section = null;\n",
            "    this.permission,\n"
            "    this.gatedBySection,\n"
            "    this.when,\n"
            "    this.desktopOnly = false,\n"
            "  }) : section = null;\n",
        ),
        (
            "  final bool Function(BusinessTemplate template)? when;\n",
            "  final bool Function(BusinessTemplate template)? when;\n"
            "  /// شاشة لويندوز بس (زي شاشة السيرفر للكمبيوتر).\n"
            "  final bool desktopOnly;\n",
        ),
        (
            "    if (section != null) return sections.contains(section);\n"
            "    if (gatedBySection != null && !sections.contains(gatedBySection)) return false;\n",
            "    if (section != null) return sections.contains(section);\n"
            "    if (desktopOnly && !isDesktopPlatform) return false;\n"
            "    if (gatedBySection != null && !sections.contains(gatedBySection)) return false;\n",
        ),
        (
            "    AppNavEntry.page(\n"
            "      id: 'hub_mode',\n"
            "      titleKey: 'nav_hub_mode',\n"
            "      icon: Icons.dns_outlined,\n"
            "      permission: AppPermission.manageSettings,\n"
            "      gatedBySection: HomeSection.settings,\n"
            "      builder: (_) => const HubModeScreen(),\n"
            "    ),\n",
            "    AppNavEntry.page(\n"
            "      id: 'hub_mode',\n"
            "      titleKey: 'nav_hub_mode',\n"
            "      icon: Icons.dns_outlined,\n"
            "      permission: AppPermission.manageSettings,\n"
            "      gatedBySection: HomeSection.settings,\n"
            "      builder: (_) => const HubModeScreen(),\n"
            "    ),\n"
            "    AppNavEntry.page(\n"
            "      id: 'server_console',\n"
            "      titleKey: 'nav_server_console',\n"
            "      icon: Icons.desktop_windows_outlined,\n"
            "      permission: AppPermission.manageSettings,\n"
            "      gatedBySection: HomeSection.settings,\n"
            "      desktopOnly: true,\n"
            "      builder: (_) => const ServerConsoleScreen(),\n"
            "    ),\n",
        ),
    ],
)

# ---------------------------------------------------------------- nav_strings.dart
patch_text(
    "lib/l10n/nav_strings.dart",
    "nav_server_console",
    [
        (
            "  'nav_hub_mode': 'وضع السيرفر والموظف',\n",
            "  'nav_hub_mode': 'وضع السيرفر والموظف',\n"
            "  'nav_server_console': 'شاشة السيرفر (كمبيوتر)',\n",
        ),
        (
            "  'nav_hub_mode': 'Server & staff mode',\n",
            "  'nav_hub_mode': 'Server & staff mode',\n"
            "  'nav_server_console': 'Server console (desktop)',\n",
        ),
    ],
)

# ---------------------------------------------------------------- barcode_scanner_sheet.dart
patch_text(
    "lib/widgets/barcode_scanner_sheet.dart",
    "supportsCameraScanner",
    [
        (
            "import '../l10n/app_strings.dart';\n"
            "import '../l10n/erp_strings.dart';\n"
            "import '../theme/app_spacing.dart';\n",
            "import '../l10n/app_strings.dart';\n"
            "import '../l10n/desktop_server_strings.dart';\n"
            "import '../l10n/erp_strings.dart';\n"
            "import '../services/platform/desktop_platform.dart';\n"
            "import '../theme/app_spacing.dart';\n",
        ),
        (
            "  @override\n"
            "  Widget build(BuildContext context) {\n"
            "    final strings = context.s;\n"
            "    return SafeArea(\n",
            "  @override\n"
            "  Widget build(BuildContext context) {\n"
            "    final strings = context.s;\n"
            "    if (!supportsCameraScanner) {\n"
            "      return SafeArea(\n"
            "        child: Center(\n"
            "          child: Padding(\n"
            "            padding: const EdgeInsets.all(AppSpacing.lg),\n"
            "            child: Text(\n"
            "              desktopServerText(strings, 'desktop_scan_desktop_unsupported'),\n"
            "              textAlign: TextAlign.center,\n"
            "              style: const TextStyle(fontWeight: FontWeight.w600),\n"
            "            ),\n"
            "          ),\n"
            "        ),\n"
            "      );\n"
            "    }\n"
            "    return SafeArea(\n",
        ),
    ],
)

# ---------------------------------------------------------------- product_image_storage.dart
patch_text(
    "lib/services/product_image_storage.dart",
    "supportsCameraScanner",
    [
        (
            "import 'package:path_provider/path_provider.dart';\n",
            "import 'package:path_provider/path_provider.dart';\n"
            "\n"
            "import 'platform/desktop_platform.dart';\n",
        ),
        (
            "  static Future<String?> pick(ImageSource source) async {\n"
            "    final picker = ImagePicker();\n",
            "  static Future<String?> pick(ImageSource source) async {\n"
            "    if (source == ImageSource.camera && !supportsCameraScanner) return null;\n"
            "    final picker = ImagePicker();\n",
        ),
    ],
)

# ---------------------------------------------------------------- product_images_screen.dart
patch_text(
    "lib/screens/extras/product_images_screen.dart",
    "supportsCameraScanner",
    [
        (
            "import '../../services/product_image_storage.dart';\n"
            "import '../../state/branch_state.dart';\n",
            "import '../../services/platform/desktop_platform.dart';\n"
            "import '../../services/product_image_storage.dart';\n"
            "import '../../state/branch_state.dart';\n",
        ),
        (
            "            ListTile(\n"
            "              leading: const Icon(Icons.photo_camera_outlined),\n"
            "              title: Text(v5Text(strings, 'x5_pick_camera')),\n"
            "              onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),\n"
            "            ),\n",
            "            if (supportsCameraScanner)\n"
            "              ListTile(\n"
            "                leading: const Icon(Icons.photo_camera_outlined),\n"
            "                title: Text(v5Text(strings, 'x5_pick_camera')),\n"
            "                onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),\n"
            "              ),\n",
        ),
    ],
)

# ---------------------------------------------------------------- attendance_screen.dart
patch_text(
    "lib/screens/attendance_screen.dart",
    "supportsBiometricAuth",
    [
        (
            "import '../services/printing/printer_service.dart';\n"
            "import '../services/sync/hub_client_mode.dart';\n",
            "import '../services/platform/desktop_platform.dart';\n"
            "import '../services/printing/printer_service.dart';\n"
            "import '../services/sync/hub_client_mode.dart';\n",
        ),
        (
            "      try {\n"
            "        biometrics = await _auth.isDeviceSupported() && await _auth.canCheckBiometrics;\n"
            "      } catch (_) {\n",
            "      try {\n"
            "        biometrics = supportsBiometricAuth &&\n"
            "            await _auth.isDeviceSupported() &&\n"
            "            await _auth.canCheckBiometrics;\n"
            "      } catch (_) {\n",
        ),
    ],
)

# ---------------------------------------------------------------- app_lock_settings_screen.dart
patch_text(
    "lib/screens/extras/app_lock_settings_screen.dart",
    "supportsBiometricAuth",
    [
        (
            "import '../../services/security/app_lock_service.dart';\n"
            "import '../../theme/app_spacing.dart';\n",
            "import '../../services/platform/desktop_platform.dart';\n"
            "import '../../services/security/app_lock_service.dart';\n"
            "import '../../theme/app_spacing.dart';\n",
        ),
        (
            "    try {\n"
            "      available = await _auth.isDeviceSupported() && await _auth.canCheckBiometrics;\n"
            "    } catch (_) {\n",
            "    try {\n"
            "      available = supportsBiometricAuth &&\n"
            "          await _auth.isDeviceSupported() &&\n"
            "          await _auth.canCheckBiometrics;\n"
            "    } catch (_) {\n",
        ),
    ],
)

# ---------------------------------------------------------------- app_lock_screen.dart
patch_text(
    "lib/screens/extras/app_lock_screen.dart",
    "supportsBiometricAuth",
    [
        (
            "import '../../services/security/app_lock_service.dart';\n"
            "import '../../theme/app_spacing.dart';\n",
            "import '../../services/platform/desktop_platform.dart';\n"
            "import '../../services/security/app_lock_service.dart';\n"
            "import '../../theme/app_spacing.dart';\n",
        ),
        (
            "    try {\n"
            "      biometrics = await _auth.isDeviceSupported() && await _auth.canCheckBiometrics;\n"
            "    } catch (_) {\n",
            "    try {\n"
            "      biometrics = supportsBiometricAuth &&\n"
            "          await _auth.isDeviceSupported() &&\n"
            "          await _auth.canCheckBiometrics;\n"
            "    } catch (_) {\n",
        ),
    ],
)

# ---------------------------------------------------------------- windows/runner/main.cpp
patch_text(
    "windows/runner/main.cpp",
    "Library Manager - Server",
    [
        (
            "  Win32Window::Point origin(10, 10);\n"
            "  Win32Window::Size size(1280, 720);\n"
            "  if (!window.Create(L\"library_management\", origin, size)) {\n",
            "  Win32Window::Point origin(80, 60);\n"
            "  Win32Window::Size size(1280, 800);\n"
            "  if (!window.Create(L\"Library Manager - Server\", origin, size)) {\n",
        )
    ],
)


# ---------------------------------------------------------------- assets/icons/app_icon.ico
def _draw_icon(size):
    bg = (21, 101, 192, 255)
    white = (255, 255, 255, 255)
    px = [[bg for _ in range(size)] for _ in range(size)]
    scale = size / 32.0

    def rect(x0, y0, x1, y1, color):
        for y in range(max(0, int(round(y0 * scale))), min(size, int(round(y1 * scale)))):
            for x in range(max(0, int(round(x0 * scale))), min(size, int(round(x1 * scale)))):
                px[y][x] = color

    rect(6, 22, 26, 24, white)   # قاعدة
    rect(8, 16, 11, 22, white)   # عمود 1
    rect(14, 11, 17, 22, white)  # عمود 2
    rect(20, 7, 23, 22, white)   # عمود 3
    return px


def _ico_bytes(sizes=(16, 32, 48)):
    images = []
    for size in sizes:
        px = _draw_icon(size)
        rows = []
        for y in range(size - 1, -1, -1):
            row = bytearray()
            for x in range(size):
                r, g, b, a = px[y][x]
                row += bytes((b, g, r, a))
            rows.append(bytes(row))
        xor = b"".join(rows)
        and_row = b"\x00" * (((size + 31) // 32) * 4)
        and_mask = and_row * size
        header = struct.pack(
            "<IiiHHIIiiII",
            40,
            size,
            size * 2,
            1,
            32,
            0,
            len(xor) + len(and_mask),
            0,
            0,
            0,
            0,
        )
        images.append((size, header + xor + and_mask))
    out = bytearray(struct.pack("<HHH", 0, 1, len(images)))
    offset = 6 + 16 * len(images)
    for size, data in images:
        w = 0 if size >= 256 else size
        out += struct.pack("<BBBBHHII", w, w, 0, 0, 1, 32, len(data), offset)
        offset += len(data)
    for _, data in images:
        out += data
    return bytes(out)


icon_path = "assets/icons/app_icon.ico"
icon_data = _ico_bytes()

existing = b""
if os.path.exists(icon_path):
    with open(icon_path, "rb") as fh:
        existing = fh.read()
if existing == icon_data:
    SKIPPED.append(icon_path)
else:
    os.makedirs(os.path.dirname(icon_path), exist_ok=True)
    with open(icon_path, "wb") as fh:
        fh.write(icon_data)
    CHANGED.append(icon_path)

print("changed: %d" % len(CHANGED))
for p in CHANGED:
    print("  + %s" % p)
print("skipped: %d" % len(SKIPPED))
for p in SKIPPED:
    print("  = %s" % p)

if not CHANGED:
    print("no changes")
    sys.exit(0)
