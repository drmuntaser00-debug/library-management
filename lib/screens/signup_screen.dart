import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/auth_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../domain/verticals/business_template.dart';
import '../l10n/app_strings.dart';
import '../l10n/feature_strings.dart';
import '../l10n/platform_strings.dart';
import '../l10n/start_strings.dart';
import '../services/sync/hub_client_mode.dart';
import '../services/sync/hub_login_flow.dart';
import '../state/app_settings_state.dart';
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
  BusinessTemplate? _business;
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
    final strings = context.s;
    final business = _business;
    if (business == null) {
      showAppSnackBar(context, platformText(strings, 'signup_pick_business'), type: AppSnackType.warning);
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    final authState = context.read<AuthState>();
    final appSettings = context.read<AppSettingsState>();
    final settingsRepository = context.read<SettingsRepository>();
    setState(() => _isLoading = true);
    try {
      await authState.register(
        username: _usernameController.text.trim(),
        password: _passwordController.text,
        email: _emailController.text.trim().isEmpty ? null : _emailController.text.trim(),
        fullName: _fullNameController.text.trim().isEmpty ? null : _fullNameController.text.trim(),
      );
      // نوع النشاط بيتحدد مع الحساب: الشاشات والمصطلحات والوظائف بتتظبط عليه.
      await appSettings.setBusiness(business.id);
      await settingsRepository.setValue(kBusinessTypeSetting, business.id);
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
                        Expanded(child: Text('${strings.t('first_account_note')}\n${startText(strings, 'signup_offline_note')}')),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    platformText(strings, 'signup_business_title'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    platformText(strings, 'signup_business_desc'),
                    style: TextStyle(color: colors.muted, fontSize: 12.5),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _BusinessPicker(
                    selected: _business,
                    enabled: !_isLoading,
                    onSelected: (template) => setState(() => _business = template),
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

/// اختيار نوع النشاط وقت إنشاء الحساب: كارت لكل نشاط بأيقونته ووصفه.
class _BusinessPicker extends StatelessWidget {
  const _BusinessPicker({
    required this.selected,
    required this.onSelected,
    required this.enabled,
  });

  final BusinessTemplate? selected;
  final ValueChanged<BusinessTemplate> onSelected;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final lang = Localizations.localeOf(context).languageCode;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 420 ? 2 : 1;
        final width = (constraints.maxWidth - (columns - 1) * AppSpacing.sm) / columns;
        return Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: <Widget>[
            for (final template in <BusinessTemplate>[
              for (final id in const <String>['clinic', 'restaurant', 'study_cafe']) BusinessTemplate.byId(id),
              for (final t in BusinessTemplate.all)
                if (!const <String>['clinic', 'restaurant', 'study_cafe'].contains(t.id)) t,
            ])
              SizedBox(
                width: width,
                child: Material(
                  color: template == selected
                      ? scheme.primaryContainer
                      : scheme.surfaceContainerHighest.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    onTap: enabled ? () => onSelected(template) : null,
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Row(
                        children: <Widget>[
                          Icon(template.icon, color: template == selected ? scheme.primary : colors.muted),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  template.label(lang),
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                                Text(
                                  template.description(lang),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: colors.muted, fontSize: 11.5),
                                ),
                              ],
                            ),
                          ),
                          if (template == selected) Icon(Icons.check_circle, color: scheme.primary),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
