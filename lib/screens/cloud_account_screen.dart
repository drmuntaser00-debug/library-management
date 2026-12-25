import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../l10n/license_strings.dart';
import '../state/license_controller.dart';
import 'licensing/issue_codes_screen.dart';
import 'licensing/plan_license_screen.dart';

import '../data/repositories/settings_repository.dart';
import '../domain/verticals/business_template.dart';
import '../l10n/app_strings.dart';
import '../l10n/cloud_strings.dart';
import '../services/cloud/cloud_account_service.dart';
import '../services/sync/outbox_sync_service.dart';
import '../state/app_settings_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/app_text_field.dart';
import '../widgets/confirm_dialog.dart';

/// «الحساب الأونلاين»: صاحب المحل يعمل حساب للمحل على المنصة أو يدخل بيه،
/// والبيانات بتتزامن مع السحابة، وبيشوف حالة الاشتراك.
class CloudAccountScreen extends StatefulWidget {
  const CloudAccountScreen({super.key});

  @override
  State<CloudAccountScreen> createState() => _CloudAccountScreenState();
}

class _CloudAccountScreenState extends State<CloudAccountScreen> {
  final GlobalKey<FormState> _form = GlobalKey<FormState>();
  final TextEditingController _store = TextEditingController();
  final TextEditingController _name = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  bool _signUp = false;
  bool _syncing = false;
  late String _business;

  @override
  void initState() {
    super.initState();
    _business = context.read<AppSettingsState>().business.id;
  }

  @override
  void dispose() {
    _store.dispose();
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  String _error(AppStrings strings, Object error) {
    final code = error is CloudAccountException ? error.code : context.read<CloudAccountService>().lastError;
    return cloudText(strings, 'cloud_err_${(code ?? 'CLOUD_ERROR').toLowerCase()}');
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final strings = context.s;
    final cloud = context.read<CloudAccountService>();
    final settings = context.read<AppSettingsState>();
    final repo = context.read<SettingsRepository>();
    try {
      if (_signUp) {
        await cloud.signUp(
          storeName: _store.text,
          business: _business,
          name: _name.text,
          email: _email.text,
          password: _password.text,
        );
      } else {
        await cloud.signIn(email: _email.text, password: _password.text);
      }
      // نوع النشاط بييجي من حساب المحل.
      final business = cloud.business.isNotEmpty ? cloud.business : _business;
      await settings.setBusiness(business);
      await repo.setValue(kBusinessTypeSetting, business);
      _password.clear();
      if (!mounted) return;
      showAppSnackBar(context, cloudText(strings, 'cloud_signed_in'), type: AppSnackType.success);
      await _syncNow();
    } catch (e) {
      if (mounted) showAppSnackBar(context, _error(strings, e), type: AppSnackType.error);
    }
  }

  Future<void> _syncNow() async {
    if (_syncing) return;
    final strings = context.s;
    final sync = context.read<OutboxSyncService>();
    setState(() => _syncing = true);
    await sync.syncNow();
    if (!mounted) return;
    setState(() => _syncing = false);
    final error = sync.lastError;
    showAppSnackBar(
      context,
      error == null ? cloudText(strings, 'cloud_synced') : cloudText(strings, 'cloud_err_sync'),
      type: error == null ? AppSnackType.success : AppSnackType.warning,
    );
  }

  Future<void> _signOut() async {
    final strings = context.s;
    final ok = await showConfirmDialog(
      context,
      title: cloudText(strings, 'cloud_sign_out'),
      message: cloudText(strings, 'cloud_sign_out_confirm'),
      confirmLabel: cloudText(strings, 'cloud_sign_out'),
      cancelLabel: strings.t('cancel'),
      danger: true,
    );
    if (!ok || !mounted) return;
    await context.read<CloudAccountService>().signOut();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final cloud = context.watch<CloudAccountService>();
    return Scaffold(
      appBar: AppBar(title: Text(cloudText(strings, 'cloud_title'))),
      body: cloud.isSignedIn ? _account(context, cloud) : _signInForm(context, cloud),
    );
  }

  Widget _account(BuildContext context, CloudAccountService cloud) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final theme = Theme.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final sync = context.watch<OutboxSyncService>();
    final license = context.watch<LicenseController>();
    final business = BusinessTemplate.byId(cloud.business.isEmpty ? null : cloud.business);
    final last = sync.lastSyncAt;
    final planColor = license.isLocked
        ? colors.danger
        : (license.access == LicenseAccess.trial ? colors.info : colors.success);
    final expires = license.state.expiresAt;
    final planLine = license.isLocked
        ? licText(strings, 'lic_status_locked')
        : expires == null
            ? licText(strings, 'lic_ends_never')
            : licText(strings, 'lic_ends_at', <String, Object>{'date': DateFormat('yyyy/MM/dd').format(expires)});
    return ListView(
      padding: AppSpacing.pagePadding,
      children: <Widget>[
        AppCard(
          child: Row(
            children: <Widget>[
              CircleAvatar(
                radius: 24,
                backgroundColor: colors.success.withValues(alpha: 0.15),
                child: Icon(business.icon, color: colors.success),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(cloud.teamName, style: theme.textTheme.titleMedium),
                    Text(
                      '${business.label(lang)} • ${cloud.user?.email ?? ''}',
                      style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: <Widget>[
              ListTile(
                leading: Icon(Icons.workspace_premium_outlined, color: planColor),
                title: Text(cloudText(strings, 'cloud_plan')),
                subtitle: Text(planLine, style: TextStyle(color: planColor)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const PlanLicenseScreen()),
                ),
              ),
              if (cloud.isPlatformAdmin) ...<Widget>[
                const Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.key_outlined, color: colors.info),
                  title: Text(licText(strings, 'issue_title')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const IssueCodesScreen()),
                  ),
                ),
              ],
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.cloud_sync_outlined),
                title: Text(cloudText(strings, 'cloud_last_sync')),
                subtitle: Text(
                  last == null ? cloudText(strings, 'cloud_never') : DateFormat('yyyy/MM/dd HH:mm').format(last),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.pending_actions_outlined),
                title: Text(cloudText(strings, 'cloud_pending')),
                subtitle: Text('${sync.pendingCount}'),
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
          label: Text(cloudText(strings, 'cloud_sync_now')),
        ),
        const SizedBox(height: AppSpacing.sm),
        OutlinedButton.icon(
          onPressed: cloud.busy ? null : _signOut,
          icon: Icon(Icons.logout, color: colors.danger),
          label: Text(cloudText(strings, 'cloud_sign_out'), style: TextStyle(color: colors.danger)),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(cloudText(strings, 'cloud_how'), style: theme.textTheme.bodySmall?.copyWith(color: colors.muted)),
      ],
    );
  }

  Widget _signInForm(BuildContext context, CloudAccountService cloud) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    return SingleChildScrollView(
      padding: AppSpacing.pagePadding,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(cloudText(strings, 'cloud_intro'), style: TextStyle(color: colors.muted)),
                const SizedBox(height: AppSpacing.md),
                SegmentedButton<bool>(
                  segments: <ButtonSegment<bool>>[
                    ButtonSegment<bool>(value: false, label: Text(cloudText(strings, 'cloud_sign_in'))),
                    ButtonSegment<bool>(value: true, label: Text(cloudText(strings, 'cloud_create'))),
                  ],
                  selected: <bool>{_signUp},
                  onSelectionChanged: (value) => setState(() => _signUp = value.first),
                ),
                const SizedBox(height: AppSpacing.lg),
                if (_signUp) ...<Widget>[
                  AppTextField(
                    controller: _store,
                    label: cloudText(strings, 'cloud_store_name'),
                    icon: Icons.storefront_outlined,
                    validator: (v) => (v == null || v.trim().length < 2) ? cloudText(strings, 'cloud_required') : null,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<String>(
                    initialValue: _business,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: cloudText(strings, 'cloud_business'),
                      prefixIcon: const Icon(Icons.category_outlined),
                    ),
                    items: <DropdownMenuItem<String>>[
                      for (final t in BusinessTemplate.all)
                        DropdownMenuItem<String>(
                          value: t.id,
                          child: Row(
                            children: <Widget>[
                              Icon(t.icon, size: 18),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(child: Text(t.label(lang), overflow: TextOverflow.ellipsis)),
                            ],
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(() => _business = v ?? _business),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    controller: _name,
                    label: strings.t('full_name'),
                    icon: Icons.person_outline,
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                AppTextField(
                  controller: _email,
                  label: cloudText(strings, 'cloud_email'),
                  icon: Icons.email_outlined,
                  keyboardType: TextInputType.emailAddress,
                  validator: (v) =>
                      (v == null || !v.contains('@') || !v.contains('.')) ? strings.t('email_invalid') : null,
                ),
                const SizedBox(height: AppSpacing.md),
                AppTextField(
                  controller: _password,
                  label: strings.t('password'),
                  icon: Icons.lock_outline,
                  obscure: true,
                  validator: (v) => (v == null || v.length < 8) ? cloudText(strings, 'cloud_password_min') : null,
                ),
                const SizedBox(height: AppSpacing.xl),
                FilledButton.icon(
                  onPressed: cloud.busy ? null : _submit,
                  icon: cloud.busy
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(_signUp ? Icons.add_business_outlined : Icons.login),
                  label: Text(cloudText(strings, _signUp ? 'cloud_create' : 'cloud_sign_in')),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(cloudText(strings, 'cloud_offline_note'), style: TextStyle(color: colors.muted, fontSize: 12)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
