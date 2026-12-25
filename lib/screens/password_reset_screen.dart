import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/auth_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/password_reset_strings.dart';
import '../services/security/password_reset_policy.dart';
import '../services/sync/hub_access_policy.dart';
import '../services/sync/hub_client_mode.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_card.dart';
import '../widgets/app_page.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/app_text_field.dart';
import '../widgets/primary_button.dart';

/// شاشة «نسيت كلمة المرور؟»: متاحة من جهاز المدير/السيرفر فقط.
class PasswordResetScreen extends StatefulWidget {
  const PasswordResetScreen({super.key});

  @override
  State<PasswordResetScreen> createState() => _PasswordResetScreenState();
}

class _PasswordResetScreenState extends State<PasswordResetScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();
  bool _checking = true;
  bool _allowed = false;
  bool _isClientDevice = false;
  bool _hasManagerAccount = false;
  bool _isLoading = false;
  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
    _checkPolicy();
  }

  Future<void> _checkPolicy() async {
    var isClient = false;
    var hasManager = false;
    try {
      final config = await context.read<HubClientService>().loadConfig();
      isClient = config.isClient && config.isConfigured;
    } catch (_) {}
    try {
      final users = await context.read<AuthRepository>().listUsers();
      hasManager = users.any((user) => HubAccessPolicy.isManagerRole(user.role));
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _checking = false;
      _isClientDevice = isClient;
      _hasManagerAccount = hasManager;
      _allowed = PasswordResetPolicy.canResetOnDevice(
        isClientDevice: isClient,
        hasManagerAccount: hasManager,
      );
    });
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  String _messageFor(AppStrings strings, PasswordResetCheck check) {
    switch (check) {
      case PasswordResetCheck.ok:
        return '';
      case PasswordResetCheck.deviceNotManager:
        return passwordResetText(strings, 'password_reset_device_only');
      case PasswordResetCheck.usernameRequired:
        return passwordResetText(strings, 'password_reset_user_required');
      case PasswordResetCheck.userNotFound:
        return passwordResetText(strings, 'password_reset_user_not_found');
      case PasswordResetCheck.passwordTooShort:
        return passwordResetText(strings, 'password_reset_min_length');
      case PasswordResetCheck.passwordMismatch:
        return passwordResetText(strings, 'password_reset_mismatch');
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final strings = context.s;
    final repository = context.read<AuthRepository>();
    final username = _usernameController.text.trim();
    setState(() => _isLoading = true);
    try {
      final user = await repository.findByUsername(username);
      final check = PasswordResetPolicy.checkRequest(
        isClientDevice: _isClientDevice,
        hasManagerAccount: _hasManagerAccount,
        username: username,
        user: user,
        newPassword: _passwordController.text,
        confirmPassword: _confirmController.text,
      );
      if (check != PasswordResetCheck.ok) {
        if (!mounted) return;
        showAppSnackBar(context, _messageFor(strings, check), type: AppSnackType.error);
        return;
      }
      final userId = user?.id;
      if (user == null || userId == null) {
        if (!mounted) return;
        showAppSnackBar(
          context,
          _messageFor(strings, PasswordResetCheck.userNotFound),
          type: AppSnackType.error,
        );
        return;
      }
      await repository.updatePassword(userId, _passwordController.text);
      if (!mounted) return;
      showAppSnackBar(
        context,
        passwordResetFormat(strings, 'password_reset_success', <String, Object>{'user': user.username}),
        type: AppSnackType.success,
      );
      Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        showAppSnackBar(
          context,
          passwordResetFormat(strings, 'password_reset_failed', <String, Object>{'error': '$error'}),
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
        title: passwordResetText(strings, 'password_reset_title'),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: AppCard(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(Icons.lock_outline, color: colors.muted),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          passwordResetText(strings, 'password_reset_device_only'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          passwordResetText(strings, 'password_reset_device_only_body'),
                          style: TextStyle(color: colors.muted, fontSize: 12.5),
                        ),
                      ],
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
      title: passwordResetText(strings, 'password_reset_title'),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Text(
                          passwordResetText(strings, 'password_reset_note'),
                          style: TextStyle(color: colors.muted, fontSize: 12.5),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        AppTextField(
                          controller: _usernameController,
                          label: passwordResetText(strings, 'password_reset_username'),
                          hint: passwordResetText(strings, 'password_reset_username_hint'),
                          icon: Icons.person_outline,
                          enabled: !_isLoading,
                          validator: (value) =>
                              PasswordResetPolicy.checkUsername(value) == PasswordResetCheck.ok
                                  ? null
                                  : passwordResetText(strings, 'password_reset_user_required'),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        AppTextField(
                          controller: _passwordController,
                          label: passwordResetText(strings, 'password_reset_new_password'),
                          icon: Icons.lock_outline,
                          obscure: _obscurePassword,
                          enabled: !_isLoading,
                          suffixIcon: IconButton(
                            icon: Icon(_obscurePassword ? Icons.visibility_off : Icons.visibility),
                            onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                          ),
                          validator: (value) =>
                              PasswordResetPolicy.checkNewPassword(
                                    password: value,
                                    confirmPassword: _confirmController.text,
                                  ) ==
                                      PasswordResetCheck.passwordTooShort
                                  ? passwordResetText(strings, 'password_reset_min_length')
                                  : null,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        AppTextField(
                          controller: _confirmController,
                          label: passwordResetText(strings, 'password_reset_confirm'),
                          icon: Icons.lock_outline,
                          obscure: _obscurePassword,
                          enabled: !_isLoading,
                          onSubmitted: (_) => _submit(),
                          validator: (value) =>
                              PasswordResetPolicy.checkNewPassword(
                                    password: _passwordController.text,
                                    confirmPassword: value,
                                  ) ==
                                      PasswordResetCheck.passwordMismatch
                                  ? passwordResetText(strings, 'password_reset_mismatch')
                                  : null,
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        AppPrimaryButton(
                          label: _isLoading
                              ? passwordResetText(strings, 'password_reset_saving')
                              : passwordResetText(strings, 'password_reset_submit'),
                          icon: Icons.key_outlined,
                          loading: _isLoading,
                          expanded: true,
                          onPressed: _submit,
                        ),
                      ],
                    ),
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
