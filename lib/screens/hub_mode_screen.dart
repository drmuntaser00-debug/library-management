import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/repositories/auth_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/feature_strings.dart';
import '../models/user.dart';
import '../navigation/home_section.dart';
import '../services/licensing/license_plans.dart';
import '../services/sync/hub_client_mode.dart';
import '../state/auth_state.dart';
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

/// شاشة وضع جهاز المدير (سيرفر) ووضع الموظف (كلاينت) على الشبكة المحلية.
class HubModeScreen extends StatefulWidget {
  const HubModeScreen({super.key});

  @override
  State<HubModeScreen> createState() => _HubModeScreenState();
}

class _HubModeScreenState extends State<HubModeScreen> {
  late final HubModeState _state;
  final TextEditingController _urlController = TextEditingController();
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
      if (mounted && _state.config.hubUrl.isNotEmpty) {
        _urlController.text = _state.config.hubUrl;
      }
    });
  }

  void _onState() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _state.removeListener(_onState);
    _urlController.dispose();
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
    final url = _urlController.text.trim();
    if (url.isEmpty) {
      showAppSnackBar(context, featureText(strings, 'hub_mode_need_url'), type: AppSnackType.warning);
      return;
    }
    final ok = await _state.login(
      hubUrl: url,
      username: _usernameController.text.trim(),
      password: _passwordController.text,
    );
    if (!mounted) return;
    if (!ok) {
      showAppSnackBar(context, featureText(strings, 'hub_mode_login_failed'), type: AppSnackType.error);
      return;
    }
    final session = _state.lastSession;
    if (session != null) {
      await _adoptLocalUser(session);
    }
  }

  /// بعد نجاح الدخول على المركز: ننشئ/نحدّث مستخدماً محلياً بنفس الدور والوظيفة
  /// حتى تعمل الشاشات والصلاحيات وشاشة البداية حسب الوظيفة على جهاز الموظف.
  Future<void> _adoptLocalUser(HubClientSession session) async {
    final authRepository = context.read<AuthRepository>();
    final authState = context.read<AuthState>();
    final role = UserRole.fromString(session.role);
    final jobTitle = session.jobTitle.trim().isEmpty ? null : session.jobTitle.trim();
    try {
      final existing = await authRepository.findByUsername(session.username);
      User user;
      if (existing == null) {
        user = await authRepository.createUser(
          username: session.username,
          password: _passwordController.text.length >= 6 ? _passwordController.text : 'hubuser123',
          fullName: session.displayName,
          role: role,
          jobTitle: jobTitle,
        );
      } else {
        user = existing.copyWith(
          fullName: session.displayName.isEmpty ? existing.fullName : session.displayName,
          role: role,
          jobTitle: jobTitle ?? existing.jobTitle,
        );
        await authRepository.updateUser(user);
      }
      await authState.signInWithUser(user);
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
    final license = context.watch<LicenseController>().state;
    if (!license.hasFeature(LicenseFeature.hub) && !license.isTrial) {
      return AppPage(
        title: featureText(strings, 'hub_mode_title'),
        body: const LicenseLockedView(section: HomeSection.settings),
      );
    }
    final address = _state.hostAddress;
    final pin = _state.pin;
    final clientConfig = _state.config;
    final lastSync = _state.lastSyncAt;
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
                  const SizedBox(height: AppSpacing.sm),
                  Center(
                    child: QrCodeView(
                      data: '{"hub":"$address","pin":"$pin"}',
                      size: 170,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    featureText(strings, 'hub_mode_qr_hint'),
                    style: TextStyle(color: colors.muted, fontSize: 12),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    '${featureText(strings, 'hub_mode_devices')}: ${_state.lanSync.devices.length}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (_state.lanSync.devices.isEmpty)
                    Text(
                      featureText(strings, 'hub_mode_no_devices'),
                      style: TextStyle(color: colors.muted, fontSize: 12),
                    ),
                  for (final device in _state.lanSync.devices)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '• ${device['name']} (${device['deviceId']})',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                ],
              ],
            ),
          ),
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
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }
}
