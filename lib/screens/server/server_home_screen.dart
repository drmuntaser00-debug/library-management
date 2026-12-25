import 'package:flutter/material.dart';

import '../../l10n/app_strings.dart';
import '../../l10n/lan_strings.dart';
import '../../l10n/relay_strings.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/lan_settings_card.dart';
import '../../widgets/printer_settings_card.dart';
import '../../widgets/relay_settings_card.dart';
import '../../widgets/section_header.dart';
import '../../widgets/sync_settings_card.dart';
import '../backup_center_screen.dart';
import '../desktop/server_console_screen.dart';

/// الصفحة الرئيسية لتطبيق «سيرفر الشبكة» الخفيف:
/// 1) السيرفر: مركز المزامنة + منيو الشبكة + البوابة + الأجهزة + QR + حساب السيرفر.
/// 2) التوزيع والشبكة: عقدة التوزيع (Relay) + إعدادات الشبكة والواي فاي.
/// 3) الإعدادات: الطابعة والاتصال والمزامنة.
/// 4) النسخ الاحتياطي.
class ServerHomeScreen extends StatefulWidget {
  const ServerHomeScreen({super.key});

  @override
  State<ServerHomeScreen> createState() => _ServerHomeScreenState();
}

class _ServerHomeScreenState extends State<ServerHomeScreen> {
  int _tab = 0;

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
      ),
      body: SafeArea(
        top: false,
        child: IndexedStack(
          index: _tab,
          children: const <Widget>[
            ServerConsoleScreen(embedded: true),
            _NetworkTab(),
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
          title: Localizations.localeOf(context).languageCode == 'en' ? 'Printer' : 'الطابعة',
          icon: Icons.print_outlined,
        ),
        const SizedBox(height: AppSpacing.sm),
        const PrinterSettingsCard(),
        const SizedBox(height: AppSpacing.xl),
        SectionHeader(
          title: Localizations.localeOf(context).languageCode == 'en' ? 'Cloud sync' : 'المزامنة السحابية',
          icon: Icons.cloud_sync_outlined,
        ),
        const SizedBox(height: AppSpacing.sm),
        const SyncSettingsCard(),
        const SizedBox(height: AppSpacing.xxl),
      ],
    );
  }
}
