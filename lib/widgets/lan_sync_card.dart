import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../state/lan_sync_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'app_card.dart';
import 'app_text_field.dart';
import 'primary_button.dart';
import 'secondary_button.dart';
import '../l10n/ui_strings.dart';

/// بطاقة المزامنة المحلية على نفس الواي فاي: مركز (Hub) أو جهاز عميل.
/// متوقفة افتراضياً ولا تفتح أي منفذ إلا بتشغيلها.
class LanSyncCard extends StatefulWidget {
  const LanSyncCard({super.key});

  @override
  State<LanSyncCard> createState() => _LanSyncCardState();
}

class _LanSyncCardState extends State<LanSyncCard> {
  final TextEditingController _portController = TextEditingController(text: '8090');
  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _tokenController = TextEditingController();
  bool _enabled = false;
  bool _hubEnabled = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final state = context.read<LanSyncState>();
    _enabled = state.enabled;
    _hubEnabled = state.hubEnabled;
    _portController.text = '${state.port}';
    _urlController.text = state.hubUrl;
    _tokenController.text = state.token;
  }

  @override
  void dispose() {
    _portController.dispose();
    _urlController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  Future<void> _save(LanSyncState state) async {
    setState(() => _busy = true);
    await state.saveConfig(
      enabled: _enabled,
      hubEnabled: _hubEnabled,
      port: int.tryParse(_portController.text.trim()) ?? 8090,
      token: _tokenController.text.trim(),
      hubUrl: _urlController.text.trim(),
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _tokenController.text = state.token;
    });
  }

  Future<void> _syncNow(LanSyncState state) async {
    final result = await state.syncNow();
    if (!mounted) return;
    final text = result == null
        ? (state.error ?? 'SYNC_DISABLED')
        : (result.ok
            ? tr('lsc_synced', <String, Object>{'pushed': result.pushed, 'pulled': result.pulled, 'applied': result.applied})
            : tr('lsc_failed', <String, Object>{'error': '${result.error}'}));
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _copy(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
  }

  String _formatTime(String? raw) {
    if (raw == null || raw.isEmpty) return '—';
    final dt = DateTime.tryParse(raw);
    if (dt == null) return raw;
    final local = dt.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} ${two(local.hour)}:${two(local.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final state = context.watch<LanSyncState>();
    final address = state.hubAddress;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            tr('lsc_desc'),
            style: TextStyle(color: colors.muted),
          ),
          const SizedBox(height: AppSpacing.sm),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _enabled,
            onChanged: (value) => setState(() => _enabled = value),
            title: Text(tr('lsc_enable')),
            subtitle: Text(tr('lsc_off_default')),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _hubEnabled,
            onChanged: _enabled ? (value) => setState(() => _hubEnabled = value) : null,
            title: Text(tr('lsc_is_hub')),
            subtitle: Text(tr('lsc_is_hub_sub')),
          ),
          const SizedBox(height: AppSpacing.sm),
          AppTextField(
            controller: _portController,
            label: tr('lsc_port'),
            icon: Icons.sync_alt,
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: AppSpacing.sm),
          AppTextField(
            controller: _urlController,
            label: tr('lsc_url'),
            icon: Icons.link,
          ),
          const SizedBox(height: AppSpacing.sm),
          AppTextField(
            controller: _tokenController,
            label: tr('lsc_token'),
            icon: Icons.key_outlined,
          ),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  state.hubRunning ? tr('lsc_running') : tr('lsc_stopped'),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: state.hubRunning ? colors.success : colors.muted,
                  ),
                ),
                if (state.hubRunning && address != null) ...<Widget>[
                  const SizedBox(height: 6),
                  Row(
                    children: <Widget>[
                      Expanded(child: SelectableText(address, style: const TextStyle(fontSize: 12))),
                      IconButton(
                        tooltip: strings.t('copy'),
                        icon: const Icon(Icons.copy, size: 18),
                        onPressed: () => _copy(address),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 6),
                Text(
                  tr('lsc_device', <String, Object>{'id': state.deviceId}),
                  style: const TextStyle(fontSize: 12),
                ),
                Text(
                  tr('lsc_last', <String, Object>{'time': state.lastSyncAt == null ? '—' : _formatTime(state.lastSyncAt!.toIso8601String())}),
                  style: const TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 6),
                Text(tr('lsc_devices', <String, Object>{'n': state.devices.length}), style: const TextStyle(fontWeight: FontWeight.w600)),
                if (state.devices.isEmpty)
                  Text(tr('lsc_no_devices'), style: TextStyle(color: colors.muted, fontSize: 12)),
                for (final device in state.devices)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      tr('lsc_device_row', <String, Object>{'name': '${device['name']}', 'id': '${device['deviceId']}', 'seen': _formatTime(device['lastSeen'] as String?), 'sent': '${device['pushedRows'] ?? 0}', 'got': '${device['pulledRows'] ?? 0}'}),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: <Widget>[
              AppPrimaryButton(
                label: tr('save'),
                icon: Icons.save_outlined,
                loading: _busy,
                onPressed: state.busy ? null : () => _save(state),
              ),
              AppSecondaryButton(
                label: tr('lsc_sync_now'),
                icon: Icons.sync,
                onPressed: state.busy ? null : () => _syncNow(state),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
