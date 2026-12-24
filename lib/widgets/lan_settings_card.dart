import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/repositories/restaurant_table_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/lan_strings.dart';
import '../models/models.dart';
import '../screens/orders_screen.dart';
import '../services/export/export_file_service.dart';
import '../services/export/pdf_table_qr_sheet.dart';
import '../services/export/pdf_wifi_qr_sheet.dart';
import '../services/lan/wifi_qr.dart';
import '../state/lan_server_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'app_card.dart';
import 'app_snackbar.dart';
import 'app_text_field.dart';
import 'app_web_view.dart';
import 'lan_sync_card.dart';
import 'primary_button.dart';
import 'qr_view.dart';
import 'secondary_button.dart';

/// بطاقة إعدادات الشبكة المحلية: تشغيل السيرفر، المنفذ، الروابط، طباعة QR، والطلبات.
class LanSettingsCard extends StatefulWidget {
  const LanSettingsCard({super.key});

  @override
  State<LanSettingsCard> createState() => _LanSettingsCardState();
}

class _LanSettingsCardState extends State<LanSettingsCard> {
  final TextEditingController _portController = TextEditingController(text: '8080');
  final TextEditingController _wifiSsidController = TextEditingController();
  final TextEditingController _wifiPasswordController = TextEditingController();
  bool _enabled = false;
  bool _requireToken = true;
  bool _captivePortal = false;
  bool _busy = false;
  List<RestaurantTable> _tables = <RestaurantTable>[];

  @override
  void initState() {
    super.initState();
    final state = context.read<LanServerState>();
    _enabled = state.enabled;
    _requireToken = state.requireToken;
    _captivePortal = state.captivePortal;
    _portController.text = '${state.port}';
    _wifiSsidController.text = state.wifiSsid;
    _wifiPasswordController.text = state.wifiPassword;
    _loadTables();
  }

  @override
  void dispose() {
    _portController.dispose();
    _wifiSsidController.dispose();
    _wifiPasswordController.dispose();
    super.dispose();
  }

  Future<void> _loadTables() async {
    try {
      final tables = await context.read<RestaurantTableRepository>().list();
      if (!mounted) return;
      setState(() => _tables = tables);
    } catch (_) {}
  }

  Future<void> _save() async {
    final strings = context.s;
    final state = context.read<LanServerState>();
    setState(() => _busy = true);
    final ok = await state.saveConfig(
      enabled: _enabled,
      port: int.tryParse(_portController.text.trim()) ?? 8080,
      requireToken: _requireToken,
      wifiSsid: _wifiSsidController.text,
      wifiPassword: _wifiPasswordController.text,
      captivePortal: _captivePortal,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      showAppSnackBar(context, lanText(strings, 'lan_start_failed'), type: AppSnackType.warning);
    } else {
      showAppSnackBar(context, lanText(strings, 'lan_saved'), type: AppSnackType.success);
    }
  }

  Future<void> _copy(String value) async {
    final strings = context.s;
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    showAppSnackBar(context, lanText(strings, 'lan_copied'), type: AppSnackType.success);
  }

  Future<void> _previewPortal() async {
    final strings = context.s;
    final state = context.read<LanServerState>();
    final url = state.portalUrl();
    if (url == null) return;
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    if (!supportsInAppWebView) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      return;
    }
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => AppWebViewScreen(
          title: lanText(strings, 'lan_portal_preview'),
          url: url,
          openExternalLabel: lanText(strings, 'lan_open_in_browser'),
          onOpenExternal: () {
            launchUrl(uri, mode: LaunchMode.externalApplication);
          },
        ),
      ),
    );
  }

  Future<String> _storeName(AppStrings strings) async {
    return context.read<SettingsRepository>().getString('app_name', fallback: strings.t('app_name'));
  }

  /// ورقة PDF فيها كود QR للاتصال بواي فاي المحل.
  Future<Uint8List?> _buildWifiSheet() async {
    final strings = context.s;
    final ssid = _wifiSsidController.text.trim();
    if (ssid.isEmpty) {
      showAppSnackBar(context, lanText(strings, 'lan_wifi_qr_empty'), type: AppSnackType.warning);
      return null;
    }
    final storeName = await _storeName(strings);
    return buildWifiQrSheetPdf(
      strings: strings,
      storeName: storeName,
      ssid: ssid,
      password: _wifiPasswordController.text,
    );
  }

  Future<void> _printWifiQr() async {
    try {
      final bytes = await _buildWifiSheet();
      if (bytes == null) return;
      await Printing.layoutPdf(onLayout: (format) async => bytes);
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  Future<void> _saveWifiQr() async {
    final strings = context.s;
    try {
      final bytes = await _buildWifiSheet();
      if (bytes == null) return;
      final exportService = context.read<ExportFileService>();
      final path = await exportService.saveBytes(
        fileName: 'wifi_qr_${exportService.timestamp()}.pdf',
        bytes: bytes,
      );
      if (!mounted) return;
      showAppSnackBar(context, '${lanText(strings, 'lan_wifi_qr_saved')}: $path', type: AppSnackType.success);
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  Future<void> _printQrSheet() async {
    final strings = context.s;
    final state = context.read<LanServerState>();
    if (!state.isRunning) {
      showAppSnackBar(context, lanText(strings, 'lan_stopped'), type: AppSnackType.warning);
      return;
    }
    if (_tables.isEmpty) {
      showAppSnackBar(context, lanText(strings, 'lan_no_tables'), type: AppSnackType.warning);
      return;
    }
    final storeName = await _storeName(strings);
    final entries = <TableQrEntry>[];
    for (final table in _tables) {
      final url = state.menuUrl(tableId: table.id);
      if (url == null) continue;
      entries.add(TableQrEntry(title: table.displayName, url: url));
    }
    try {
      final bytes = await buildTableQrSheetPdf(
        strings: strings,
        storeName: storeName,
        entries: entries,
        wifiSsid: _wifiSsidController.text.trim(),
        wifiPassword: _wifiPasswordController.text,
      );
      await Printing.layoutPdf(onLayout: (format) async => bytes);
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  void _showRouterGuide() {
    final strings = context.s;
    final steps = <String>[
      lanText(strings, 'lan_router_guide_step1'),
      lanText(strings, 'lan_router_guide_step2'),
      lanText(strings, 'lan_router_guide_step3'),
      lanText(strings, 'lan_router_guide_step4'),
      lanText(strings, 'lan_router_guide_step5'),
      lanText(strings, 'lan_router_guide_step6'),
    ];
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(lanText(strings, 'lan_router_guide_title')),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (var i = 0; i < steps.length; i++) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text('${i + 1}. ${steps[i]}'),
                ),
              ],
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(strings.t('close')),
          ),
        ],
      ),
    );
  }

  void _openOrders() {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const OrdersScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final state = context.watch<LanServerState>();
    final running = state.isRunning;
    final menuUrl = state.menuUrl();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(lanText(strings, 'lan_desc'), style: TextStyle(color: colors.muted)),
          const SizedBox(height: AppSpacing.sm),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _enabled,
            onChanged: (value) => setState(() => _enabled = value),
            title: Text(lanText(strings, 'lan_enabled')),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _requireToken,
            onChanged: (value) => setState(() => _requireToken = value),
            title: Text(lanText(strings, 'lan_require_token')),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _captivePortal,
            onChanged: (value) => setState(() => _captivePortal = value),
            title: Text(lanText(strings, 'lan_captive_portal')),
            subtitle: Text(
              lanText(strings, 'lan_captive_portal_hint'),
              style: TextStyle(color: colors.muted, fontSize: 12),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          AppTextField(
            controller: _portController,
            label: lanText(strings, 'lan_port'),
            icon: Icons.settings_ethernet,
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: AppSpacing.md),
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  running ? lanText(strings, 'lan_running') : lanText(strings, 'lan_stopped'),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: running ? colors.success : colors.muted,
                  ),
                ),
                if (state.error != null && state.error!.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(lanText(strings, 'lan_start_failed'), style: TextStyle(color: colors.danger, fontSize: 12)),
                ],
                if (running && menuUrl != null) ...<Widget>[
                  const SizedBox(height: 6),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: SelectableText(menuUrl, style: const TextStyle(fontSize: 12)),
                      ),
                      IconButton(
                        tooltip: strings.t('copy'),
                        icon: const Icon(Icons.copy, size: 18),
                        onPressed: () => _copy(menuUrl),
                      ),
                    ],
                  ),
                ],
                if (running && state.captivePortal && state.portalUrl() != null) ...<Widget>[
                  const SizedBox(height: 6),
                  Text(
                    lanText(strings, 'lan_portal_url'),
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: SelectableText(
                          state.portalUrl()!,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      IconButton(
                        tooltip: strings.t('copy'),
                        icon: const Icon(Icons.copy, size: 18),
                        onPressed: () => _copy(state.portalUrl()!),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            lanText(strings, 'lan_wifi_section'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: AppSpacing.sm),
          AppTextField(
            controller: _wifiSsidController,
            label: lanText(strings, 'lan_wifi_ssid'),
            icon: Icons.wifi,
          ),
          const SizedBox(height: AppSpacing.sm),
          AppTextField(
            controller: _wifiPasswordController,
            label: lanText(strings, 'lan_wifi_password'),
            icon: Icons.lock_outline,
          ),
          const SizedBox(height: AppSpacing.sm),
          AnimatedBuilder(
            animation: Listenable.merge(<Listenable>[_wifiSsidController, _wifiPasswordController]),
            builder: (context, _) {
              final payload = WifiQr.payload(
                ssid: _wifiSsidController.text,
                password: _wifiPasswordController.text,
              );
              if (payload.isEmpty) {
                return Text(
                  lanText(strings, 'lan_wifi_qr_hint'),
                  style: TextStyle(color: colors.muted, fontSize: 12),
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  QrCodeView(data: payload, size: 130),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          lanText(strings, 'lan_wifi_qr_preview'),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${lanText(strings, 'lan_wifi_ssid_label')}: ${_wifiSsidController.text.trim()}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        Text(
                          WifiQr.isOpen(_wifiPasswordController.text)
                              ? lanText(strings, 'lan_wifi_open')
                              : '${lanText(strings, 'lan_wifi_password_label')}: ${_wifiPasswordController.text}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          lanText(strings, 'lan_wifi_qr_desc'),
                          style: TextStyle(color: colors.muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: <Widget>[
              AppPrimaryButton(
                label: lanText(strings, 'lan_save'),
                icon: Icons.save_outlined,
                loading: _busy,
                onPressed: state.busy ? null : _save,
              ),
              AppSecondaryButton(
                label: lanText(strings, 'lan_router_guide'),
                icon: Icons.router_outlined,
                onPressed: _showRouterGuide,
              ),
              AppSecondaryButton(
                label: lanText(strings, 'lan_print_tables_qr'),
                icon: Icons.qr_code_2,
                onPressed: _printQrSheet,
              ),
              if (running && state.captivePortal && state.portalUrl() != null)
                AppSecondaryButton(
                  label: lanText(strings, 'lan_portal_preview'),
                  icon: Icons.public_outlined,
                  onPressed: _previewPortal,
                ),
              AppSecondaryButton(
                label: lanText(strings, 'lan_open_orders'),
                icon: Icons.receipt_long_outlined,
                onPressed: _openOrders,
              ),
              AppSecondaryButton(
                label: lanText(strings, 'lan_wifi_qr_print'),
                icon: Icons.print_outlined,
                onPressed: _printWifiQr,
              ),
              AppSecondaryButton(
                label: lanText(strings, 'lan_wifi_qr_save'),
                icon: Icons.picture_as_pdf_outlined,
                onPressed: _saveWifiQr,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          const LanSyncCard(),
        ],
      ),
    );
  }
}
