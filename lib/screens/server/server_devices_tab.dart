import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/repositories/product_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/server_devices_strings.dart';
import '../../models/models.dart';
import '../../services/announcements/order_announcer.dart';
import '../../services/lan/lan_discovery.dart';
import '../../services/printing/label_printer.dart';
import '../../services/printing/printer_service.dart';
import '../../state/branch_state.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/printer_settings_card.dart';
import '../../widgets/station_printers_card.dart';
import '../../widgets/section_header.dart';
import '../customer_display_screen.dart';
import '../study_cafe/study_ai_settings_screen.dart';
import '../study_cafe/study_cameras_screen.dart';

/// تبويب «الأجهزة» في تطبيق سيرفر الشبكة: كل توصيلات الهاردوير في مكان واحد.
/// - طابعة الإيصالات (أجهزة الموظفين بتطبع عليها عن طريق السيرفر)
/// - ملصقات الأسعار ودرج النقود وتجربة الصوت
/// - شاشة الزبون، الكاميرات وتحليلها
/// - اكتشاف الأجهزة على الشبكة، والميزان
class ServerDevicesTab extends StatefulWidget {
  const ServerDevicesTab({super.key});

  @override
  State<ServerDevicesTab> createState() => _ServerDevicesTabState();
}

class _ServerDevicesTabState extends State<ServerDevicesTab> {
  final LanDiscoveryService _discovery = LanDiscoveryService.instance;
  String? _myIp;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _refreshIp();
  }

  Future<void> _refreshIp() async {
    final ip = await _discovery.localIp();
    if (mounted) setState(() => _myIp = ip);
  }

  void _push(Widget screen) {
    Navigator.of(context).push<void>(MaterialPageRoute<void>(builder: (_) => screen));
  }

  Future<void> _toggleDiscovery() async {
    final strings = context.s;
    setState(() => _busy = true);
    try {
      if (_discovery.isRunning) {
        await _discovery.stop();
      } else {
        final name = await context
            .read<SettingsRepository>()
            .getString('app_name', fallback: strings.t('app_name'));
        final ok = await _discovery.start(name: name, port: 8080, role: 'server');
        if (!ok && mounted) {
          showAppSnackBar(context, devicesText(strings, 'dev_discovery_failed'), type: AppSnackType.warning);
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
      await _refreshIp();
    }
  }

  Future<void> _printTags() async {
    final strings = context.s;
    final branchId = context.read<BranchState>().currentBranchId;
    final products = await context.read<ProductRepository>().list(branchId: branchId);
    if (!mounted) return;
    if (products.isEmpty) {
      showAppSnackBar(context, devicesText(strings, 'dev_no_products'), type: AppSnackType.warning);
      return;
    }
    Product selected = products.first;
    var copies = 1;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(devicesText(strings, 'dev_price_tag')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              DropdownButtonFormField<Product>(
                initialValue: selected,
                isExpanded: true,
                items: <DropdownMenuItem<Product>>[
                  for (final product in products)
                    DropdownMenuItem<Product>(value: product, child: Text(product.name)),
                ],
                onChanged: (value) => setDialogState(() => selected = value ?? selected),
                decoration: InputDecoration(labelText: devicesText(strings, 'dev_product')),
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                initialValue: '1',
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: devicesText(strings, 'dev_copies')),
                onChanged: (value) => copies = int.tryParse(value.trim()) ?? 1,
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(strings.t('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(strings.t('print'))),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final storeName = await context
        .read<SettingsRepository>()
        .getString('app_name', fallback: strings.t('app_name'));
    if (!mounted) return;
    final error = await LabelPrinter(context.read<PrinterService>()).printPriceTags(
      product: selected,
      storeName: storeName,
      copies: copies,
    );
    if (!mounted) return;
    showAppSnackBar(
      context,
      error == null ? devicesText(strings, 'dev_sent') : '${devicesText(strings, 'dev_failed')} $error',
      type: error == null ? AppSnackType.success : AppSnackType.warning,
    );
  }

  Future<void> _openDrawer() async {
    final strings = context.s;
    final error = await LabelPrinter(context.read<PrinterService>()).openCashDrawer();
    if (!mounted) return;
    showAppSnackBar(
      context,
      error == null ? devicesText(strings, 'dev_drawer_sent') : '${devicesText(strings, 'dev_failed')} $error',
      type: error == null ? AppSnackType.success : AppSnackType.warning,
    );
  }

  Widget _entry({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final colors = AppColors.of(context);
    return ListTile(
      leading: Icon(icon, color: colors.info),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final muted = Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.muted);
    final peers = _discovery.peers;
    return ListView(
      padding: AppSpacing.pagePadding,
      children: <Widget>[
        SectionHeader(title: devicesText(strings, 'dev_printer_title'), icon: Icons.print_outlined),
        const SizedBox(height: AppSpacing.xs),
        Text(devicesText(strings, 'dev_printer_desc'), style: muted),
        const SizedBox(height: AppSpacing.sm),
        const PrinterSettingsCard(),
        const SizedBox(height: AppSpacing.md),
        const StationPrintersCard(),
        const SizedBox(height: AppSpacing.md),
        AppCard(
          child: Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: <Widget>[
              FilledButton.tonalIcon(
                onPressed: _printTags,
                icon: const Icon(Icons.local_offer_outlined),
                label: Text(devicesText(strings, 'dev_price_tag')),
              ),
              OutlinedButton.icon(
                onPressed: _openDrawer,
                icon: const Icon(Icons.point_of_sale_outlined),
                label: Text(devicesText(strings, 'dev_drawer')),
              ),
              OutlinedButton.icon(
                onPressed: () => OrderAnnouncer.instance.announce(devicesText(strings, 'dev_sound_sample')),
                icon: const Icon(Icons.record_voice_over_outlined),
                label: Text(devicesText(strings, 'dev_sound')),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        SectionHeader(title: devicesText(strings, 'dev_screens_title'), icon: Icons.devices_other),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: <Widget>[
              _entry(
                icon: Icons.monitor_outlined,
                title: devicesText(strings, 'dev_customer_display'),
                subtitle: devicesText(strings, 'dev_customer_display_desc'),
                onTap: () => _push(const CustomerDisplayScreen()),
              ),
              const Divider(height: 1),
              _entry(
                icon: Icons.videocam_outlined,
                title: devicesText(strings, 'dev_cameras'),
                subtitle: devicesText(strings, 'dev_cameras_desc'),
                onTap: () => _push(const StudyCamerasScreen()),
              ),
              const Divider(height: 1),
              _entry(
                icon: Icons.psychology_outlined,
                title: devicesText(strings, 'dev_camera_ai'),
                subtitle: devicesText(strings, 'dev_camera_ai_desc'),
                onTap: () => _push(const StudyAiSettingsScreen()),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        SectionHeader(title: devicesText(strings, 'dev_discovery_title'), icon: Icons.wifi_tethering),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(devicesText(strings, 'dev_discovery_desc'), style: muted),
              const SizedBox(height: AppSpacing.sm),
              Text('${devicesText(strings, 'dev_ip')}: ${_myIp ?? '-'}'),
              Text(
                _discovery.isRunning
                    ? '${devicesText(strings, 'dev_discovery_on')} ${peers.length}'
                    : devicesText(strings, 'dev_discovery_off'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                children: <Widget>[
                  FilledButton.tonalIcon(
                    onPressed: _busy ? null : _toggleDiscovery,
                    icon: Icon(_discovery.isRunning ? Icons.stop : Icons.play_arrow),
                    label: Text(devicesText(
                      strings,
                      _discovery.isRunning ? 'dev_discovery_stop' : 'dev_discovery_start',
                    )),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => setState(() {}),
                    icon: const Icon(Icons.refresh),
                    label: Text(strings.t('refresh')),
                  ),
                ],
              ),
              if (peers.isNotEmpty) ...<Widget>[
                const Divider(height: AppSpacing.lg),
                for (final peer in peers)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      peer.role == 'server' ? Icons.dns_outlined : Icons.devices_other,
                      color: colors.info,
                    ),
                    title: Text(peer.name),
                    subtitle: Text('${peer.host}:${peer.port} • ${peer.role}'),
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        SectionHeader(title: devicesText(strings, 'dev_scale_title'), icon: Icons.scale_outlined),
        const SizedBox(height: AppSpacing.sm),
        AppCard(child: Text(devicesText(strings, 'dev_scale_desc'), style: muted)),
        const SizedBox(height: AppSpacing.xxl),
      ],
    );
  }
}
