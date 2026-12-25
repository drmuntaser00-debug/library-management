import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/database/app_database.dart';
import '../data/repositories/settings_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/feature_strings.dart';
import '../navigation/home_section.dart';
import '../services/licensing/license_plans.dart';
import '../services/sync/hub_client_mode.dart';
import '../services/sync/hub_join_link.dart';
import '../services/sync/hub_server_account.dart';
import '../services/sync/sync_realtime.dart';
import '../state/auth_state.dart';
import '../state/branch_state.dart';
import '../state/hub_mode_state.dart';
import '../state/lan_sync_state.dart';
import '../state/license_controller.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import '../widgets/app_card.dart';
import '../widgets/app_page.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/app_text_field.dart';
import '../widgets/primary_button.dart';
import '../widgets/qr_view.dart';
import '../widgets/secondary_button.dart';
import '../widgets/section_header.dart';
import 'home_shell.dart';
import 'licensing/plan_license_screen.dart';

class HubModeScreen extends StatefulWidget {
  const HubModeScreen({super.key});

  @override
  State<HubModeScreen> createState() => _HubModeScreenState();
}

class _HubModeScreenState extends State<HubModeScreen> {
  late final HubModeState _state;
  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _pinController = TextEditingController();
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    _state = HubModeState(
      service: context.read<HubClientService>(),
      lanSync: context.read<LanSyncState>(),
      settingsRepository: context.read<SettingsRepository>(),
    );
    _state.addListener(_onState);
    _state.load().then((_) {
      if (!mounted) return;
      if (_state.config.hubUrl.isNotEmpty) _urlController.text = _state.config.hubUrl;
      if (_state.config.pin.isNotEmpty) _pinController.text = _state.config.pin;
    });
  }

  void _onState() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _state.removeListener(_onState);
    _urlController.dispose();
    _pinController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _copy(String value) async {
    final strings = context.s;
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    showAppSnackBar(context, featureText(strings, 'hub_mode_copied'), type: AppSnackType.success);
  }

  Future<void> _discover() async {
    final strings = context.s;
    final urls = await _state.discover();
    if (!mounted) return;
    if (urls.isEmpty) {
      showAppSnackBar(context, featureText(strings, 'hub_mode_discover_none'), type: AppSnackType.warning);
      return;
    }
    setState(() => _urlController.text = urls.first);
    showAppSnackBar(
      context,
      featureFormat(strings, 'hub_mode_discover_found', <String, Object>{'url': urls.first}),
      type: AppSnackType.success,
    );
  }

  Future<void> _enableHost() async {
    final strings = context.s;
    await _state.enableHost();
    if (!mounted) return;
    if (_state.error != null) {
      showAppSnackBar(context, _state.error!, type: AppSnackType.error);
    } else {
      showAppSnackBar(context, featureText(strings, 'hub_mode_saved'), type: AppSnackType.success);
    }
  }

  Future<void> _login() async {
    final strings = context.s;
    final rawInput = _urlController.text.trim();
    final joinTarget = parseHubJoinLink(rawInput);
    final url = joinTarget?.hubUrl ?? rawInput;
    final pin = (joinTarget != null && joinTarget.pin.isNotEmpty)
        ? joinTarget.pin
        : _pinController.text.trim();
    if (joinTarget != null) {
      if (joinTarget.pin.isNotEmpty) _pinController.text = joinTarget.pin;
      setState(() => _urlController.text = joinTarget.hubUrl);
    }
    if (url.isEmpty) {
      showAppSnackBar(context, featureText(strings, 'hub_mode_need_url'), type: AppSnackType.warning);
      return;
    }
    final lanSync = context.read<LanSyncState>();
    final ok = await _state.login(
      hubUrl: url,
      username: _usernameController.text.trim(),
      password: _passwordController.text,
      deviceId: lanSync.deviceId,
      deviceName: lanSync.deviceName,
      deviceModel: lanSync.deviceModel,
      pin: pin,
    );
    if (!mounted) return;
    if (!ok) {
      showAppSnackBar(context, featureText(strings, 'hub_mode_login_failed'), type: AppSnackType.error);
      return;
    }
    final session = _state.lastSession;
    if (session != null) {
      await _completeHubLogin(session);
    }
  }

  Future<void> _completeHubLogin(HubClientSession session) async {
    final authState = context.read<AuthState>();
    final hubService = context.read<HubClientService>();
    final lanSync = context.read<LanSyncState>();
    try {
      await authState.signInWithHubSession(session);
      // تشغيل المزامنة اللحظية فور الدخول.
      try {
        await context.read<SyncRealtime>().start(
              deviceId: lanSync.deviceId,
              deviceName: lanSync.deviceName,
            );
      } catch (_) {}
      hubService.startHeartbeat(
        deviceId: lanSync.deviceId,
        deviceName: lanSync.deviceName,
        deviceModel: lanSync.deviceModel,
        onError: (error) {
          if ((error == 'HUB_AUTH_REQUIRED' || error == 'HUB_DEVICE_MISMATCH') &&
              authState.isHubSession) {
            authState.logout();
          }
        },
      );
      try {
        await _state.syncNow();
      } catch (_) {}
      if (mounted) {
        try {
          await context.read<BranchState>().load();
        } catch (_) {}
      }
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => const HomeShell()),
        (route) => false,
      );
    } catch (error) {
      if (mounted) {
        showAppSnackBar(context, '$error', type: AppSnackType.error);
      }
    }
  }

  /// تعيين كلمة مرور حساب السيرفر (من جهاز السيرفر فقط).
  Future<void> _setServerPassword() async {
    final strings = context.s;
    final controller = TextEditingController();
    final password = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(featureText(strings, 'hub_server_account_password')),
        content: TextField(
          controller: controller,
          obscureText: true,
          decoration: InputDecoration(
            labelText: featureText(strings, 'hub_server_account_password'),
            helperText: featureText(strings, 'hub_server_account_password_hint'),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(strings.t('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            child: Text(strings.t('save')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (password == null || password.isEmpty || !mounted) return;
    try {
      await HubServerAccount.setPassword(context.read<AppDatabase>(), password);
      if (!mounted) return;
      showAppSnackBar(context, featureText(strings, 'hub_server_account_saved'), type: AppSnackType.success);
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(context, featureText(strings, 'hub_server_account_password_short'), type: AppSnackType.error);
    }
  }

  Future<void> _revokeDevice(Map<String, dynamic> device) async {
    final strings = context.s;
    final deviceId = '${device['deviceId'] ?? ''}';
    if (deviceId.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(featureText(strings, 'hub_device_revoke')),
        content: Text(featureFormat(strings, 'hub_device_revoke_confirm', <String, Object>{
          'name': '${device['name'] ?? deviceId}',
        })),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(strings.t('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(featureText(strings, 'hub_device_revoke')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _state.revokeDevice(deviceId);
    if (!mounted) return;
    showAppSnackBar(context, featureText(strings, 'hub_device_revoked'), type: AppSnackType.success);
  }

  void _showPresence(Map<String, dynamic> device) {
    final strings = context.s;
    final log = device['presenceLog'];
    final entries = log is List
        ? log
            .whereType<Map>()
            .map((item) => <String, dynamic>{
                  for (final entry in item.entries) '${entry.key}': entry.value,
                })
            .toList()
        : <Map<String, dynamic>>[];
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                '${featureText(strings, 'hub_presence_log')}: ${device['name'] ?? device['deviceId']}',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
              ),
              const SizedBox(height: AppSpacing.sm),
              if (entries.isEmpty)
                Text(featureText(strings, 'hub_presence_empty'))
              else
                SizedBox(
                  height: 240,
                  child: ListView(
                    children: <Widget>[
                      for (final entry in entries.reversed)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            entry['type'] == 'left' ? Icons.logout : Icons.login,
                            size: 18,
                          ),
                          title: Text(entry['type'] == 'left'
                              ? featureText(strings, 'hub_presence_left')
                              : featureText(strings, 'hub_presence_joined')),
                          subtitle: Text('${entry['at'] ?? ''}'),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _syncNow() async {
    final strings = context.s;
    final result = await _state.syncNow();
    if (!mounted) return;
    if (result == null || !result.ok) {
      showAppSnackBar(
        context,
        featureFormat(strings, 'hub_mode_sync_failed', <String, Object>{
          'error': _state.error ?? 'UNKNOWN',
        }),
        type: AppSnackType.error,
      );
      return;
    }
    showAppSnackBar(
      context,
      featureFormat(strings, 'hub_mode_synced_ok', <String, Object>{
        'pushed': result.pushed,
        'applied': result.applied,
      }),
      type: AppSnackType.success,
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final lanSync = context.watch<LanSyncState>();
    final authState = context.watch<AuthState>();
    final license = context.watch<LicenseController>().state;
    if (!license.hasFeature(LicenseFeature.hub) && !license.isTrial) {
      return AppPage(
        title: featureText(strings, 'hub_mode_title'),
        body: const LicenseLockedView(section: HomeSection.settings),
      );
    }
    final address = _state.hostAddress;
    final pin = _state.pin;
    final joinUrl = (address != null && address.isNotEmpty) ? buildHubJoinUrl(address, pin) : null;
    final appDeepLink = (address != null && address.isNotEmpty) ? buildHubAppDeepLink(address, pin) : null;
    final clientConfig = _state.config;
    final lastSync = _state.lastSyncAt;
    final syncRealtime = context.read<SyncRealtime>();
    // جهاز السيرفر نفسه: مش شاشة عميل — قسم «وضع الموظف (كلينت)» يظهر
    // للأجهزة التانية اللي عايزة تتوصّل كعميل بس.
    final isServerDevice = _state.hostActive ||
        _state.hostRequested ||
        clientConfig.mode == HubDeviceMode.host ||
        HubServerAccount.isServerAccount(authState.currentUser);
    return AppPage(
      title: featureText(strings, 'hub_mode_title'),
      body: ListView(
        padding: AppSpacing.pagePadding,
        children: <Widget>[
          Text(featureText(strings, 'hub_mode_desc'), style: TextStyle(color: colors.muted)),
          const SizedBox(height: AppSpacing.lg),
          SectionHeader(
            title: featureText(strings, 'hub_mode_manager_title'),
            icon: Icons.dns_outlined,
          ),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(featureText(strings, 'hub_mode_manager_desc'), style: TextStyle(color: colors.muted)),
                const SizedBox(height: AppSpacing.sm),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _state.hostActive,
                  onChanged: _state.busy
                      ? null
                      : (value) async {
                          if (value) {
                            await _enableHost();
                          } else {
                            await _state.disableHost();
                          }
                        },
                  title: Text(featureText(strings, 'hub_mode_enable')),
                ),
                Text(
                  featureText(strings, _state.hostActive ? 'hub_mode_host_running' : 'hub_mode_host_stopped'),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: _state.hostActive ? colors.success : colors.muted,
                  ),
                ),
                if (address != null && address.isNotEmpty) ...<Widget>[
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: SelectableText(
                          '${featureText(strings, 'hub_mode_url')}: $address',
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                      IconButton(
                        tooltip: featureText(strings, 'hub_mode_copy'),
                        icon: const Icon(Icons.copy, size: 18),
                        onPressed: () => _copy(address),
                      ),
                    ],
                  ),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: SelectableText(
                          '${featureText(strings, 'hub_mode_pin')}: $pin',
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                      IconButton(
                        tooltip: featureText(strings, 'hub_mode_copy'),
                        icon: const Icon(Icons.copy, size: 18),
                        onPressed: () => _copy(pin),
                      ),
                    ],
                  ),
                  if (joinUrl != null && joinUrl.isNotEmpty) ...<Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: SelectableText(
                            '${featureText(strings, 'hub_mode_join_url')}: $joinUrl',
                            style: const TextStyle(fontSize: 12.5),
                          ),
                        ),
                        IconButton(
                          tooltip: featureText(strings, 'hub_mode_copy'),
                          icon: const Icon(Icons.copy, size: 18),
                          onPressed: () => _copy(joinUrl),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Center(
                      child: QrCodeView(
                        data: joinUrl,
                        size: 180,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      featureText(strings, 'hub_mode_qr_scan_hint'),
                      style: TextStyle(color: colors.muted, fontSize: 12),
                      textAlign: TextAlign.center,
                    ),
                    if (appDeepLink != null && appDeepLink.isNotEmpty) ...<Widget>[
                      const SizedBox(height: AppSpacing.md),
                      Center(
                        child: QrCodeView(
                          data: appDeepLink,
                          size: 140,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        featureText(strings, 'hub_mode_qr_app_label'),
                        style: TextStyle(color: colors.muted, fontSize: 12),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ],
                  const SizedBox(height: AppSpacing.md),
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    decoration: BoxDecoration(
                      color: colors.infoSurface.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          featureText(strings, 'hub_server_account_title'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          featureText(strings, 'hub_server_account_desc'),
                          style: TextStyle(color: colors.muted, fontSize: 12),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${featureText(strings, 'hub_server_account_username')}: ${HubServerAccount.username}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        Text(
                          '${featureText(strings, 'hub_device_id')}: ${HubServerAccount.deviceId}',
                          style: TextStyle(color: colors.muted, fontSize: 11),
                        ),
                        const SizedBox(height: 6),
                        AppSecondaryButton(
                          label: featureText(strings, 'hub_server_account_password'),
                          icon: Icons.key_outlined,
                          onPressed: _setServerPassword,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    '${featureText(strings, 'hub_mode_devices')}: ${lanSync.devices.length}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (lanSync.devices.isEmpty)
                    Text(
                      featureText(strings, 'hub_mode_no_devices'),
                      style: TextStyle(color: colors.muted, fontSize: 12),
                    ),
                  for (final device in lanSync.devices)
                    Builder(
                      builder: (context) {
                        final online = device['online'] == true;
                        final deviceId = '${device['deviceId'] ?? ''}';
                        final user = '${device['user'] ?? ''}';
                        final role = '${device['role'] ?? ''}';
                        final model = '${device['model'] ?? ''}';
                        final lastSeen = '${device['lastSeen'] ?? ''}';
                        return Container(
                          margin: const EdgeInsets.only(top: AppSpacing.sm),
                          padding: const EdgeInsets.all(AppSpacing.sm),
                          decoration: BoxDecoration(
                            color: colors.infoSurface.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Icon(
                                online ? Icons.smartphone : Icons.phonelink_erase_outlined,
                                size: 20,
                                color: online ? colors.success : colors.muted,
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      '${device['name'] ?? deviceId}'
                                      '${device['isServer'] == true ? ' • ${featureText(strings, 'hub_device_server_badge')}' : ''}'
                                      ' • ${featureText(strings, online ? 'hub_device_online' : 'hub_device_offline')}',
                                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5),
                                    ),
                                    Text(
                                      '${featureText(strings, 'hub_device_id')}: $deviceId',
                                      style: TextStyle(color: colors.muted, fontSize: 11),
                                    ),
                                    if (model.isNotEmpty)
                                      Text(
                                        '${featureText(strings, 'hub_device_model')}: $model',
                                        style: TextStyle(color: colors.muted, fontSize: 11),
                                      ),
                                    Text(
                                      user.isEmpty
                                          ? featureText(strings, 'hub_device_no_user')
                                          : '${featureText(strings, 'hub_device_user')}: $user${role.isEmpty ? '' : ' ($role)'}',
                                      style: TextStyle(color: colors.muted, fontSize: 11),
                                    ),
                                    if (lastSeen.isNotEmpty)
                                      Text(
                                        '${featureText(strings, 'hub_device_last_seen')}: $lastSeen',
                                        style: TextStyle(color: colors.muted, fontSize: 11),
                                      ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: featureText(strings, 'hub_presence_log'),
                                icon: const Icon(Icons.history, size: 18),
                                onPressed: () => _showPresence(device),
                              ),
                              if (_state.hostActive)
                                IconButton(
                                  tooltip: featureText(strings, 'hub_device_revoke'),
                                  icon: const Icon(Icons.link_off, size: 18),
                                  onPressed: () => _revokeDevice(device),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                ],
              ],
            ),
          ),
          if (!isServerDevice) ...<Widget>[
            const SizedBox(height: AppSpacing.xl),
            SectionHeader(
              title: featureText(strings, 'hub_mode_staff_title'),
              icon: Icons.devices_outlined,
            ),
            const SizedBox(height: AppSpacing.sm),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(featureText(strings, 'hub_mode_staff_desc'), style: TextStyle(color: colors.muted)),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    '${featureText(strings, 'hub_device_current')}: ${lanSync.deviceName} • ${lanSync.deviceId} • ${lanSync.deviceModel}',
                    style: TextStyle(color: colors.muted, fontSize: 11),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (_state.clientActive && clientConfig.hubUrl.isNotEmpty) ...<Widget>[
                    Text(
                      featureFormat(strings, 'hub_mode_logged_in', <String, Object>{
                        'url': clientConfig.hubUrl,
                        'user': clientConfig.username,
                        'role': clientConfig.role,
                      }),
                      style: TextStyle(fontWeight: FontWeight.w700, color: colors.success),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      featureFormat(strings, 'hub_mode_pending', <String, Object>{
                        'count': _state.pendingCount,
                      }),
                      style: TextStyle(color: colors.muted, fontSize: 12),
                    ),
                    Text(
                      lastSync == null
                          ? featureText(strings, 'hub_mode_never_synced')
                          : featureFormat(strings, 'hub_mode_last_sync', <String, Object>{
                              'date': Formatters.dateTime(lastSync),
                            }),
                      style: TextStyle(color: colors.muted, fontSize: 12),
                    ),
                    const SizedBox(height: 4),
                    ValueListenableBuilder<SyncLinkState>(
                      valueListenable: syncRealtime.state,
                      builder: (context, value, _) {
                        final live = value == SyncLinkState.live;
                        return Row(
                          children: <Widget>[
                            Icon(
                              live ? Icons.bolt : Icons.cloud_off,
                              size: 16,
                              color: live ? colors.success : colors.muted,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                featureText(strings, syncStateKey(value)),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: live ? colors.success : colors.muted,
                                ),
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
                          label: featureText(strings, 'hub_mode_sync_now'),
                          icon: Icons.sync,
                          loading: _state.busy,
                          onPressed: _state.busy ? null : _syncNow,
                        ),
                        AppSecondaryButton(
                          label: featureText(strings, 'hub_mode_logout'),
                          icon: Icons.link_off,
                          onPressed: _state.busy ? null : () => _state.disconnectClient(),
                        ),
                      ],
                    ),
                  ] else ...<Widget>[
                    Text(featureText(strings, 'hub_mode_not_connected'), style: TextStyle(color: colors.muted)),
                    const SizedBox(height: AppSpacing.md),
                    AppTextField(
                      controller: _urlController,
                      label: 'http://192.168.1.20:8090',
                      icon: Icons.link,
                      keyboardType: TextInputType.url,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    AppTextField(
                      controller: _pinController,
                      label: featureText(strings, 'hub_mode_pin'),
                      hint: featureText(strings, 'hub_mode_pin_hint'),
                      icon: Icons.pin_outlined,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    AppSecondaryButton(
                      label: featureText(strings, 'hub_mode_discover'),
                      icon: Icons.wifi_find_outlined,
                      expanded: true,
                      onPressed: _state.busy ? null : _discover,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppTextField(
                      controller: _usernameController,
                      label: featureText(strings, 'hub_mode_username'),
                      icon: Icons.person_outline,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    AppTextField(
                      controller: _passwordController,
                      label: featureText(strings, 'hub_mode_password'),
                      icon: Icons.lock_outline,
                      obscure: _obscure,
                      suffixIcon: IconButton(
                        icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppPrimaryButton(
                      label: featureText(strings, 'hub_mode_login'),
                      icon: Icons.login,
                      loading: _state.busy,
                      expanded: true,
                      onPressed: _state.busy ? null : _login,
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }
}
