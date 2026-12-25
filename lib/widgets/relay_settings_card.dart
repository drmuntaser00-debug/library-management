import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../l10n/relay_strings.dart';
import '../state/relay_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import 'app_card.dart';
import 'app_snackbar.dart';
import 'primary_button.dart';
import 'qr_view.dart';

/// بطاقة «عقدة توزيع (Relay)»: تبديل تشغيل/إيقاف (متوقف افتراضيًا)، العنوان
/// والـ PIN وكود QR للأجهزة القريبة، وحالة الاتصال بالسيرفر الرئيسي والطابور.
class RelaySettingsCard extends StatefulWidget {
  const RelaySettingsCard({super.key});

  @override
  State<RelaySettingsCard> createState() => _RelaySettingsCardState();
}

class _RelaySettingsCardState extends State<RelaySettingsCard> {
  Future<void> _copy(String value) async {
    final strings = context.s;
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    showAppSnackBar(context, relayText(strings, 'relay_copied'), type: AppSnackType.success);
  }

  Future<void> _toggle(RelayState state, bool value) async {
    final strings = context.s;
    final ok = await state.setEnabled(value);
    if (!mounted) return;
    if (value && !ok) {
      showAppSnackBar(
        context,
        state.error ?? relayText(strings, 'relay_start_failed'),
        type: AppSnackType.error,
      );
      return;
    }
    showAppSnackBar(context, relayText(strings, 'relay_saved'), type: AppSnackType.success);
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final state = context.watch<RelayState>();
    final address = state.url;
    final token = state.token;
    final status = !state.running
        ? relayText(strings, 'relay_stopped')
        : (!state.upstreamConfigured
            ? relayText(strings, 'relay_not_configured')
            : (state.online
                ? relayText(strings, 'relay_online')
                : relayText(strings, 'relay_offline')));
    final statusColor = !state.running
        ? colors.muted
        : (state.online ? colors.success : colors.warning);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: state.enabled,
            onChanged: state.busy ? null : (value) => _toggle(state, value),
            title: Text(
              relayText(strings, 'relay_enable'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          Text(
            relayText(strings, 'relay_desc'),
            style: TextStyle(color: colors.muted, fontSize: 12.5),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: <Widget>[
              Icon(
                state.running ? Icons.cell_tower_outlined : Icons.portable_wifi_off_outlined,
                size: 18,
                color: statusColor,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  status,
                  style: TextStyle(fontWeight: FontWeight.w700, color: statusColor, fontSize: 12.5),
                ),
              ),
            ],
          ),
          if (state.error != null && state.error!.isNotEmpty) ...<Widget>[
            const SizedBox(height: 4),
            Text(state.error!, style: TextStyle(color: colors.danger, fontSize: 12)),
          ],
          if (state.running && address != null) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            _valueRow(
              context,
              label: relayText(strings, 'relay_url'),
              value: address,
              onCopy: () => _copy(address),
            ),
            _valueRow(
              context,
              label: relayText(strings, 'relay_pin'),
              value: token,
              onCopy: () => _copy(token),
            ),
            const SizedBox(height: AppSpacing.sm),
            Center(
              child: QrCodeView(
                data: jsonEncode(<String, dynamic>{
                  'hub': address,
                  'pin': token,
                  'relay': true,
                }),
                size: 160,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              relayText(strings, 'relay_qr_hint'),
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.muted, fontSize: 11.5),
            ),
            if (state.menuUrl != null && state.menuUrl!.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              _valueRow(
                context,
                label: relayText(strings, 'relay_menu_url'),
                value: state.menuUrl!,
                onCopy: () => _copy(state.menuUrl!),
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            Text(
              relayFormat(strings, 'relay_downstream', <String, Object>{'count': state.downstream}),
              style: TextStyle(color: colors.muted, fontSize: 12),
            ),
            Text(
              relayFormat(strings, 'relay_pending', <String, Object>{'count': state.pending}),
              style: TextStyle(color: colors.muted, fontSize: 12),
            ),
            Text(
              state.lastSyncAt == null
                  ? relayText(strings, 'relay_never_synced')
                  : relayFormat(strings, 'relay_last_sync', <String, Object>{
                      'time': Formatters.dateTime(state.lastSyncAt!),
                    }),
              style: TextStyle(color: colors.muted, fontSize: 12),
            ),
            const SizedBox(height: AppSpacing.sm),
            AppPrimaryButton(
              label: relayText(strings, 'relay_sync_now'),
              icon: Icons.sync,
              expanded: true,
              onPressed: state.busy ? null : () => state.syncNow(),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Container(
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: colors.infoSurface.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
            ),
            child: Text(
              relayText(strings, 'relay_hotspot_hint'),
              style: TextStyle(color: colors.muted, fontSize: 11.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _valueRow(
    BuildContext context, {
    required String label,
    required String value,
    required VoidCallback onCopy,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.of(context).muted,
                  ),
                ),
                SelectableText(
                  value,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: relayText(context.s, 'relay_copy'),
            icon: const Icon(Icons.copy, size: 18),
            onPressed: onCopy,
          ),
        ],
      ),
    );
  }
}
