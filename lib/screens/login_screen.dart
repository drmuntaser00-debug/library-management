import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/repositories/auth_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/feature_strings.dart';
import '../services/sync/hub_client_mode.dart';
import '../services/sync/hub_login_flow.dart';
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

  void _showForgotPasswordDialog() {
    final strings = context.s;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.t('forgot_password_title')),
        content: Text(strings.t('forgot_password_body')),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(strings.t('ok')),
          ),
        ],
      ),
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
                      strings.t('app_name'),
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
                                onPressed: _isLoading ? null : _showForgotPasswordDialog,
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
                      const SizedBox(height: AppSpacing.md),
                      AppCard(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Text(
                              strings.t('first_account_note'),
                              style: TextStyle(color: colors.muted, fontSize: 12.5),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            AppSecondaryButton(
                              label: featureText(strings, 'signup_first_admin'),
                              icon: Icons.person_add_alt_1,
                              expanded: true,
                              onPressed: _isLoading ? null : _openSignup,
                            ),
                          ],
                        ),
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
                    if (_hubConfigured && _localUserCount == 0)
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
