import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../l10n/platform_strings.dart';
import '../services/sync/hub_client_mode.dart';
import '../services/sync/sync_realtime.dart';
import '../state/auth_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/confirm_dialog.dart';
import 'hub_login_screen.dart';

/// «الاتصال بالسيرفر» في تطبيق SaaS: ده الإعداد الوحيد الخاص بالشبكة هنا.
/// كل إعدادات الشبكة والمزامنة والطابعات والأجهزة في تطبيق «سيرفر الشبكة».
class ServerConnectionScreen extends StatefulWidget {
  const ServerConnectionScreen({super.key});

  @override
  State<ServerConnectionScreen> createState() => _ServerConnectionScreenState();
}

class _ServerConnectionScreenState extends State<ServerConnectionScreen> {
  HubClientConfig? _config;
  DateTime? _lastSync;
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final service = context.read<HubClientService>();
    final config = await service.loadConfig();
    final lastSync = await service.lastSyncAt();
    if (!mounted) return;
    setState(() {
      _config = config;
      _lastSync = lastSync;
    });
  }

  bool get _connected => (_config?.isClient ?? false) && (_config?.isConfigured ?? false);

  Future<void> _connect() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const HubLoginScreen()),
    );
    await _load();
  }

  Future<void> _syncNow() async {
    if (_syncing) return;
    final strings = context.s;
    setState(() => _syncing = true);
    try {
      await context.read<SyncRealtime>().syncNow();
      if (mounted) showAppSnackBar(context, platformText(strings, 'conn_synced'), type: AppSnackType.success);
    } catch (_) {
      if (mounted) {
        showAppSnackBar(context, platformText(strings, 'printer_server_unreachable'), type: AppSnackType.warning);
      }
    } finally {
      if (mounted) setState(() => _syncing = false);
      await _load();
    }
  }

  Future<void> _disconnect() async {
    final strings = context.s;
    final ok = await showConfirmDialog(
      context,
      title: platformText(strings, 'conn_disconnect'),
      message: platformText(strings, 'conn_disconnect_confirm'),
      confirmLabel: platformText(strings, 'conn_disconnect'),
      cancelLabel: strings.t('cancel'),
      danger: true,
    );
    if (!ok || !mounted) return;
    final service = context.read<HubClientService>();
    final auth = context.read<AuthState>();
    service.stopHeartbeat();
    await service.disconnect();
    if (auth.isHubSession) await auth.logout();
    if (!mounted) return;
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final config = _config;
    final theme = Theme.of(context);
    final lastSync = _lastSync;
    final lastSyncText = lastSync == null
        ? platformText(strings, 'conn_never')
        : DateFormat('yyyy/MM/dd HH:mm').format(lastSync.toLocal());

    return Scaffold(
      appBar: AppBar(title: Text(platformText(strings, 'conn_title'))),
      body: config == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: AppSpacing.pagePadding,
              children: <Widget>[
                AppCard(
                  child: Row(
                    children: <Widget>[
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: (_connected ? colors.success : colors.muted).withValues(alpha: 0.15),
                        child: Icon(
                          _connected ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
                          color: _connected ? colors.success : colors.muted,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              platformText(strings, _connected ? 'conn_connected' : 'conn_not_connected'),
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              platformText(strings, _connected ? 'conn_desc' : 'conn_not_connected_desc'),
                              style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                if (_connected) ...<Widget>[
                  AppCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: <Widget>[
                        ListTile(
                          leading: const Icon(Icons.dns_outlined),
                          title: Text(platformText(strings, 'conn_server')),
                          subtitle: Text(config.hubUrl),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.person_outline),
                          title: Text(platformText(strings, 'conn_account')),
                          subtitle: Text(config.displayName.isEmpty ? config.username : config.displayName),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.sync),
                          title: Text(platformText(strings, 'conn_last_sync')),
                          subtitle: Text(lastSyncText),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  FilledButton.icon(
                    onPressed: _syncing ? null : _syncNow,
                    icon: _syncing
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.sync),
                    label: Text(platformText(strings, 'conn_sync_now')),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  OutlinedButton.icon(
                    onPressed: _disconnect,
                    icon: Icon(Icons.link_off, color: colors.danger),
                    label: Text(platformText(strings, 'conn_disconnect'), style: TextStyle(color: colors.danger)),
                  ),
                ] else
                  FilledButton.icon(
                    onPressed: _connect,
                    icon: const Icon(Icons.qr_code_scanner),
                    label: Text(platformText(strings, 'conn_connect')),
                  ),
                const SizedBox(height: AppSpacing.xl),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Icon(Icons.info_outline, size: 18, color: colors.muted),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        platformText(strings, 'conn_network_moved'),
                        style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}
