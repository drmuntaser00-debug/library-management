import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../data/repositories/restaurant_table_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/lan_strings.dart';
import '../models/models.dart';
import '../screens/orders_screen.dart';
import '../services/export/pdf_table_qr_sheet.dart';
import '../state/lan_server_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'app_card.dart';
import 'app_snackbar.dart';
import 'app_text_field.dart';
import 'primary_button.dart';
import 'secondary_button.dart';

/// بطاقة إعدادات الشبكة المحلية: تشغيل السيرفر، المنفذ، الروابط، طباعة QR، والطلبات.
class LanSettingsCard extends StatefulWidget {
  const LanSettingsCard({super.key});

  @override
  State<LanSettingsCard> createState() => _LanSettingsCardState();
}

class _LanSettingsCardState extends State<LanSettingsCard> {
  final TextEditingController _portController = TextEditingController(text: '8080');
  bool _enabled = false;
  bool _requireToken = true;
  bool _busy = false;
  List<RestaurantTable> _tables = <RestaurantTable>[];

  @override
  void initState() {
    super.initState();
    final state = context.read<LanServerState>();
    _enabled = state.enabled;
    _requireToken = state.requireToken;
    _portController.text = '${state.port}';
    _loadTables();
  }

  @override
  void dispose() {
    _portController.dispose();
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
    final storeName = await context.read<SettingsRepository>().getString('app_name', fallback: strings.t('app_name'));
    final entries = <TableQrEntry>[];
    for (final table in _tables) {
      final url = state.menuUrl(tableId: table.id);
      if (url == null) continue;
      entries.add(TableQrEntry(title: table.displayName, url: url));
    }
    try {
      final bytes = await buildTableQrSheetPdf(strings: strings, storeName: storeName, entries: entries);
      await Printing.layoutPdf(onLayout: (format) async => bytes);
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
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
              ],
            ),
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
                label: lanText(strings, 'lan_print_tables_qr'),
                icon: Icons.qr_code_2,
                onPressed: _printQrSheet,
              ),
              AppSecondaryButton(
                label: lanText(strings, 'lan_open_orders'),
                icon: Icons.receipt_long_outlined,
                onPressed: _openOrders,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
