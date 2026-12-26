import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/settings_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/feature_strings.dart';
import '../l10n/platform_strings.dart';
import '../services/platform/desktop_platform.dart';
import '../widgets/barcode_scanner_sheet.dart';
import '../models/user.dart';
import '../services/sync/hub_client_mode.dart';
import '../services/sync/hub_join_link.dart';
import '../services/sync/hub_login_flow.dart';
import '../services/sync/sync_realtime.dart';
import '../state/app_settings_state.dart';
import '../state/license_controller.dart';
import '../state/auth_state.dart';
import '../state/branch_state.dart';
import '../state/hub_mode_state.dart';
import '../state/lan_sync_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_card.dart';
import '../widgets/app_page.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/app_text_field.dart';
import '../widgets/primary_button.dart';
import '../widgets/secondary_button.dart';
import '../widgets/section_header.dart';
import 'home_shell.dart';

/// دخول الموظف على سيرفر المدير مع بحث تلقائي على الشبكة.
class HubLoginScreen extends StatefulWidget {
  const HubLoginScreen({super.key, this.initialUrl = '', this.initialPin = ''});

  /// عنوان السيرفر الجاهز (من رابط ربط أو QR).
  final String initialUrl;

  /// رمز PIN الجاهز (من رابط ربط أو QR).
  final String initialPin;

  @override
  State<HubLoginScreen> createState() => _HubLoginScreenState();
}

class _HubLoginScreenState extends State<HubLoginScreen> {
  late final HubModeState _state;
  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _pinController = TextEditingController();
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  List<String> _foundHubs = <String>[];
  bool _discovering = false;
  bool _submitting = false;
  bool _obscure = true;
  String? _inlineError;

  @override
  void initState() {
    super.initState();
    _state = HubModeState(
      service: context.read<HubClientService>(),
      lanSync: context.read<LanSyncState>(),
      settingsRepository: context.read<SettingsRepository>(),
    );
    _state.addListener(_onState);
    _prefill();
  }

  Future<void> _prefill() async {
    try {
      final config = await context.read<HubClientService>().loadConfig();
      if (!mounted) return;
      setState(() {
        final url = widget.initialUrl.trim().isNotEmpty ? widget.initialUrl.trim() : config.hubUrl;
        if (url.isNotEmpty) {
          final normalized = normalizeHubUrl(url);
          _urlController.text = normalized.isNotEmpty ? normalized : url;
        }
        final pin = widget.initialPin.trim().isNotEmpty ? widget.initialPin.trim() : config.pin;
        if (pin.isNotEmpty) _pinController.text = pin;
        if (config.username.isNotEmpty) _usernameController.text = config.username;
      });
    } catch (_) {}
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

  /// مسح كود QR اللي بيظهر في تطبيق سيرفر الشبكة (فيه العنوان والـ PIN).
  Future<void> _scanQr() async {
    if (_submitting) return;
    final raw = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const FractionallySizedBox(
        heightFactor: 0.8,
        child: BarcodeScannerSheet(),
      ),
    );
    if (!mounted || raw == null) return;
    final target = parseHubJoinLink(raw);
    if (target == null) {
      setState(() => _inlineError = platformText(context.s, 'conn_qr_invalid'));
      return;
    }
    setState(() {
      _inlineError = null;
      _urlController.text = target.hubUrl;
      if (target.pin.isNotEmpty) _pinController.text = target.pin;
    });
  }

  Future<void> _searchHubs() async {
    if (_discovering || _submitting) return;
    final strings = context.s;
    setState(() {
      _discovering = true;
      _foundHubs = <String>[];
      _inlineError = null;
    });
    final urls = await _state.discover();
    if (!mounted) return;
    setState(() {
      _discovering = false;
      _foundHubs = urls;
      if (urls.length == 1) _urlController.text = urls.first;
    });
    if (urls.isEmpty) {
      final detail = _state.lastDiscovery;
      final key = (detail?.localNetworkBlocked ?? false)
          ? 'hub_login_search_blocked'
          : (detail?.noWifi ?? false)
              ? 'hub_login_search_no_network'
              : 'hub_login_search_none';
      setState(() => _inlineError = featureText(strings, key));
      showAppSnackBar(context, featureText(strings, key), type: AppSnackType.warning);
    } else {
      showAppSnackBar(
        context,
        featureFormat(strings, 'hub_login_search_found', <String, Object>{'count': urls.length}),
        type: AppSnackType.success,
      );
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final strings = context.s;
    final appSettings = context.read<AppSettingsState>();
    final rawInput = _urlController.text.trim();
    final joinTarget = parseHubJoinLink(rawInput);
    final url = joinTarget?.hubUrl ?? rawInput;
    final pin = (joinTarget != null && joinTarget.pin.isNotEmpty)
        ? joinTarget.pin
        : _pinController.text.trim();
    final username = _usernameController.text.trim();
    final password = _passwordController.text;
    if (joinTarget != null) {
      if (joinTarget.pin.isNotEmpty) _pinController.text = joinTarget.pin;
      setState(() => _urlController.text = joinTarget.hubUrl);
    }
    if (normalizeHubUrl(url).isEmpty) {
      _showError(featureText(strings, 'hub_login_err_invalid_url'));
      return;
    }
    if (username.isEmpty) {
      _showError(featureText(strings, 'hub_login_missing_username'));
      return;
    }
    if (password.isEmpty) {
      _showError(featureText(strings, 'hub_login_missing_password'));
      return;
    }
    setState(() {
      _submitting = true;
      _inlineError = null;
    });
    final lanSync = context.read<LanSyncState>();
    final authState = context.read<AuthState>();
    final hubService = context.read<HubClientService>();
    final okay = await _state.login(
      hubUrl: normalizeHubUrl(url),
      username: username,
      password: password,
      deviceId: lanSync.deviceId,
      deviceName: lanSync.deviceName,
      deviceModel: lanSync.deviceModel,
      pin: pin,
    );
    if (!mounted) return;
    final session = _state.lastSession;
    if (!okay || session == null) {
      final message = featureText(strings, hubLoginErrorKey(_state.error));
      setState(() {
        _submitting = false;
        _inlineError = message;
      });
      showAppSnackBar(context, message, type: AppSnackType.error);
      return;
    }
    try {
      if (session.business.isNotEmpty) {
        await appSettings.setBusiness(session.business);
      } else if (UserRole.fromString(session.role).isGeneralManager) {
        // سيرفر جديد لسه ما اتحددش نشاطه: المدير بيبعت نشاطه للسيرفر.
        await hubService.pushBusiness(appSettings.business.id);
      }
      await authState.signInWithHubSession(session);
      // الاتصال نجح، بس الجهاز لسه مقفول لأن السيرفر ما بعتش اشتراك (السيرفر
      // نفسه مش مفعّل أو نسخته أقدم من 3.0): نقول ده بوضوح بدل ما يبان إنه ما اتصلش.
      if (!mounted) return;
      final license = context.read<LicenseController>();
      if (license.isLocked && (session.license == null || session.license!.isEmpty)) {
        setState(() => _inlineError = featureText(strings, 'hub_login_server_no_license'));
      }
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
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _inlineError = featureText(strings, 'hub_login_err_generic');
      });
      return;
    }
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
  }

  void _showError(String message) {
    setState(() => _inlineError = message);
    if (!mounted) return;
    showAppSnackBar(context, message, type: AppSnackType.error);
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final errorColor = Theme.of(context).colorScheme.error;
    return AppPage(
      title: featureText(strings, 'hub_login_title'),
      body: ListView(
        padding: AppSpacing.pagePadding,
        children: <Widget>[
          AppCard(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(Icons.dns_outlined, color: colors.info),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    featureText(strings, 'hub_login_subtitle'),
                    style: TextStyle(color: colors.muted),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          SectionHeader(
            title: featureText(strings, 'hub_login_server_title'),
            icon: Icons.wifi_find_outlined,
          ),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                AppTextField(
                  controller: _urlController,
                  label: featureText(strings, 'hub_login_hub_url'),
                  hint: '192.168.1.20',
                  icon: Icons.link,
                  keyboardType: TextInputType.url,
                  enabled: !_submitting,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(featureText(strings, 'hub_login_url_hint_text'), style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: AppSpacing.sm),
                AppTextField(
                  controller: _pinController,
                  label: featureText(strings, 'hub_mode_pin'),
                  hint: featureText(strings, 'hub_mode_pin_hint'),
                  icon: Icons.pin_outlined,
                  enabled: !_submitting,
                ),
                if (supportsCameraScanner) ...<Widget>[
                  const SizedBox(height: AppSpacing.sm),
                  FilledButton.icon(
                    onPressed: _submitting ? null : _scanQr,
                    icon: const Icon(Icons.qr_code_scanner),
                    label: Text(platformText(strings, 'conn_connect')),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    platformText(strings, 'conn_connect_hint'),
                    style: TextStyle(color: colors.muted, fontSize: 12),
                  ),
                ],
                const SizedBox(height: AppSpacing.sm),
                AppSecondaryButton(
                  label: _discovering
                      ? featureText(strings, 'hub_login_searching')
                      : featureText(strings, 'hub_login_search'),
                  icon: Icons.search,
                  expanded: true,
                  onPressed: (_discovering || _submitting) ? null : _searchHubs,
                ),
                if (_foundHubs.isNotEmpty) ...<Widget>[
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    featureText(strings, 'hub_login_found_hubs'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  for (final hub in _foundHubs)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.dns_outlined),
                      title: Text(hub),
                      trailing: _urlController.text.trim() == hub
                          ? Icon(Icons.check_circle, color: colors.success)
                          : null,
                      onTap: _submitting
                          ? null
                          : () => setState(() => _urlController.text = hub),
                    ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          SectionHeader(
            title: featureText(strings, 'hub_login_account_title'),
            icon: Icons.person_outline,
          ),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                AppTextField(
                  controller: _usernameController,
                  label: featureText(strings, 'hub_mode_username'),
                  icon: Icons.badge_outlined,
                  enabled: !_submitting,
                ),
                const SizedBox(height: AppSpacing.sm),
                AppTextField(
                  controller: _passwordController,
                  label: featureText(strings, 'hub_mode_password'),
                  icon: Icons.lock_outline,
                  obscure: _obscure,
                  enabled: !_submitting,
                  onSubmitted: (_) => _submit(),
                  suffixIcon: IconButton(
                    icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  featureText(strings, 'hub_login_only_manager_note'),
                  style: TextStyle(color: colors.muted, fontSize: 12),
                ),
                if (_inlineError != null) ...<Widget>[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    _inlineError!,
                    style: TextStyle(color: errorColor, fontWeight: FontWeight.w600),
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                AppPrimaryButton(
                  label: _submitting
                      ? featureText(strings, 'hub_login_signing_in')
                      : featureText(strings, 'hub_login_submit'),
                  icon: Icons.login,
                  loading: _submitting,
                  expanded: true,
                  onPressed: _submitting ? null : _submit,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            featureText(strings, 'hub_login_sync_note'),
            style: TextStyle(color: colors.muted, fontSize: 12),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }
}
