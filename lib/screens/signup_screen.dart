import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/auth_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/feature_strings.dart';
import '../services/sync/hub_client_mode.dart';
import '../services/sync/hub_login_flow.dart';
import '../state/auth_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_card.dart';
import '../widgets/app_page.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/app_text_field.dart';
import '../widgets/primary_button.dart';
import 'home_shell.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _fullNameController = TextEditingController();
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController = TextEditingController();
  bool _isLoading = false;
  bool _checking = true;
  bool _allowed = false;

  @override
  void initState() {
    super.initState();
    _checkPolicy();
  }

  Future<void> _checkPolicy() async {
    var count = 0;
    var hubClient = false;
    try {
      count = await context.read<AuthRepository>().countUsers();
    } catch (_) {}
    try {
      final config = await context.read<HubClientService>().loadConfig();
      hubClient = config.isClient && config.isConfigured;
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _checking = false;
      _allowed = LocalAuthPolicy.allowLocalSignup(
        hubClientConfigured: hubClient,
        localUserCount: count,
      );
    });
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _signup() async {
    if (!_formKey.currentState!.validate()) return;
    final strings = context.s;
    final authState = context.read<AuthState>();
    setState(() => _isLoading = true);
    try {
      await authState.register(
        username: _usernameController.text.trim(),
        password: _passwordController.text,
        email: _emailController.text.trim().isEmpty ? null : _emailController.text.trim(),
        fullName: _fullNameController.text.trim().isEmpty ? null : _fullNameController.text.trim(),
      );
      if (!mounted) return;
      showAppSnackBar(context, strings.t('signup_done'), type: AppSnackType.success);
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => const HomeShell()),
        (route) => false,
      );
    } catch (error) {
      if (mounted) {
        showAppSnackBar(
          context,
          strings.f('error_with', <String, Object>{'message': '$error'}),
          type: AppSnackType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    if (_checking) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!_allowed) {
      return AppPage(
        title: strings.t('signup_title'),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: AppCard(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(Icons.lock_outline, color: colors.warning),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      featureText(strings, 'signup_blocked_note'),
                      style: TextStyle(color: colors.muted),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return AppPage(
      title: strings.t('signup_title'),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  AppCard(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Row(
                      children: <Widget>[
                        Icon(Icons.info_outline, color: colors.info),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(child: Text(strings.t('first_account_note'))),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  AppTextField(
                    controller: _fullNameController,
                    label: strings.t('full_name'),
                    icon: Icons.person,
                    enabled: !_isLoading,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    controller: _usernameController,
                    label: strings.t('username'),
                    icon: Icons.badge_outlined,
                    enabled: !_isLoading,
                    validator: (value) {
                      if (value == null || value.trim().length < 3) {
                        return strings.t('username_min_length');
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    controller: _emailController,
                    label: strings.t('email_optional'),
                    icon: Icons.email_outlined,
                    keyboardType: TextInputType.emailAddress,
                    enabled: !_isLoading,
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) return null;
                      if (!value.contains('@') || !value.contains('.')) {
                        return strings.t('email_invalid');
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    controller: _passwordController,
                    label: strings.t('password'),
                    icon: Icons.lock_outline,
                    obscure: true,
                    enabled: !_isLoading,
                    validator: (value) {
                      if (value == null || value.length < 6) {
                        return strings.t('password_min_length');
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    controller: _confirmPasswordController,
                    label: strings.t('confirm_password'),
                    icon: Icons.lock,
                    obscure: true,
                    enabled: !_isLoading,
                    validator: (value) {
                      if (value != _passwordController.text) {
                        return strings.t('password_mismatch');
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  AppPrimaryButton(
                    label: strings.t('signup_submit'),
                    icon: Icons.person_add_alt_1,
                    loading: _isLoading,
                    expanded: true,
                    onPressed: _signup,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
