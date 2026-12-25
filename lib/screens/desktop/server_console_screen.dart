import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../data/database/app_database.dart';
import '../../data/repositories/settings_repository.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/desktop_server_strings.dart';
import '../../l10n/feature_strings.dart';
import '../../services/desktop/desktop_server_controller.dart';
import '../../services/desktop/desktop_settings.dart';
import '../../services/desktop/desktop_shell.dart';
import '../../services/desktop/desktop_startup_service.dart';
import '../../services/desktop/desktop_tray_service.dart';
import '../../services/lan/lan_addresses.dart';
import '../../services/platform/desktop_platform.dart';
import '../../services/sync/hub_client_mode.dart';
import '../../services/sync/hub_join_link.dart';
import '../../services/sync/hub_server_account.dart';
import '../../state/lan_server_state.dart';
import '../../state/lan_sync_state.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_page.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/primary_button.dart';
import '../../widgets/qr_view.dart';
import '../../widgets/secondary_button.dart';
import '../../widgets/section_header.dart';
import '../hub_mode_screen.dart';

/// شاشة «وضع السيرفر» لنسخة الكمبيوتر (ويندوز).
/// - تبديل واحد يشغّل مركز المزامنة (LanSyncHub) وسيرفر المنيو/البوابة (LanOrderServer).
/// - عناوين الجهاز على الشبكة + المنافذ + QR للمنيو والبوابة.
/// - قائمة الأجهزة المتصلة + حساب السيرفر.
/// - إعدادات النسخة المكتبية (تشغيل مع ويندوز، الإغلاق للتري، فتح النافذة).
class ServerConsoleScreen extends StatefulWidget {
  const ServerConsoleScreen({super.key, this.embedded = false});

  /// true لما تبقى جسم الصفحة الرئيسية لحساب السيرفر (بدون شريط عنوان تاني).
  final bool embedded;

  @override
  State<ServerConsoleScreen> createState() => _ServerConsoleScreenState();
}

class _ServerConsoleScreenState extends State<ServerConsoleScreen> {
  DesktopServerController? _controller;
  List<String> _addresses = const <String>[];
  bool _startWithWindows = false;
  bool _closeToTray = true;
  bool _keepWindowOpen = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final lanSync = context.read<LanSyncState>();
    final lanServer = context.read<LanServerState>();
    final hubClient = context.read<HubClientService>();
    final settingsRepository = context.read<SettingsRepository>();
    final controller = DesktopShell.instance.started
        ? DesktopShell.instance.controller
        : DesktopServerController(
            settingsRepository: settingsRepository,
            lanSync: lanSync,
            lanServer: lanServer,
            hubClientService: hubClient,
          );
    final settings = DesktopSettings(settingsRepository);
    List<String> addresses = const <String>[];
    var startWithWindows = false;
    var closeToTray = true;
    var keepWindowOpen = true;
    try {
      addresses = await LanAddressesLoader.load();
    } catch (_) {}
    try {
      startWithWindows = await DesktopStartupService.isEnabled();
    } catch (_) {}
    try {
      closeToTray = await settings.closeToTray();
    } catch (_) {}
    try {
      keepWindowOpen = await settings.keepWindowOpen();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _controller = controller;
      _addresses = addresses;
      _startWithWindows = startWithWindows;
      _closeToTray = closeToTray;
      _keepWindowOpen = keepWindowOpen;
    });
  }

  Future<void> _refreshAddresses() async {
    final addresses = await LanAddressesLoader.load();
    if (!mounted) return;
    setState(() => _addresses = addresses);
  }

  Future<void> _copy(String value) async {
    final strings = context.s;
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    showAppSnackBar(
      context,
      featureText(strings, 'hub_mode_copied'),
      type: AppSnackType.success,
    );
  }

  Future<void> _toggleServer(bool enable) async {
    final controller = _controller;
    if (controller == null || _busy) return;
    final strings = context.s;
    final lanServer = context.read<LanServerState>();
    setState(() => _busy = true);
    final ok = await controller.setServerMode(enable, captivePortal: lanServer.captivePortal);
    await _refreshAddresses();
    if (DesktopShell.instance.started) {
      await DesktopShell.instance.refreshTray();
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      showAppSnackBar(
        context,
        desktopServerText(strings, 'desktop_server_start_failed'),
        type: AppSnackType.error,
      );
      return;
    }
    showAppSnackBar(
      context,
      desktopServerText(
        strings,
        controller.running ? 'desktop_server_running' : 'desktop_server_stopped',
      ),
      type: AppSnackType.success,
    );
  }

  Future<void> _toggleCaptivePortal(bool value) async {
    final lanServer = context.read<LanServerState>();
    await lanServer.saveConfig(
      enabled: lanServer.enabled,
      port: lanServer.port,
      requireToken: lanServer.requireToken,
      captivePortal: value,
    );
    if (!mounted) return;
    setState(() {});
  }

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
      showAppSnackBar(
        context,
        featureText(strings, 'hub_server_account_saved'),
        type: AppSnackType.success,
      );
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        featureText(strings, 'hub_server_account_password_short'),
        type: AppSnackType.error,
      );
    }
  }

  Future<void> _revokeDevice(Map<String, dynamic> device) async {
    final strings = context.s;
    final deviceId = '${device['deviceId'] ?? ''}';
    final controller = _controller;
    if (deviceId.isEmpty || controller == null) return;
    final confirmed = await showConfirmDialog(
      context,
      title: featureText(strings, 'hub_device_revoke'),
      message: featureFormat(strings, 'hub_device_revoke_confirm', <String, Object>{
        'name': '${device['name'] ?? deviceId}',
      }),
      confirmLabel: featureText(strings, 'hub_device_revoke'),
      cancelLabel: strings.t('cancel'),
      danger: true,
    );
    if (!confirmed || !mounted) return;
    controller.revokeDevice(deviceId);
    if (!mounted) return;
    showAppSnackBar(
      context,
      featureText(strings, 'hub_device_revoked'),
      type: AppSnackType.success,
    );
  }

  Future<void> _toggleStartWithWindows(bool value) async {
    final strings = context.s;
    final applied = await DesktopStartupService.setEnabled(value);
    if (!mounted) return;
    setState(() => _startWithWindows = applied);
    if (applied != value) {
      showAppSnackBar(
        context,
        desktopServerText(strings, 'desktop_startup_failed'),
        type: AppSnackType.error,
      );
    }
  }

  Future<void> _toggleCloseToTray(bool value) async {
    final settings = DesktopSettings(context.read<SettingsRepository>());
    await settings.setCloseToTray(value);
    await DesktopTrayService.instance.setCloseToTray(value);
    if (!mounted) return;
    setState(() => _closeToTray = value);
  }

  Future<void> _toggleKeepWindowOpen(bool value) async {
    final settings = DesktopSettings(context.read<SettingsRepository>());
    await settings.setKeepWindowOpen(value);
    if (!mounted) return;
    setState(() => _keepWindowOpen = value);
  }

  Future<void> _quit() async {
    final strings = context.s;
    final confirmed = await showConfirmDialog(
      context,
      title: desktopServerText(strings, 'desktop_quit_button'),
      message: desktopServerText(strings, 'desktop_quit_confirm'),
      confirmLabel: desktopServerText(strings, 'desktop_tray_quit'),
      cancelLabel: strings.t('cancel'),
      danger: true,
    );
    if (!confirmed || !mounted) return;
    if (DesktopShell.instance.started) {
      await DesktopShell.instance.quit();
    }
  }

  void _openFullHub() {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const HubModeScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final lanSync = context.watch<LanSyncState>();
    final lanServer = context.watch<LanServerState>();
    final controller = _controller;
    if (controller == null) {
      const loading = Center(child: CircularProgressIndicator());
      if (widget.embedded) return loading;
      return AppPage(title: desktopServerText(strings, 'desktop_server_title'), body: loading);
    }
    final body = _buildBody(context, strings, controller, lanSync, lanServer);
    if (widget.embedded) return body;
    return AppPage(
      title: desktopServerText(strings, 'desktop_server_title'),
      body: body,
    );
  }

  Widget _buildBody(
    BuildContext context,
    AppStrings strings,
    DesktopServerController controller,
    LanSyncState lanSync,
    LanServerState lanServer,
  ) {
    final colors = AppColors.of(context);
    final running = controller.running;
    final hubAddress = lanSync.hubAddress;
    final pin = lanSync.token;
    final joinUrl = (hubAddress != null && hubAddress.isNotEmpty) ? buildHubJoinUrl(hubAddress, pin) : null;
    final appDeepLink = (hubAddress != null && hubAddress.isNotEmpty) ? buildHubAppDeepLink(hubAddress, pin) : null;
    final menuUrl = lanServer.menuUrl();
    final portalUrl = lanServer.portalUrl();
    final firstAddress = _addresses.isNotEmpty
        ? _addresses.first
        : (lanSync.hubIp ?? lanServer.ip ?? '');
    final menuPort = lanServer.activePort > 0 ? lanServer.activePort : lanServer.port;
    final menuToken = lanServer.token ?? '';
    final fallbackMenuUrl = firstAddress.isEmpty
        ? null
        : 'http://$firstAddress:$menuPort/menu${lanServer.requireToken && menuToken.isNotEmpty ? '?k=$menuToken' : ''}';
    final qrMenu = menuUrl ?? fallbackMenuUrl;

    return ListView(
      padding: AppSpacing.pagePadding,
      children: <Widget>[
        Text(
          desktopServerText(strings, 'desktop_server_desc'),
          style: TextStyle(color: colors.muted),
        ),
        const SizedBox(height: AppSpacing.lg),

        // ---- التبديل الرئيسي ----
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: running,
                onChanged: (controller.busy || _busy) ? null : _toggleServer,
                title: Text(
                  desktopServerText(strings, 'desktop_server_toggle'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Row(
                children: <Widget>[
                  Icon(
                    running ? Icons.dns_outlined : Icons.dns,
                    size: 18,
                    color: running ? colors.success : colors.muted,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      desktopServerText(
                        strings,
                        running ? 'desktop_server_running' : 'desktop_server_stopped',
                      ),
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: running ? colors.success : colors.muted,
                      ),
                    ),
                  ),
                ],
              ),
              if (controller.error != null) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  controller.error!,
                  style: TextStyle(color: colors.danger, fontSize: 12),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),

        // ---- عناوين الشبكة ----
        SectionHeader(
          title: desktopServerText(strings, 'desktop_addresses_title'),
          icon: Icons.wifi_outlined,
          actionLabel: desktopServerText(strings, 'desktop_refresh_addresses'),
          onAction: _refreshAddresses,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          child: _addresses.isEmpty
              ? Text(
                  desktopServerText(strings, 'desktop_addresses_none'),
                  style: TextStyle(color: colors.muted),
                )
              : Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: <Widget>[
                    for (final address in _addresses)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: colors.infoSurface.withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            SelectableText(
                              address,
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(width: 4),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                              tooltip: featureText(strings, 'hub_mode_copy'),
                              icon: const Icon(Icons.copy, size: 15),
                              onPressed: () => _copy(address),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: AppSpacing.lg),

        // ---- مركز المزامنة ----
        SectionHeader(
          title: desktopServerText(strings, 'desktop_hub_section'),
          icon: Icons.sync_alt,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _infoRow(
                context,
                strings,
                label: desktopServerText(strings, 'desktop_hub_port'),
                value: '${lanSync.port}',
                onCopy: null,
              ),
              if (hubAddress != null && hubAddress.isNotEmpty)
                _infoRow(
                  context,
                  strings,
                  label: featureText(strings, 'hub_mode_url'),
                  value: hubAddress,
                  onCopy: () => _copy(hubAddress),
                ),
              _infoRow(
                context,
                strings,
                label: featureText(strings, 'hub_mode_pin'),
                value: pin,
                onCopy: pin.isEmpty ? null : () => _copy(pin),
              ),
              if (joinUrl != null && joinUrl.isNotEmpty)
                _infoRow(
                  context,
                  strings,
                  label: featureText(strings, 'hub_mode_join_url'),
                  value: joinUrl,
                  onCopy: () => _copy(joinUrl),
                ),
              if (joinUrl != null && joinUrl.isNotEmpty) ...<Widget>[
                const SizedBox(height: AppSpacing.sm),
                Center(
                  child: QrCodeView(
                    data: joinUrl,
                    size: 170,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  featureText(strings, 'hub_mode_qr_scan_hint'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.muted, fontSize: 12),
                ),
                if (appDeepLink != null && appDeepLink.isNotEmpty) ...<Widget>[
                  const SizedBox(height: AppSpacing.md),
                  Center(
                    child: QrCodeView(
                      data: appDeepLink,
                      size: 130,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    featureText(strings, 'hub_mode_qr_app_label'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.muted, fontSize: 12),
                  ),
                ],
              ],
              const SizedBox(height: AppSpacing.sm),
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
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),

        // ---- منيو الزبائن والبوابة ----
        SectionHeader(
          title: desktopServerText(strings, 'desktop_menu_section'),
          icon: Icons.qr_code_2_outlined,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _infoRow(
                context,
                strings,
                label: desktopServerText(strings, 'desktop_menu_port'),
                value: '$menuPort',
                onCopy: null,
              ),
              if (menuUrl != null)
                _infoRow(
                  context,
                  strings,
                  label: desktopServerText(strings, 'desktop_menu_url'),
                  value: menuUrl,
                  onCopy: () => _copy(menuUrl),
                ),
              if (portalUrl != null && lanServer.captivePortal)
                _infoRow(
                  context,
                  strings,
                  label: desktopServerText(strings, 'desktop_portal_url'),
                  value: portalUrl,
                  onCopy: () => _copy(portalUrl),
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: lanServer.captivePortal,
                onChanged: lanServer.busy ? null : _toggleCaptivePortal,
                title: Text(desktopServerText(strings, 'desktop_captive_portal')),
                subtitle: Text(
                  desktopServerText(strings, 'desktop_captive_portal_hint'),
                  style: TextStyle(color: colors.muted, fontSize: 11.5),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.md,
                alignment: WrapAlignment.center,
                children: <Widget>[
                  if (qrMenu != null)
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        QrCodeView(data: qrMenu, size: 150),
                        const SizedBox(height: AppSpacing.xs),
                        SizedBox(
                          width: 210,
                          child: Text(
                            desktopServerText(strings, 'desktop_menu_qr_hint'),
                            textAlign: TextAlign.center,
                            style: TextStyle(color: colors.muted, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  if (portalUrl != null && lanServer.captivePortal)
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        QrCodeView(data: portalUrl, size: 150),
                        const SizedBox(height: AppSpacing.xs),
                        SizedBox(
                          width: 210,
                          child: Text(
                            desktopServerText(strings, 'desktop_portal_qr_hint'),
                            textAlign: TextAlign.center,
                            style: TextStyle(color: colors.muted, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),

        // ---- الأجهزة المتصلة ----
        SectionHeader(
          title: '${desktopServerText(strings, 'desktop_devices_section')}: ${lanSync.devices.length}',
          icon: Icons.devices_outlined,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          child: lanSync.devices.isEmpty
              ? Text(
                  featureText(strings, 'hub_mode_no_devices'),
                  style: TextStyle(color: colors.muted, fontSize: 12),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    for (final device in lanSync.devices) _deviceTile(context, strings, device),
                  ],
                ),
        ),
        const SizedBox(height: AppSpacing.lg),

        // ---- إعدادات النسخة المكتبية ----
        if (isWindowsDesktopPlatform) ...<Widget>[
          SectionHeader(
            title: desktopServerText(strings, 'desktop_opt_title'),
            icon: Icons.tune,
          ),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _startWithWindows,
                  onChanged: _toggleStartWithWindows,
                  title: Text(desktopServerText(strings, 'desktop_opt_start_with_windows')),
                  subtitle: Text(
                    desktopServerText(strings, 'desktop_opt_start_with_windows_hint'),
                    style: TextStyle(color: colors.muted, fontSize: 11.5),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _closeToTray,
                  onChanged: _toggleCloseToTray,
                  title: Text(desktopServerText(strings, 'desktop_opt_close_to_tray')),
                  subtitle: Text(
                    desktopServerText(strings, 'desktop_opt_close_to_tray_hint'),
                    style: TextStyle(color: colors.muted, fontSize: 11.5),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _keepWindowOpen,
                  onChanged: _toggleKeepWindowOpen,
                  title: Text(desktopServerText(strings, 'desktop_opt_keep_window_open')),
                  subtitle: Text(
                    desktopServerText(strings, 'desktop_opt_keep_window_open_hint'),
                    style: TextStyle(color: colors.muted, fontSize: 11.5),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: <Widget>[
                    AppSecondaryButton(
                      label: desktopServerText(strings, 'desktop_open_full_hub'),
                      icon: Icons.hub_outlined,
                      onPressed: _openFullHub,
                    ),
                    AppSecondaryButton(
                      label: desktopServerText(strings, 'desktop_quit_button'),
                      icon: Icons.power_settings_new,
                      onPressed: _quit,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
        ],

        if (!isWindowsDesktopPlatform && isDesktopPlatform) ...<Widget>[
          AppPrimaryButton(
            label: desktopServerText(strings, 'desktop_open_full_hub'),
            icon: Icons.hub_outlined,
            onPressed: _openFullHub,
          ),
          const SizedBox(height: AppSpacing.lg),
        ],
        const SizedBox(height: AppSpacing.xxl),
      ],
    );
  }

  Widget _infoRow(
    BuildContext context,
    AppStrings strings, {
    required String label,
    required String value,
    required VoidCallback? onCopy,
  }) {
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: TextStyle(color: colors.muted, fontSize: 12),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ),
          if (onCopy != null)
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: featureText(strings, 'hub_mode_copy'),
              icon: const Icon(Icons.copy, size: 16),
              onPressed: onCopy,
            ),
        ],
      ),
    );
  }

  Widget _deviceTile(BuildContext context, AppStrings strings, Map<String, dynamic> device) {
    final colors = AppColors.of(context);
    final online = device['online'] == true;
    final deviceId = '${device['deviceId'] ?? ''}';
    final user = '${device['user'] ?? ''}';
    final role = '${device['role'] ?? ''}';
    final model = '${device['model'] ?? ''}';
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: colors.infoSurface.withValues(alpha: 0.3),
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
              ],
            ),
          ),
          if (deviceId.isNotEmpty && device['isServer'] != true)
            IconButton(
              tooltip: featureText(strings, 'hub_device_revoke'),
              icon: const Icon(Icons.link_off, size: 18),
              onPressed: () => _revokeDevice(device),
            ),
        ],
      ),
    );
  }
}

/// غلاف بسيط لتحميل عناوين الشبكة (منفصل عشان الاختبارات).
class LanAddressesLoader {
  LanAddressesLoader._();

  static Future<List<String>> load() => LanAddresses.list();
}
