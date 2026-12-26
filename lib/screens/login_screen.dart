import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/repositories/auth_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/feature_strings.dart';
import '../l10n/start_strings.dart';
import '../services/sync/hub_client_mode.dart';
import '../services/sync/hub_login_flow.dart';
import '../domain/verticals/activity_layout.dart';
import '../state/app_settings_state.dart';
import '../state/auth_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/app_text_field.dart';
import '../widgets/primary_button.dart';
import '../widgets/secondary_button.dart';
import 'home_shell.dart';
import 'hub_login_screen.dart';
import 'password_reset_screen.dart';
import 'signup_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _rememberMe = true;

  int _localUserCount = 0;
  bool _hubConfigured = false;
  String _hubUrl = '';
  String _hubUser = '';
  bool _infoLoaded = false;

  @override
  void initState() {
    super.initState();
    _loadRemembered();
    _loadAuthInfo();
  }

  Future<void> _loadAuthInfo() async {
    try {
      final count = await context.read<AuthRepository>().countUsers();
      final config = await context.read<HubClientService>().loadConfig();
      if (!mounted) return;
      setState(() {
        _localUserCount = count;
        _hubConfigured = config.isClient && config.isConfigured;
        _hubUrl = config.hubUrl;
        _hubUser = config.username;
        _infoLoaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _infoLoaded = true);
    }
  }

  Future<void> _openHubLogin() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const HubLoginScreen()),
    );
    if (mounted) _loadAuthInfo();
  }

  Future<void> _openSignup() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const SignupScreen()),
    );
    if (mounted) _loadAuthInfo();
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _loadRemembered() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('remembered_username');
    final remember = prefs.getBool('remember_me') ?? true;
    if (!mounted) return;
    setState(() {
      _rememberMe = remember;
      if (remember && saved != null && saved.isNotEmpty) {
        _usernameController.text = saved;
      }
    });
  }

  Future<void> _saveRemembered(String username) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('remember_me', _rememberMe);
    if (_rememberMe) {
      await prefs.setString('remembered_username', username);
    } else {
      await prefs.remove('remembered_username');
    }
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    final strings = context.s;
    final authState = context.read<AuthState>();
    setState(() => _isLoading = true);
    try {
      final username = _usernameController.text.trim();
      await authState.login(username, _passwordController.text);
      await _saveRemembered(username);
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => const HomeShell()),
        (route) => false,
      );
    } catch (_) {
      if (mounted) {
        showAppSnackBar(context, strings.t('login_failed'), type: AppSnackType.error);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _openPasswordReset() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const PasswordResetScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final scheme = Theme.of(context).colorScheme;
    final colors = AppColors.of(context);
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[scheme.primary.withOpacity(0.12), colors.card],
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: scheme.primary,
                        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                      ),
                      child: Icon(Icons.local_library_outlined, size: 38, color: scheme.onPrimary),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      strings.t(activityAppTitleKey(context.watch<AppSettingsState>().business.id)),
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      strings.t('login_subtitle'),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.muted),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    if (_hubConfigured) ...<Widget>[
                      AppCard(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Icon(Icons.dns_outlined, color: colors.info),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                featureFormat(strings, 'hub_login_local_hint', <String, Object>{
                                  'url': _hubUrl,
                                  'user': _hubUser,
                                }),
                                style: TextStyle(color: colors.muted, fontSize: 12.5),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    if (!_infoLoaded)
                      const Padding(
                        padding: EdgeInsets.all(AppSpacing.lg),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (LocalAuthPolicy.showLocalLogin(
                      hubClientConfigured: _hubConfigured,
                      localUserCount: _localUserCount,
                    ))
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          AppTextField(
                            controller: _usernameController,
                            label: strings.t('username'),
                            hint: strings.t('username_hint'),
                            icon: Icons.person_outline,
                            enabled: !_isLoading,
                            validator: (value) => (value == null || value.trim().isEmpty)
                                ? strings.t('username_required')
                                : null,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          AppTextField(
                            controller: _passwordController,
                            label: strings.t('password'),
                            hint: strings.t('password_hint'),
                            icon: Icons.lock_outline,
                            obscure: _obscurePassword,
                            enabled: !_isLoading,
                            onSubmitted: (_) => _login(),
                            suffixIcon: IconButton(
                              icon: Icon(_obscurePassword ? Icons.visibility_off : Icons.visibility),
                              onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                            ),
                            validator: (value) {
                              if (value == null || value.isEmpty) return strings.t('password_required');
                              if (value.length < 6) return strings.t('password_min_length');
                              return null;
                            },
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Row(
                            children: <Widget>[
                              Checkbox(
                                value: _rememberMe,
                                onChanged: _isLoading
                                    ? null
                                    : (value) => setState(() => _rememberMe = value ?? false),
                              ),
                              Expanded(child: Text(strings.t('remember_username'))),
                              TextButton(
                                onPressed: _isLoading ? null : _openPasswordReset,
                                child: Text(strings.t('forgot_password')),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.md),
                          AppPrimaryButton(
                            label: _isLoading ? strings.t('signing_in') : strings.t('sign_in'),
                            icon: Icons.login,
                            loading: _isLoading,
                            expanded: true,
                            onPressed: _login,
                          ),
                        ],
                      ),
                    ),
                    if (_infoLoaded &&
                        LocalAuthPolicy.allowLocalSignup(
                          hubClientConfigured: _hubConfigured,
                          localUserCount: _localUserCount,
                        )) ...<Widget>[
                      _StartGuide(
                        busy: _isLoading,
                        onServer: _openHubLogin,
                        onAlone: _openSignup,
                      ),
                    ],
                    if (_infoLoaded &&
                        !_hubConfigured &&
                        _localUserCount > 0 &&
                        !LocalAuthPolicy.allowLocalSignup(
                          hubClientConfigured: _hubConfigured,
                          localUserCount: _localUserCount,
                        )) ...<Widget>[
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        featureText(strings, 'signup_closed_note'),
                        style: TextStyle(color: colors.muted, fontSize: 12),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const SizedBox(height: AppSpacing.md),
                    if (_infoLoaded &&
                        _hubConfigured &&
                        _localUserCount == 0) ...<Widget>[
                      Text(
                        featureText(strings, 'hub_login_only_hub_hint'),
                        style: TextStyle(color: colors.muted, fontSize: 12),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    if (_infoLoaded &&
                        LocalAuthPolicy.allowLocalSignup(
                          hubClientConfigured: _hubConfigured,
                          localUserCount: _localUserCount,
                        ))
                      const SizedBox.shrink()
                    else if (_hubConfigured && _localUserCount == 0)
                      AppPrimaryButton(
                        label: featureText(strings, 'hub_login_button'),
                        icon: Icons.dns_outlined,
                        expanded: true,
                        onPressed: _isLoading ? null : _openHubLogin,
                      )
                    else
                      AppSecondaryButton(
                        label: featureText(strings, 'hub_login_button'),
                        icon: Icons.dns_outlined,
                        expanded: true,
                        onPressed: _isLoading ? null : _openHubLogin,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}


/// أول تشغيل: طريقتين واضحتين للدخول، وكلهم من غير نت.
class _StartGuide extends StatelessWidget {
  const _StartGuide({required this.busy, required this.onServer, required this.onAlone});

  final bool busy;
  final VoidCallback onServer;
  final VoidCallback onAlone;

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final theme = Theme.of(context);
    String t(String key) => startText(strings, key);
    Widget step(int n, String text) => Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text('$n. $text', style: theme.textTheme.bodySmall),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(t('start_title'), style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
        const SizedBox(height: AppSpacing.xs),
        Text(t('start_body'), style: TextStyle(color: colors.muted, fontSize: 12.5), textAlign: TextAlign.center),
        const SizedBox(height: AppSpacing.md),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(children: <Widget>[
                Icon(Icons.dns_outlined, color: colors.info),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: Text(t('start_server_title'), style: theme.textTheme.titleSmall)),
              ]),
              step(1, t('start_server_1')),
              step(2, t('start_server_2')),
              step(3, t('start_server_3')),
              const SizedBox(height: AppSpacing.md),
              AppPrimaryButton(
                label: t('start_server_button'),
                icon: Icons.qr_code_scanner,
                expanded: true,
                onPressed: busy ? null : onServer,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(children: <Widget>[
                Icon(Icons.phone_android, color: colors.muted),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: Text(t('start_alone_title'), style: theme.textTheme.titleSmall)),
              ]),
              const SizedBox(height: 4),
              Text(t('start_alone_body'), style: theme.textTheme.bodySmall),
              const SizedBox(height: AppSpacing.md),
              AppSecondaryButton(
                label: t('start_alone_button'),
                icon: Icons.person_add_alt_1,
                expanded: true,
                onPressed: busy ? null : onAlone,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(t('start_staff_hint'), style: TextStyle(color: colors.muted, fontSize: 12), textAlign: TextAlign.center),
      ],
    );
  }
}
