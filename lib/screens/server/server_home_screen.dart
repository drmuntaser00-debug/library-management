import 'package:flutter/material.dart';

import '../../l10n/app_strings.dart';
import '../../l10n/cloud_strings.dart';
import '../../l10n/lan_strings.dart';
import '../../l10n/manager_account_strings.dart';
import '../../l10n/multi_network_strings.dart';
import '../../l10n/relay_strings.dart';
import '../../l10n/server_devices_strings.dart';
import '../../services/update/app_update_service.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_card.dart';
import '../../widgets/lan_settings_card.dart';
import '../../widgets/relay_settings_card.dart';
import '../../widgets/section_header.dart';
import '../../widgets/sync_settings_card.dart';
import '../backup_center_screen.dart';
import '../cloud_account_screen.dart';
import 'manager_account_screen.dart';
import 'server_devices_tab.dart';
import 'multi_network_screen.dart';
import '../desktop/server_console_screen.dart';
import '../update_screen.dart';

/// الصفحة الرئيسية لتطبيق «سيرفر الشبكة» الخفيف:
/// 1) السيرفر: مركز المزامنة + منيو الشبكة + البوابة + الأجهزة + QR + حساب السيرفر.
/// 2) التوزيع والشبكة: عقدة التوزيع (Relay) + إعدادات الشبكة والواي فاي.
/// 3) الأجهزة: الطابعة والملصقات ودرج النقود وشاشة الزبون والكاميرات والميزان.
/// 4) الإعدادات: المزامنة السحابية.
/// 5) النسخ الاحتياطي.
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
    final english = Localizations.localeOf(context).languageCode == 'en';
    return Scaffold(
      appBar: AppBar(
        title: Text(
          english ? 'Network server' : 'سيرفر الشبكة',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: <Widget>[
          TextButton.icon(
            onPressed: _openUpdate,
            icon: const Icon(Icons.system_update_alt, size: 18),
            label: Text(english ? 'Update' : 'تحديث'),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: IndexedStack(
          index: _tab,
          children: const <Widget>[
            ServerConsoleScreen(embedded: true),
            _NetworkTab(),
            ServerDevicesTab(),
            _SettingsTab(),
            BackupCenterScreen(),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (value) => setState(() => _tab = value),
        destinations: <NavigationDestination>[
          NavigationDestination(
            icon: const Icon(Icons.dns_outlined),
            selectedIcon: const Icon(Icons.dns),
            label: relayText(strings, 'relay_upstream'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.cell_tower_outlined),
            selectedIcon: const Icon(Icons.cell_tower),
            label: relayText(strings, 'relay_title'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.devices_other_outlined),
            selectedIcon: const Icon(Icons.devices_other),
            label: devicesText(strings, 'dev_tab'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.settings_outlined),
            selectedIcon: const Icon(Icons.settings),
            label: english ? 'Settings' : 'الإعدادات',
          ),
          NavigationDestination(
            icon: const Icon(Icons.backup_outlined),
            selectedIcon: const Icon(Icons.backup),
            label: english ? 'Backup' : 'النسخ الاحتياطي',
          ),
        ],
      ),
    );
  }
}

class _NetworkTab extends StatelessWidget {
  const _NetworkTab();

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    return ListView(
      padding: AppSpacing.pagePadding,
      children: <Widget>[
        SectionHeader(
          title: relayText(strings, 'relay_title'),
          icon: Icons.cell_tower_outlined,
        ),
        const SizedBox(height: AppSpacing.sm),
        const RelaySettingsCard(),
        const SizedBox(height: AppSpacing.xl),
        SectionHeader(
          title: lanText(strings, 'lan_title'),
          icon: Icons.wifi_tethering,
        ),
        const SizedBox(height: AppSpacing.sm),
        const LanSettingsCard(),
        const SizedBox(height: AppSpacing.xl),
        SectionHeader(
          title: multiNetworkText(strings, 'mn_title'),
          icon: Icons.lan_outlined,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          child: Column(
            children: <Widget>[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.lan_outlined),
                title: Text(
                  multiNetworkText(strings, 'mn_title'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(multiNetworkText(strings, 'mn_entry_desc')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const MultiNetworkScreen()),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.manage_accounts_outlined),
                title: Text(
                  managerAccountText(strings, 'mgr_title'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(managerAccountText(strings, 'mgr_desc')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const ManagerAccountScreen()),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),
      ],
    );
  }
}

class _SettingsTab extends StatelessWidget {
  const _SettingsTab();

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    return ListView(
      padding: AppSpacing.pagePadding,
      children: <Widget>[
        SectionHeader(
          title: cloudText(strings, 'cloud_title'),
          icon: Icons.cloud_outlined,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          padding: EdgeInsets.zero,
          child: ListTile(
            leading: const Icon(Icons.cloud_outlined),
            title: Text(cloudText(strings, 'cloud_title'), style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(cloudText(strings, 'cloud_menu_sub')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const CloudAccountScreen()),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        SectionHeader(
          title: Localizations.localeOf(context).languageCode == 'en' ? 'Custom sync server' : 'سيرفر مزامنة خاص',
          icon: Icons.cloud_sync_outlined,
        ),
        const SizedBox(height: AppSpacing.sm),
        const SyncSettingsCard(),
        const SizedBox(height: AppSpacing.xxl),
      ],
    );
  }
}
