import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../l10n/extra_strings.dart';
import '../services/sync/outbox_sync_service.dart';
import '../services/sync/sync_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import 'app_card.dart';
import 'app_snackbar.dart';
import 'app_text_field.dart';
import 'primary_button.dart';
import 'secondary_button.dart';

String _xf(AppStrings strings, String key, Map<String, Object> args) {
  var text = extraText(strings, key);
  args.forEach((name, value) => text = text.replaceAll('{$name}', '$value'));
  return text;
}

/// بطاقة إعدادات المزامنة: تشغيل/إيقاف، عنوان السيرفر، الرمز، الحالة، ومزامنة يدوية.
class SyncSettingsCard extends StatefulWidget {
  const SyncSettingsCard({super.key});

  @override
  State<SyncSettingsCard> createState() => _SyncSettingsCardState();
}

class _SyncSettingsCardState extends State<SyncSettingsCard> {
  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _tokenController = TextEditingController();
  bool _enabled = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final config = context.read<OutboxSyncService>().config;
    _enabled = config.enabled;
    _urlController.text = config.serverUrl;
    _tokenController.text = config.token;
  }

  @override
  void dispose() {
    _urlController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final strings = context.s;
    if (_enabled && _urlController.text.trim().isEmpty) {
      showAppSnackBar(context, extraText(strings, 'sync_need_url'), type: AppSnackType.warning);
      return;
    }
    setState(() => _busy = true);
    try {
      await context.read<OutboxSyncService>().saveConfig(
            enabled: _enabled,
            serverUrl: _urlController.text,
            token: _tokenController.text,
          );
      if (!mounted) return;
      showAppSnackBar(context, extraText(strings, 'sync_saved'), type: AppSnackType.success);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _syncNow() async {
    final strings = context.s;
    final service = context.read<OutboxSyncService>();
    if (!service.isEnabled) {
      showAppSnackBar(context, extraText(strings, 'sync_need_url'), type: AppSnackType.warning);
      return;
    }
    setState(() => _busy = true);
    await service.syncNow();
    if (!mounted) return;
    setState(() => _busy = false);
    if (service.state == SyncState.error) {
      showAppSnackBar(
        context,
        _xf(strings, 'sync_status_error', <String, Object>{'message': service.lastError ?? ''}),
        type: AppSnackType.error,
      );
    } else if (service.state == SyncState.done) {
      showAppSnackBar(context, extraText(strings, 'sync_status_done'), type: AppSnackType.success);
    }
  }

  String _statusText(AppStrings strings, OutboxSyncService service) {
    switch (service.state) {
      case SyncState.disabled:
        return extraText(strings, 'sync_status_disabled');
      case SyncState.idle:
        return extraText(strings, 'sync_status_idle');
      case SyncState.syncing:
        return extraText(strings, 'sync_status_syncing');
      case SyncState.done:
        return extraText(strings, 'sync_status_done');
      case SyncState.error:
        return extraText(strings, 'sync_status_error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final service = context.watch<OutboxSyncService>();
    final busy = _busy || service.state == SyncState.syncing;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(extraText(strings, 'sync_desc'), style: TextStyle(color: colors.muted)),
          const SizedBox(height: AppSpacing.sm),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _enabled,
            onChanged: (value) => setState(() => _enabled = value),
            title: Text(extraText(strings, 'sync_enabled')),
          ),
          const SizedBox(height: AppSpacing.sm),
          AppTextField(
            controller: _urlController,
            label: extraText(strings, 'sync_server_url'),
            hint: 'https://api.example.com',
            icon: Icons.dns_outlined,
            keyboardType: TextInputType.url,
          ),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            controller: _tokenController,
            label: extraText(strings, 'sync_token'),
            icon: Icons.key_outlined,
            obscure: true,
          ),
          const SizedBox(height: AppSpacing.md),
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  _statusText(strings, service),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: service.state == SyncState.error ? colors.danger : colors.info,
                  ),
                ),
                if (service.state == SyncState.error && (service.lastError ?? '').isNotEmpty) ...<Widget>[
                  const SizedBox(height: 4),
                  Text('${service.lastError}', style: TextStyle(color: colors.danger, fontSize: 12)),
                ],
                const SizedBox(height: 4),
                Text(
                  _xf(strings, 'sync_pending', <String, Object>{'count': service.pendingCount}),
                  style: TextStyle(color: colors.muted, fontSize: 12),
                ),
                const SizedBox(height: 2),
                Text(
                  service.lastSyncAt == null
                      ? extraText(strings, 'sync_never')
                      : _xf(strings, 'sync_last_at', <String, Object>{
                          'date': Formatters.dateTime(service.lastSyncAt),
                        }),
                  style: TextStyle(color: colors.muted, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: <Widget>[
              AppPrimaryButton(
                label: extraText(strings, 'sync_save'),
                icon: Icons.save_outlined,
                loading: _busy,
                onPressed: busy ? null : _save,
              ),
              AppSecondaryButton(
                label: extraText(strings, 'sync_now'),
                icon: Icons.sync,
                onPressed: busy ? null : _syncNow,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
