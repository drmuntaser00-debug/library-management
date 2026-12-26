import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../data/repositories/settings_repository.dart';
import '../../domain/verticals/business_template.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/server_v2_strings.dart';
import '../../services/cloud/cloud_account_service.dart';
import '../../services/cloud/online_services.dart';
import '../../state/lan_sync_state.dart';
import '../../state/app_settings_state.dart';
import '../../state/license_controller.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/lan_settings_card.dart';
import '../../widgets/relay_settings_card.dart';
import '../../widgets/section_header.dart';
import '../../widgets/sync_settings_card.dart';
import '../cloud_account_screen.dart';
import '../licensing/plan_license_screen.dart';
import '../study_cafe/study_ai_settings_screen.dart';
import '../study_cafe/study_cameras_screen.dart';
import 'manager_account_screen.dart';
import 'multi_network_screen.dart';

String _s(BuildContext context, String key, [Map<String, Object> args = const <String, Object>{}]) =>
    serverV2Format(context.s, key, args);

/// خطوات مرقّمة جنب كل حاجة: إزاي تشغّلها.
class ServerHowTo extends StatelessWidget {
  const ServerHowTo({super.key, required this.steps, this.title});

  final List<String> steps;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(top: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(Icons.lightbulb_outline, size: 18),
              const SizedBox(width: AppSpacing.xs),
              Text(title ?? _s(context, 'srv_how_to'), style: theme.textTheme.labelLarge),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          for (var i = 0; i < steps.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('${i + 1}. ${steps[i]}', style: theme.textTheme.bodySmall),
            ),
        ],
      ),
    );
  }
}

Widget _badge(BuildContext context, String text, Color tint) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: tint.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(8)),
      child: Text(text, style: TextStyle(color: tint, fontWeight: FontWeight.w700, fontSize: 12)),
    );

// ---------------- الشبكة والكابل (أوفلاين) ----------------

/// نوع الوصلة حسب اسم الواجهة في النظام.
String connectionKindOf(String interfaceName) {
  final n = interfaceName.toLowerCase();
  if (n.contains('rndis') || n.contains('usb') || n.contains('ncm') || n.startsWith('bnep')) return 'usb';
  if (n.startsWith('wl') || n.contains('wi-fi') || n.contains('wifi') || n.contains('wireless') || n.startsWith('ap')) return 'wifi';
  if (n.startsWith('eth') || n.startsWith('en') || n.contains('ethernet') || n.contains('local area') || n.startsWith('eno') || n.startsWith('enp')) {
    return 'cable';
  }
  return 'other';
}

class ServerNetworkTab extends StatefulWidget {
  const ServerNetworkTab({super.key});

  @override
  State<ServerNetworkTab> createState() => _ServerNetworkTabState();
}

class _ServerNetworkTabState extends State<ServerNetworkTab> {
  List<({String name, String kind, String ip})> _links = const <({String name, String kind, String ip})>[];
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _scan();
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => _scan());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _scan() async {
    try {
      final list = await NetworkInterface.list(type: InternetAddressType.IPv4, includeLoopback: false);
      final out = <({String name, String kind, String ip})>[
        for (final iface in list)
          for (final a in iface.addresses)
            if (!a.isLoopback && !a.address.startsWith('169.254.')) (name: iface.name, kind: connectionKindOf(iface.name), ip: a.address),
      ];
      if (mounted) setState(() => _links = out);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final hub = context.read<LanSyncState>().hub;
    final port = hub.isRunning ? hub.port : 8090;
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    return ListView(
      padding: AppSpacing.pagePadding,
      children: <Widget>[
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(Icons.wifi_off_outlined, color: colors.success),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(child: Text(_s(context, 'srv_offline_title'), style: theme.textTheme.titleMedium)),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(_s(context, 'srv_offline_body'), style: theme.textTheme.bodySmall),
              ServerHowTo(
                title: _s(context, 'srv_start_title'),
                steps: <String>[
                  _s(context, 'srv_start_1'),
                  _s(context, 'srv_start_2'),
                  _s(context, 'srv_start_3'),
                  _s(context, 'srv_start_4'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        SectionHeader(title: _s(context, 'srv_links_title'), icon: Icons.settings_ethernet),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(_s(context, 'srv_links_body'), style: theme.textTheme.bodySmall),
              const SizedBox(height: AppSpacing.sm),
              if (_links.isEmpty)
                Text(_s(context, 'srv_links_none'), style: TextStyle(color: colors.warning))
              else
                for (final l in _links)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(switch (l.kind) {
                      'cable' => Icons.settings_ethernet,
                      'usb' => Icons.usb,
                      'wifi' => Icons.wifi,
                      _ => Icons.lan_outlined,
                    }),
                    title: Text('${l.ip}:$port', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${_s(context, 'srv_kind_${l.kind}')} · ${l.name}'),
                    trailing: IconButton(
                      tooltip: _s(context, 'srv_copy'),
                      icon: const Icon(Icons.copy, size: 18),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: '${l.ip}:$port'));
                        if (context.mounted) showAppSnackBar(context, _s(context, 'srv_copied'), type: AppSnackType.success);
                      },
                    ),
                  ),
              Text(_s(context, 'srv_links_type_hint'), style: theme.textTheme.bodySmall),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _MethodCard(
          icon: Icons.wifi,
          title: _s(context, 'srv_m_wifi'),
          body: _s(context, 'srv_m_wifi_body'),
          steps: <String>[_s(context, 'srv_m_wifi_1'), _s(context, 'srv_m_wifi_2'), _s(context, 'srv_m_wifi_3')],
        ),
        _MethodCard(
          icon: Icons.settings_ethernet,
          title: _s(context, 'srv_m_cable'),
          body: _s(context, 'srv_m_cable_body'),
          steps: <String>[_s(context, 'srv_m_cable_1'), _s(context, 'srv_m_cable_2'), _s(context, 'srv_m_cable_3'), _s(context, 'srv_m_cable_4')],
        ),
        _MethodCard(
          icon: Icons.usb,
          title: _s(context, 'srv_m_usb'),
          body: _s(context, 'srv_m_usb_body'),
          steps: <String>[_s(context, 'srv_m_usb_1'), _s(context, 'srv_m_usb_2'), _s(context, 'srv_m_usb_3')],
        ),
        _MethodCard(
          icon: Icons.phone_iphone,
          title: _s(context, 'srv_m_iphone'),
          body: _s(context, 'srv_m_iphone_body'),
          steps: <String>[_s(context, 'srv_m_iphone_1'), _s(context, 'srv_m_iphone_2'), _s(context, 'srv_m_iphone_3'), _s(context, 'srv_m_iphone_4')],
        ),
        const SizedBox(height: AppSpacing.lg),
        SectionHeader(title: _s(context, 'srv_lan_services'), icon: Icons.wifi_tethering),
        const SizedBox(height: AppSpacing.sm),
        Text(_s(context, 'srv_lan_services_body'), style: theme.textTheme.bodySmall),
        const SizedBox(height: AppSpacing.sm),
        const LanSettingsCard(),
        const SizedBox(height: AppSpacing.lg),
        SectionHeader(title: _s(context, 'srv_relay_title'), icon: Icons.cell_tower_outlined),
        const SizedBox(height: AppSpacing.sm),
        ServerHowTo(steps: <String>[_s(context, 'srv_relay_1'), _s(context, 'srv_relay_2')]),
        const SizedBox(height: AppSpacing.sm),
        const RelaySettingsCard(),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          padding: EdgeInsets.zero,
          child: ListTile(
            leading: const Icon(Icons.lan_outlined),
            title: Text(_s(context, 'srv_multi_net'), style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(_s(context, 'srv_multi_net_body')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MultiNetworkScreen())),
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),
      ],
    );
  }
}

class _MethodCard extends StatelessWidget {
  const _MethodCard({required this.icon, required this.title, required this.body, required this.steps});

  final IconData icon;
  final String title;
  final String body;
  final List<String> steps;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: AppCard(
        padding: EdgeInsets.zero,
        child: ExpansionTile(
          leading: Icon(icon),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(body, maxLines: 2, overflow: TextOverflow.ellipsis),
          childrenPadding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
          children: <Widget>[ServerHowTo(steps: steps)],
        ),
      ),
    );
  }
}

// ---------------- المحل والحسابات (أوفلاين) ----------------

class ServerShopTab extends StatefulWidget {
  const ServerShopTab({super.key});

  @override
  State<ServerShopTab> createState() => _ServerShopTabState();
}

class _ServerShopTabState extends State<ServerShopTab> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _address = TextEditingController();
  final TextEditingController _currency = TextEditingController();
  String _business = '';
  bool _loaded = false;

  /// الأنشطة اللي ليها تطبيق مصمم ليها، والباقي بعدها.
  static const List<String> _featured = <String>['clinic', 'restaurant', 'study_cafe'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    _currency.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final s = context.read<SettingsRepository>();
    final values = await s.getAll();
    if (!mounted) return;
    setState(() {
      _name.text = values['app_name'] ?? '';
      _phone.text = values['shop_phone'] ?? '';
      _address.text = values['shop_address'] ?? '';
      _currency.text = values['currency'] ?? '';
      _business = values[kBusinessTypeSetting] ?? '';
      _loaded = true;
    });
  }

  Future<void> _save() async {
    final s = context.read<SettingsRepository>();
    await s.setValues(<String, String>{
      'app_name': _name.text.trim(),
      'shop_phone': _phone.text.trim(),
      'shop_address': _address.text.trim(),
      if (_currency.text.trim().isNotEmpty) 'currency': _currency.text.trim(),
      if (_business.isNotEmpty) kBusinessTypeSetting: _business,
    });
    if (_business.isNotEmpty && mounted) await context.read<AppSettingsState>().setBusiness(_business);
    if (mounted) showAppSnackBar(context, _s(context, 'srv_shop_saved'), type: AppSnackType.success);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final english = identical(context.s, AppStringsEn);
    final templates = <BusinessTemplate>[
      for (final id in _featured) BusinessTemplate.byId(id),
      for (final t in BusinessTemplate.all)
        if (!_featured.contains(t.id)) t,
    ];
    if (!_loaded) return const Center(child: CircularProgressIndicator());
    return ListView(
      padding: AppSpacing.pagePadding,
      children: <Widget>[
        SectionHeader(title: _s(context, 'srv_shop_title'), icon: Icons.storefront_outlined),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(_s(context, 'srv_shop_body'), style: theme.textTheme.bodySmall),
              const SizedBox(height: AppSpacing.md),
              TextField(controller: _name, decoration: InputDecoration(labelText: _s(context, 'srv_shop_name'))),
              const SizedBox(height: AppSpacing.sm),
              TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: _s(context, 'srv_shop_phone'))),
              const SizedBox(height: AppSpacing.sm),
              TextField(controller: _address, decoration: InputDecoration(labelText: _s(context, 'srv_shop_address'))),
              const SizedBox(height: AppSpacing.sm),
              TextField(controller: _currency, decoration: InputDecoration(labelText: _s(context, 'srv_shop_currency'), hintText: _s(context, 'srv_shop_currency_hint'))),
              const SizedBox(height: AppSpacing.sm),
              DropdownButtonFormField<String>(
                value: _business.isEmpty ? null : _business,
                isExpanded: true,
                decoration: InputDecoration(labelText: _s(context, 'srv_shop_activity'), helperText: _s(context, 'srv_shop_activity_hint')),
                items: <DropdownMenuItem<String>>[
                  for (final t in templates) DropdownMenuItem<String>(value: t.id, child: Text(english ? t.labelEn : t.labelAr)),
                ],
                onChanged: (v) => setState(() => _business = v ?? _business),
              ),
              const SizedBox(height: AppSpacing.md),
              FilledButton.icon(onPressed: _save, icon: const Icon(Icons.save_outlined), label: Text(MaterialLocalizations.of(context).saveButtonLabel)),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        SectionHeader(title: _s(context, 'srv_accounts_title'), icon: Icons.manage_accounts_outlined),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(_s(context, 'srv_accounts_body'), style: theme.textTheme.bodySmall),
              ServerHowTo(steps: <String>[
                _s(context, 'srv_accounts_1'),
                _s(context, 'srv_accounts_2'),
                _s(context, 'srv_accounts_3'),
                _s(context, 'srv_accounts_4'),
              ]),
              const SizedBox(height: AppSpacing.sm),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ManagerAccountScreen())),
                icon: const Icon(Icons.admin_panel_settings_outlined),
                label: Text(_s(context, 'srv_manager_account')),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),
      ],
    );
  }
}

// ---------------- خدمات الإنترنت (منفصلة) ----------------

class ServerOnlineTab extends StatefulWidget {
  const ServerOnlineTab({super.key});

  @override
  State<ServerOnlineTab> createState() => _ServerOnlineTabState();
}

class _ServerOnlineTabState extends State<ServerOnlineTab> {
  bool? _online;
  bool _cloudSync = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _check();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _check());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    final online = await OnlineServices.internetAvailable();
    if (!mounted) return;
    final sync = await OnlineServices.cloudSyncOn(context.read<SettingsRepository>());
    if (mounted) {
      setState(() {
        _online = online;
        _cloudSync = sync;
      });
    }
  }

  void _open(Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    final cloud = context.watch<CloudAccountService>();
    final license = context.watch<LicenseController>();
    final online = _online;
    Widget service({
      required IconData icon,
      required String title,
      required String status,
      required Color statusColor,
      required String body,
      required List<String> steps,
      Widget? action,
    }) {
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
        child: AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(icon),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(child: Text(title, style: theme.textTheme.titleSmall)),
                  _badge(context, status, statusColor),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(body, style: theme.textTheme.bodySmall),
              ServerHowTo(steps: steps),
              if (action != null) ...<Widget>[const SizedBox(height: AppSpacing.sm), action],
            ],
          ),
        ),
      );
    }

    final noNet = online == false;
    return RefreshIndicator(
      onRefresh: _check,
      child: ListView(
        padding: AppSpacing.pagePadding,
        children: <Widget>[
          AppCard(
            child: Row(
              children: <Widget>[
                Icon(online == null ? Icons.sync : (online ? Icons.public : Icons.public_off), color: online == true ? colors.success : colors.warning),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        online == null ? _s(context, 'srv_net_checking') : (online ? _s(context, 'srv_net_on') : _s(context, 'srv_net_off')),
                        style: theme.textTheme.titleSmall,
                      ),
                      Text(_s(context, 'srv_net_body'), style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          service(
            icon: Icons.verified_outlined,
            title: _s(context, 'srv_on_license'),
            status: license.isLocked ? _s(context, 'srv_st_needs_action') : _s(context, 'srv_st_active'),
            statusColor: license.isLocked ? colors.warning : colors.success,
            body: _s(context, 'srv_on_license_body'),
            steps: <String>[_s(context, 'srv_on_license_1'), _s(context, 'srv_on_license_2')],
            action: OutlinedButton(onPressed: () => _open(const PlanLicenseScreen()), child: Text(_s(context, 'srv_open'))),
          ),
          service(
            icon: Icons.account_circle_outlined,
            title: _s(context, 'srv_on_cloud'),
            status: cloud.isSignedIn ? _s(context, 'srv_st_linked') : _s(context, 'srv_st_not_linked'),
            statusColor: cloud.isSignedIn ? colors.success : colors.muted,
            body: _s(context, 'srv_on_cloud_body'),
            steps: <String>[_s(context, 'srv_on_cloud_1'), _s(context, 'srv_on_cloud_2')],
            action: OutlinedButton(onPressed: () => _open(const CloudAccountScreen()), child: Text(_s(context, 'srv_open'))),
          ),
          service(
            icon: Icons.cloud_sync_outlined,
            title: _s(context, 'srv_on_backup'),
            status: !_cloudSync
                ? _s(context, 'srv_st_off')
                : (noNet ? _s(context, 'srv_st_paused') : (cloud.isSignedIn ? _s(context, 'srv_st_on') : _s(context, 'srv_st_needs_account'))),
            statusColor: !_cloudSync ? colors.muted : (noNet || !cloud.isSignedIn ? colors.warning : colors.success),
            body: _s(context, 'srv_on_backup_body'),
            steps: <String>[_s(context, 'srv_on_backup_1'), _s(context, 'srv_on_backup_2'), _s(context, 'srv_on_backup_3')],
            action: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _cloudSync,
              title: Text(_s(context, 'srv_on_backup_switch')),
              subtitle: Text(_s(context, 'srv_on_backup_medical')),
              onChanged: (v) async {
                await OnlineServices.setCloudSync(context.read<SettingsRepository>(), v);
                await _check();
              },
            ),
          ),
          service(
            icon: Icons.shopping_bag_outlined,
            title: _s(context, 'srv_on_store'),
            status: cloud.isSignedIn ? (noNet ? _s(context, 'srv_st_paused') : _s(context, 'srv_st_ready')) : _s(context, 'srv_st_needs_account'),
            statusColor: cloud.isSignedIn && !noNet ? colors.success : colors.muted,
            body: _s(context, 'srv_on_store_body'),
            steps: <String>[_s(context, 'srv_on_store_1'), _s(context, 'srv_on_store_2'), _s(context, 'srv_on_store_3')],
          ),
          service(
            icon: Icons.videocam_outlined,
            title: _s(context, 'srv_on_cameras'),
            status: noNet ? _s(context, 'srv_st_local_only') : _s(context, 'srv_st_ready'),
            statusColor: noNet ? colors.warning : colors.success,
            body: _s(context, 'srv_on_cameras_body'),
            steps: <String>[_s(context, 'srv_on_cameras_1'), _s(context, 'srv_on_cameras_2')],
            action: OutlinedButton(onPressed: () => _open(const StudyCamerasScreen()), child: Text(_s(context, 'srv_open'))),
          ),
          service(
            icon: Icons.auto_awesome_outlined,
            title: _s(context, 'srv_on_ai'),
            status: noNet ? _s(context, 'srv_st_paused') : _s(context, 'srv_st_setup'),
            statusColor: noNet ? colors.warning : colors.muted,
            body: _s(context, 'srv_on_ai_body'),
            steps: <String>[_s(context, 'srv_on_ai_1'), _s(context, 'srv_on_ai_2')],
            action: OutlinedButton(onPressed: () => _open(const StudyAiSettingsScreen()), child: Text(_s(context, 'srv_open'))),
          ),
          service(
            icon: Icons.system_update_alt,
            title: _s(context, 'srv_on_updates'),
            status: noNet ? _s(context, 'srv_st_paused') : _s(context, 'srv_st_ready'),
            statusColor: noNet ? colors.warning : colors.success,
            body: _s(context, 'srv_on_updates_body'),
            steps: <String>[_s(context, 'srv_on_updates_1')],
          ),
          AppCard(
            padding: EdgeInsets.zero,
            child: ExpansionTile(
              leading: const Icon(Icons.dns_outlined),
              title: Text(_s(context, 'srv_on_custom'), style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(_s(context, 'srv_on_custom_body')),
              childrenPadding: const EdgeInsets.all(AppSpacing.sm),
              children: const <Widget>[SyncSettingsCard()],
            ),
          ),
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }
}
