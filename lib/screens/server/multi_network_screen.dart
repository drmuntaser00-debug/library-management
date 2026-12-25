import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../data/repositories/settings_repository.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/multi_network_strings.dart';
import '../../services/network/floor_qr_store.dart';
import '../../services/network/network_access_policy.dart';
import '../../services/network/network_diagnostics.dart';
import '../../services/sync/hub_join_link.dart';
import '../../state/lan_sync_state.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/primary_button.dart';
import '../../widgets/qr_view.dart';
import '../../widgets/section_header.dart';
import 'multi_network_guide_screen.dart';

/// شاشة «الشبكات والطوابق»: فحص الشبكات و Double NAT، قائمة الأجهزة المسموحة
/// (نطاقات/شبكات)، وQR ربط لكل طابق/شبكة مع دليل التوصيل.
class MultiNetworkScreen extends StatefulWidget {
  const MultiNetworkScreen({super.key});

  @override
  State<MultiNetworkScreen> createState() => _MultiNetworkScreenState();
}

class _MultiNetworkScreenState extends State<MultiNetworkScreen> {
  final TextEditingController _allowlistController = TextEditingController();
  final TextEditingController _floorNameController = TextEditingController();
  final TextEditingController _floorAddressController = TextEditingController();
  List<FloorQrEntry> _floors = <FloorQrEntry>[];
  NetworkScanResult? _scan;
  List<String> _candidates = <String>[];
  bool _loading = true;
  bool _scanning = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _allowlistController.dispose();
    _floorNameController.dispose();
    _floorAddressController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final settings = context.read<SettingsRepository>();
    try {
      final allowlist = await settings.getString(NetworkAccessPolicy.settingKey, fallback: '');
      final floors = await FloorQrStore(settings).load();
      if (!mounted) return;
      setState(() {
        _allowlistController.text = allowlist;
        _floors = floors;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _runScan() async {
    if (_scanning) return;
    setState(() => _scanning = true);
    try {
      final result = await NetworkDiagnostics.scan();
      final addresses = <String>[
        for (final iface in result.interfaces) ...iface.addresses,
      ];
      final candidates = NetworkDiagnostics.subnetCandidates(addresses);
      if (!mounted) return;
      setState(() {
        _scan = result;
        _candidates = candidates;
        _scanning = false;
      });
    } catch (_) {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _saveAllowlist() async {
    if (_saving) return;
    final strings = context.s;
    final settings = context.read<SettingsRepository>();
    setState(() => _saving = true);
    try {
      await settings.setValue(
        NetworkAccessPolicy.settingKey,
        _allowlistController.text.trim(),
      );
      if (!mounted) return;
      showAppSnackBar(
        context,
        multiNetworkText(strings, 'mn_allow_saved'),
        type: AppSnackType.success,
      );
    } catch (_) {
      if (mounted) {
        showAppSnackBar(
          context,
          multiNetworkText(strings, 'mn_save_failed'),
          type: AppSnackType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _appendSubnet(String subnet) {
    final current = _allowlistController.text.trim();
    final parts = current
        .split(RegExp(r'[,;\s]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (!parts.contains(subnet)) parts.add(subnet);
    _allowlistController.text = parts.join(', ');
  }

  String _normalizeAddress(String raw) {
    var text = raw.trim();
    if (text.isEmpty) return '';
    if (!text.contains('://')) text = 'http://$text';
    final uri = Uri.tryParse(text);
    if (uri == null || uri.host.isEmpty) return '';
    if (uri.scheme != 'http' && uri.scheme != 'https') return '';
    final base = Uri(
      scheme: uri.scheme,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
    );
    return base.toString().replaceAll(RegExp(r'/+$'), '');
  }

  Future<void> _addFloor() async {
    final strings = context.s;
    final store = FloorQrStore(context.read<SettingsRepository>());
    final name = _floorNameController.text.trim();
    final address = _normalizeAddress(_floorAddressController.text);
    if (name.isEmpty || address.isEmpty) {
      showAppSnackBar(
        context,
        multiNetworkText(strings, 'mn_need_address'),
        type: AppSnackType.warning,
      );
      return;
    }
    try {
      final floors = await store.add(FloorQrEntry(name: name, address: address));
      if (!mounted) return;
      _floorNameController.clear();
      _floorAddressController.clear();
      setState(() => _floors = floors);
      showAppSnackBar(
        context,
        multiNetworkText(strings, 'mn_floor_saved'),
        type: AppSnackType.success,
      );
    } catch (_) {
      if (mounted) {
        showAppSnackBar(
          context,
          multiNetworkText(strings, 'mn_save_failed'),
          type: AppSnackType.error,
        );
      }
    }
  }

  Future<void> _removeFloor(FloorQrEntry floor) async {
    final strings = context.s;
    final store = FloorQrStore(context.read<SettingsRepository>());
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(multiNetworkFormat(
          strings,
          'mn_floor_delete_confirm',
          <String, Object>{'name': floor.name},
        )),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(strings.t('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(multiNetworkText(strings, 'mn_floor_delete')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final floors = await store.remove(floor.name);
    if (!mounted) return;
    setState(() => _floors = floors);
    showAppSnackBar(
      context,
      multiNetworkText(strings, 'mn_floor_removed'),
      type: AppSnackType.success,
    );
  }

  Future<void> _copy(String value) async {
    final strings = context.s;
    if (value.trim().isEmpty) return;
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    showAppSnackBar(
      context,
      multiNetworkText(strings, 'mn_copied'),
      type: AppSnackType.success,
    );
  }

  String _kindLabel(AppStrings strings, NetworkInterfaceKind kind) {
    switch (kind) {
      case NetworkInterfaceKind.wifi:
        return multiNetworkText(strings, 'mn_iface_wifi');
      case NetworkInterfaceKind.ethernet:
        return multiNetworkText(strings, 'mn_iface_ethernet');
      case NetworkInterfaceKind.hotspot:
        return multiNetworkText(strings, 'mn_iface_hotspot');
      case NetworkInterfaceKind.vpn:
        return multiNetworkText(strings, 'mn_iface_vpn');
      case NetworkInterfaceKind.other:
        return multiNetworkText(strings, 'mn_iface_other');
    }
  }

  IconData _kindIcon(NetworkInterfaceKind kind) {
    switch (kind) {
      case NetworkInterfaceKind.wifi:
        return Icons.wifi;
      case NetworkInterfaceKind.ethernet:
        return Icons.settings_ethernet;
      case NetworkInterfaceKind.hotspot:
        return Icons.wifi_tethering;
      case NetworkInterfaceKind.vpn:
        return Icons.vpn_lock_outlined;
      case NetworkInterfaceKind.other:
        return Icons.lan_outlined;
    }
  }

  String _findingText(AppStrings strings, DoubleNatFinding finding) {
    switch (finding.reason) {
      case DoubleNatReason.hotspotOverUpstream:
        return multiNetworkText(strings, 'mn_issue_hotspot');
      case DoubleNatReason.gatewayOutsideSubnet:
        return multiNetworkFormat(
          strings,
          'mn_issue_gateway',
          <String, Object>{'detail': finding.detail},
        );
      case DoubleNatReason.multiplePrivateGateways:
        return multiNetworkFormat(
          strings,
          'mn_issue_multi_gateway',
          <String, Object>{'detail': finding.detail},
        );
    }
  }

  Widget _warningBox(AppColors colors, String text) {
    return Container(
      margin: const EdgeInsets.only(top: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: colors.warning.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
      ),
      child: Text(text, style: TextStyle(color: colors.muted, fontSize: 12)),
    );
  }

  List<Widget> _scanWidgets(BuildContext context, AppStrings strings, AppColors colors) {
    final scan = _scan!;
    final widgets = <Widget>[const SizedBox(height: AppSpacing.md)];
    widgets.add(Text(
      multiNetworkText(strings, 'mn_interfaces_title'),
      style: const TextStyle(fontWeight: FontWeight.w700),
    ));
    if (scan.interfaces.isEmpty) {
      widgets.add(Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xs),
        child: Text(
          multiNetworkText(strings, 'mn_interfaces_empty'),
          style: TextStyle(color: colors.muted, fontSize: 12.5),
        ),
      ));
    }
    for (final iface in scan.interfaces) {
      widgets.add(Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm),
        child: Row(
          children: <Widget>[
            Icon(_kindIcon(iface.kind), size: 18, color: colors.info),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '${iface.name} • ${_kindLabel(strings, iface.kind)}',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  Text(
                    iface.addresses.join(', '),
                    style: TextStyle(color: colors.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ));
    }
    for (final finding in scan.findings) {
      widgets.add(_warningBox(colors, _findingText(strings, finding)));
    }
    if (scan.discoveredHubs.isNotEmpty) {
      widgets.add(Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm),
        child: Text(
          multiNetworkFormat(strings, 'mn_hubs_found', <String, Object>{
            'count': scan.discoveredHubs.length,
          }),
          style: const TextStyle(fontSize: 12.5),
        ),
      ));
      for (final hub in scan.discoveredHubs) {
        widgets.add(Text(hub, style: TextStyle(color: colors.muted, fontSize: 12)));
      }
    } else {
      widgets.add(Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm),
        child: Text(
          multiNetworkText(strings, 'mn_hubs_none'),
          style: TextStyle(color: colors.muted, fontSize: 12.5),
        ),
      ));
    }
    if (scan.openPorts.isNotEmpty) {
      widgets.add(Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xs),
        child: Text(
          multiNetworkFormat(strings, 'mn_open_ports', <String, Object>{
            'list': scan.openPorts.join(', '),
          }),
          style: TextStyle(color: colors.muted, fontSize: 12),
        ),
      ));
    }
    if (scan.isolationSuspected) {
      widgets.add(_warningBox(colors, multiNetworkText(strings, 'mn_isolation')));
    }
    return widgets;
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final pin = context.watch<LanSyncState>().token;
    return Scaffold(
      appBar: AppBar(title: Text(multiNetworkText(strings, 'mn_title'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: AppSpacing.pagePadding,
              children: <Widget>[
                AppCard(
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.menu_book_outlined),
                    title: Text(
                      multiNetworkText(strings, 'mn_guide'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const MultiNetworkGuideScreen(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                SectionHeader(
                  title: multiNetworkText(strings, 'mn_scan_title'),
                  icon: Icons.radar,
                ),
                const SizedBox(height: AppSpacing.sm),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      AppPrimaryButton(
                        label: _scanning
                            ? multiNetworkText(strings, 'mn_scanning')
                            : multiNetworkText(strings, 'mn_scan_button'),
                        icon: Icons.radar,
                        expanded: true,
                        onPressed: _scanning ? null : _runScan,
                      ),
                      if (_scan != null) ..._scanWidgets(context, strings, colors),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                SectionHeader(
                  title: multiNetworkText(strings, 'mn_allow_title'),
                  icon: Icons.verified_user_outlined,
                ),
                const SizedBox(height: AppSpacing.sm),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text(
                        multiNetworkText(strings, 'mn_allow_desc'),
                        style: TextStyle(color: colors.muted, fontSize: 12.5),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      TextField(
                        controller: _allowlistController,
                        decoration: InputDecoration(
                          labelText: multiNetworkText(strings, 'mn_allow_title'),
                          hintText: multiNetworkText(strings, 'mn_allow_hint'),
                        ),
                      ),
                      if (_candidates.isNotEmpty) ...<Widget>[
                        const SizedBox(height: AppSpacing.sm),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: <Widget>[
                            for (final subnet in _candidates)
                              ActionChip(
                                label: Text(multiNetworkFormat(
                                  strings,
                                  'mn_allow_use_iface',
                                  <String, Object>{'subnet': subnet},
                                )),
                                onPressed: () => setState(() => _appendSubnet(subnet)),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: AppSpacing.sm),
                      AppPrimaryButton(
                        label: multiNetworkText(strings, 'mn_allow_save'),
                        icon: Icons.save_outlined,
                        expanded: true,
                        loading: _saving,
                        onPressed: _saving ? null : _saveAllowlist,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                SectionHeader(
                  title: multiNetworkText(strings, 'mn_floors_title'),
                  icon: Icons.qr_code_2,
                ),
                const SizedBox(height: AppSpacing.sm),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text(
                        multiNetworkText(strings, 'mn_floors_desc'),
                        style: TextStyle(color: colors.muted, fontSize: 12.5),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      TextField(
                        controller: _floorNameController,
                        decoration: InputDecoration(
                          labelText: multiNetworkText(strings, 'mn_floor_name'),
                          hintText: multiNetworkText(strings, 'mn_floor_name_hint'),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      TextField(
                        controller: _floorAddressController,
                        keyboardType: TextInputType.url,
                        decoration: InputDecoration(
                          labelText: multiNetworkText(strings, 'mn_floor_address'),
                          hintText: multiNetworkText(strings, 'mn_floor_address_hint'),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      AppPrimaryButton(
                        label: multiNetworkText(strings, 'mn_floor_add'),
                        icon: Icons.add,
                        expanded: true,
                        onPressed: _addFloor,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                if (_floors.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
                    child: Text(
                      multiNetworkText(strings, 'mn_floors_empty'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colors.muted),
                    ),
                  ),
                for (final floor in _floors)
                  AppCard(
                    margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    floor.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15,
                                    ),
                                  ),
                                  Text(
                                    floor.address,
                                    style: TextStyle(color: colors.muted, fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: multiNetworkText(strings, 'mn_floor_delete'),
                              icon: Icon(Icons.delete_outline, color: colors.danger),
                              onPressed: () => _removeFloor(floor),
                            ),
                          ],
                        ),
                        if (pin.trim().isNotEmpty) ...<Widget>[
                          const SizedBox(height: AppSpacing.sm),
                          Center(
                            child: QrCodeView(
                              data: buildHubJoinUrl(floor.address, pin),
                              size: 140,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            multiNetworkFormat(
                              strings,
                              'mn_join_hint',
                              <String, Object>{'pin': pin},
                            ),
                            textAlign: TextAlign.center,
                            style: TextStyle(color: colors.muted, fontSize: 11.5),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                        ] else
                          Padding(
                            padding: const EdgeInsets.only(top: AppSpacing.xs),
                            child: Text(
                              multiNetworkText(strings, 'mn_no_pin'),
                              style: TextStyle(color: colors.warning, fontSize: 12),
                            ),
                          ),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton.icon(
                            onPressed: () => _copy(buildHubJoinUrl(floor.address, pin)),
                            icon: const Icon(Icons.copy, size: 16),
                            label: Text(multiNetworkText(strings, 'mn_copy')),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: AppSpacing.xxl),
              ],
            ),
    );
  }
}
