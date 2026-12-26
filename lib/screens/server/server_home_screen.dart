import 'package:flutter/material.dart';

import '../../l10n/app_strings.dart';
import '../../l10n/server_devices_strings.dart';
import '../../l10n/server_v2_strings.dart';
import '../../services/update/app_update_service.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_card.dart';
import '../backup_center_screen.dart';
import 'server_devices_tab.dart';
import 'server_offline_tabs.dart';
import '../desktop/server_console_screen.dart';
import '../update_screen.dart';
import '../../l10n/ui_strings.dart';

/// الصفحة الرئيسية لتطبيق «سيرفر الشبكة». الشغل كله أوفلاين على السيرفر،
/// والنت في تبويب لوحده للخدمات الإضافية:
/// 1) السيرفر: مركز المزامنة والأجهزة و QR.
/// 2) الشبكة والكابل: واي فاي أو كابل أو USB، بعناوين الجهاز وخطوات التوصيل.
/// 3) المحل والحسابات: بيانات المحل ونشاطه وحساب المدير.
/// 4) الأجهزة: الطابعة والكاميرات والميزان وشاشة الزبون.
/// 5) خدمات الإنترنت: الاشتراك، الحساب السحابي، النسخة الأونلاين، المتجر، الكاميرات من بره، الذكاء الاصطناعي، التحديثات.
/// 6) النسخ الاحتياطي المحلي.
class ServerHomeScreen extends StatefulWidget {
  const ServerHomeScreen({super.key});

  @override
  State<ServerHomeScreen> createState() => _ServerHomeScreenState();
}

class _ServerHomeScreenState extends State<ServerHomeScreen> {
  int _tab = 0;

  /// تحديث تطبيق «سيرفر الشبكة» من إصدارات GitHub: نفس شاشة التحديث بتاعة
  /// التطبيق الرسمي، بس بخدمة تختار ملف library-management-server.apk.
  void _openUpdate() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => UpdateScreen(service: AppUpdateService.server()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          tr('server_app_title'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: <Widget>[
          TextButton.icon(
            onPressed: _openUpdate,
            icon: const Icon(Icons.system_update_alt, size: 18),
            label: Text(tr('server_update')),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: IndexedStack(
          index: _tab,
          children: const <Widget>[
            ServerConsoleScreen(embedded: true),
            ServerNetworkTab(),
            ServerShopTab(),
            ServerDevicesTab(),
            ServerOnlineTab(),
            _BackupTab(),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (value) => setState(() => _tab = value),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: <NavigationDestination>[
          NavigationDestination(
            icon: const Icon(Icons.dns_outlined),
            selectedIcon: const Icon(Icons.dns),
            label: serverV2Text(strings, 'srv_tab_server'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.settings_ethernet),
            selectedIcon: const Icon(Icons.settings_ethernet),
            label: serverV2Text(strings, 'srv_tab_network'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.storefront_outlined),
            selectedIcon: const Icon(Icons.storefront),
            label: serverV2Text(strings, 'srv_tab_shop'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.devices_other_outlined),
            selectedIcon: const Icon(Icons.devices_other),
            label: devicesText(strings, 'dev_tab'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.public_outlined),
            selectedIcon: const Icon(Icons.public),
            label: serverV2Text(strings, 'srv_tab_online'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.backup_outlined),
            selectedIcon: const Icon(Icons.backup),
            label: tr('server_tab_backup'),
          ),
        ],
      ),
    );
  }
}

class _BackupTab extends StatelessWidget {
  const _BackupTab();

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.lg, 0),
          child: AppCard(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Icon(Icons.health_and_safety_outlined),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: Text(serverV2Text(strings, 'srv_backup_medical_note'), style: Theme.of(context).textTheme.bodySmall)),
              ],
            ),
          ),
        ),
        const Expanded(child: BackupCenterScreen()),
      ],
    );
  }
}
