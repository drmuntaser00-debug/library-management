import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/auth_repository.dart';
import '../data/repositories/branch_repository.dart';
import '../domain/verticals/job_titles.dart';
import '../domain/verticals/role_templates.dart';
import '../l10n/app_strings.dart';
import '../l10n/feature_strings.dart';
import '../l10n/permission_strings.dart';
import '../models/models.dart';
import '../services/security/permissions.dart';
import '../services/sync/hub_client_mode.dart';
import '../state/app_settings_state.dart';
import '../state/auth_state.dart';
import '../state/branch_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/app_text_field.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/empty_state.dart';
import '../widgets/loading_state.dart';
import '../widgets/primary_button.dart';
import '../widgets/status_badge.dart';
import 'user_screens_screen.dart';

class UserManagementScreen extends StatefulWidget {
  const UserManagementScreen({super.key});

  @override
  State<UserManagementScreen> createState() => _UserManagementScreenState();
}

class _UserManagementScreenState extends State<UserManagementScreen> {
  bool _loading = true;
  bool _clientDevice = false;
  List<User> _users = <User>[];
  List<Branch> _branches = <Branch>[];

  @override
  void initState() {
    super.initState();
    _loadDeviceMode();
    _load();
  }

  /// هل الجهاز ده عميل مربوط بسيرفر؟ لو اه، حسابات المدير العام مش بتتعمل
  /// من هنا — بتتعمل من تطبيق «سيرفر الشبكة» بس.
  Future<void> _loadDeviceMode() async {
    try {
      final config = await context.read<HubClientService>().loadConfig();
      if (!mounted) return;
      setState(() => _clientDevice = config.isClient && config.isConfigured);
    } catch (_) {}
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final users = await context.read<AuthRepository>().listUsers();
      final branches = await context.read<BranchRepository>().list();
      if (!mounted) return;
      setState(() {
        _users = users;
        _branches = branches;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<UserRole> _availableRoles() {
    final settings = context.read<AppSettingsState>();
    final roles = <UserRole>[
      UserRole.admin,
      UserRole.branch_manager,
      ...rolesForTemplate(settings.business),
    ];
    final unique = <UserRole>[];
    for (final role in roles) {
      if (_clientDevice && role.isGeneralManager) continue;
      if (!unique.contains(role)) unique.add(role);
    }
    return unique;
  }

  String _roleLabel(UserRole role) => roleLabel(role, context.read<AppSettingsState>().languageCode);

  String _branchName(int id) {
    for (final b in _branches) {
      if (b.id == id) return b.name;
    }
    return 'فرع #$id';
  }

  Future<void> _addUser() async {
    final strings = context.s;
    final languageCode = context.read<AppSettingsState>().languageCode;
    final roles = _availableRoles();
    final usernameController = TextEditingController();
    final fullNameController = TextEditingController();
    final emailController = TextEditingController();
    final passwordController = TextEditingController();
    UserRole role = roles.contains(UserRole.cashier) ? UserRole.cashier : roles.first;
    final businessId = context.read<AppSettingsState>().business.id;
    final jobPresets = jobTitlePresetsFor(businessId);
    final branches = _branches.isNotEmpty
        ? _branches
        : await context.read<BranchRepository>().list();
    final preferredBranchId = context.read<BranchState>().currentBranchId;
    int? branchId;
    if (branches.isNotEmpty) {
      branchId = branches.any((b) => b.id == preferredBranchId)
          ? preferredBranchId
          : branches.first.id;
    }
    String? branchError;
    String? jobTitle;
    final formKey = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(strings.t('add_user')),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    AppTextField(
                      controller: usernameController,
                      label: strings.t('username'),
                      icon: Icons.badge_outlined,
                      validator: (v) =>
                          (v == null || v.trim().length < 3) ? strings.t('username_min_length') : null,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppTextField(
                      controller: fullNameController,
                      label: strings.t('full_name'),
                      icon: Icons.person_outline,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppTextField(
                      controller: emailController,
                      label: strings.t('email_optional'),
                      icon: Icons.email_outlined,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppTextField(
                      controller: passwordController,
                      label: strings.t('password'),
                      icon: Icons.lock_outline,
                      obscure: true,
                      validator: (v) => (v == null || v.length < 6) ? strings.t('password_min_length') : null,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    DropdownButtonFormField<UserRole>(
                      value: role,
                      items: <DropdownMenuItem<UserRole>>[
                        for (final r in roles)
                          DropdownMenuItem<UserRole>(value: r, child: Text(roleLabel(r, languageCode))),
                      ],
                      onChanged: (value) => setDialogState(() {
                        role = value ?? role;
                        if (!role.isGeneralManager && branchId == null && branches.isNotEmpty) {
                          branchId = branches.first.id;
                        }
                      }),
                      decoration: InputDecoration(labelText: strings.t('user_role')),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        roleTemplate(role).description(languageCode),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    if (branches.isNotEmpty) ...<Widget>[
                      DropdownButtonFormField<int?>(
                        value: branchId,
                        items: <DropdownMenuItem<int?>>[
                          if (role.isGeneralManager)
                            const DropdownMenuItem<int?>(
                              value: null,
                              child: Text('كل الفروع (مدير عام)'),
                            ),
                          for (final branch in branches)
                            DropdownMenuItem<int?>(
                              value: branch.id,
                              child: Text(branch.name),
                            ),
                        ],
                        onChanged: (value) => setDialogState(() {
                          branchId = value;
                          branchError = null;
                        }),
                        decoration: InputDecoration(
                          labelText: strings.t('branch'),
                          errorText: branchError,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        role.isGeneralManager
                            ? 'المدير العام يرى كل الفروع ويبدّل بينها.'
                            : 'الموظف مربوط بفرعه فقط ولا يرى بيانات الفروع الأخرى.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    DropdownButtonFormField<String?>(
                      value: jobTitle,
                      items: <DropdownMenuItem<String?>>[
                        DropdownMenuItem<String?>(
                          value: null,
                          child: Text(featureText(strings, 'job_title_none')),
                        ),
                        for (final preset in jobPresets)
                          DropdownMenuItem<String?>(
                            value: preset.id,
                            child: Text(preset.title(languageCode)),
                          ),
                      ],
                      onChanged: (value) {
                        setDialogState(() {
                          jobTitle = value;
                          final preset = value == null ? null : findJobTitlePreset(businessId, value);
                          if (preset != null) role = preset.role;
                        });
                      },
                      decoration: InputDecoration(labelText: featureText(strings, 'job_title')),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(strings.t('cancel'))),
            ElevatedButton(
              onPressed: () {
                if (!formKey.currentState!.validate()) return;
                if (!role.isGeneralManager && branches.length > 1 && branchId == null) {
                  setDialogState(() => branchError = 'اختر الفرع الذي يتبعه الموظف');
                  return;
                }
                Navigator.pop(dialogContext, true);
              },
              child: Text(strings.t('save')),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !mounted) return;
    try {
      await context.read<AuthRepository>().createUser(
            username: usernameController.text.trim(),
            password: passwordController.text,
            email: emailController.text.trim().isEmpty ? null : emailController.text.trim(),
            fullName: fullNameController.text.trim().isEmpty ? null : fullNameController.text.trim(),
            role: role,
            jobTitle: jobTitle,
            branchId: role.isGeneralManager ? null : (branchId ?? (branches.length == 1 ? branches.first.id : null)),
          );
      if (!mounted) return;
      showAppSnackBar(context, strings.t('user_saved'), type: AppSnackType.success);
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  Future<void> _resetPassword(User user) async {
    final strings = context.s;
    final controller = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.t('reset_password')),
        content: TextField(
          controller: controller,
          obscureText: true,
          decoration: InputDecoration(labelText: strings.t('new_password')),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(strings.t('cancel'))),
          ElevatedButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(strings.t('confirm'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await context.read<AuthRepository>().updatePassword(user.id!, controller.text);
      if (!mounted) return;
      showAppSnackBar(context, strings.t('password_reset_done'), type: AppSnackType.success);
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  Future<void> _setBranch(User user) async {
    final strings = context.s;
    final branches = _branches.isNotEmpty
        ? _branches
        : await context.read<BranchRepository>().list();
    if (branches.isEmpty) {
      if (mounted) {
        showAppSnackBar(context, strings.t('no_branches'), type: AppSnackType.error);
      }
      return;
    }
    final generalManager = user.role.isGeneralManager;
    int? selected = user.branchId;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text('فرع ${user.displayName}'),
          content: DropdownButtonFormField<int?>(
            value: selected,
            items: <DropdownMenuItem<int?>>[
              if (generalManager)
                const DropdownMenuItem<int?>(
                  value: null,
                  child: Text('كل الفروع (مدير عام)'),
                ),
              for (final branch in branches)
                DropdownMenuItem<int?>(
                  value: branch.id,
                  child: Text(branch.name),
                ),
            ],
            onChanged: (value) => setDialogState(() => selected = value),
            decoration: InputDecoration(labelText: strings.t('branch')),
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(strings.t('cancel'))),
            ElevatedButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(strings.t('save'))),
          ],
        ),
      ),
    );
    if (saved != true || !mounted) return;
    await context.read<AuthRepository>().updateBranch(user.id!, generalManager ? selected : (selected ?? branches.first.id));
    if (!mounted) return;
    showAppSnackBar(context, strings.t('user_saved'), type: AppSnackType.success);
    await _load();
  }

  Future<void> _deleteUser(User user) async {
    final strings = context.s;
    final confirmed = await showConfirmDialog(
      context,
      title: strings.t('delete'),
      message: strings.f('delete_user_confirm', <String, Object>{'name': user.displayName}),
      confirmLabel: strings.t('delete'),
      cancelLabel: strings.t('cancel'),
      danger: true,
    );
    if (!confirmed || !mounted) return;
    await context.read<AuthRepository>().softDelete(user.id!);
    if (!mounted) return;
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final currentUser = context.watch<AuthState>().currentUser;
    final roles = _availableRoles();
    return Column(
      children: <Widget>[
        if (_clientDevice)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: colors.infoSurface.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              ),
              child: Text(
                'حسابات المدير العام تُنشأ من تطبيق «سيرفر الشبكة» — هنا للموظفين ومديري الفروع فقط.',
                style: TextStyle(color: colors.muted, fontSize: 12),
              ),
            ),
          ),
        Padding(
          padding: AppSpacing.pagePadding,
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  strings.t('users_title'),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              AppPrimaryButton(label: strings.t('add_user'), icon: Icons.person_add_alt_1, onPressed: _addUser),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? LoadingState(message: strings.t('loading'))
              : _users.isEmpty
                  ? EmptyState(icon: Icons.manage_accounts_outlined, title: strings.t('no_users'))
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      itemCount: _users.length,
                      itemBuilder: (context, index) {
                        final user = _users[index];
                        return AppCard(
                          margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      user.displayName,
                                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                                    ),
                                    Text(
                                      '@${user.username}${(user.email ?? '').isNotEmpty ? ' • ${user.email}' : ''}',
                                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.muted),
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: <Widget>[
                                        StatusBadge(label: _roleLabel(user.role), color: colors.info),
                                        const SizedBox(width: 6),
                                        StatusBadge(
                                          label: strings.t(user.isActive ? 'user_active' : 'user_inactive'),
                                          color: user.isActive ? colors.success : colors.muted,
                                        ),
                                        if (usesCustomScreens(user)) ...<Widget>[
                                          const SizedBox(width: 6),
                                          StatusBadge(
                                            label: permText(strings, 'perm_badge_custom'),
                                            color: colors.warning,
                                          ),
                                        ],
                                        if (user.branchId != null) ...<Widget>[
                                          const SizedBox(width: 6),
                                          StatusBadge(
                                            label: _branchName(user.branchId!),
                                            color: colors.info,
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              PopupMenuButton<String>(
                                onSelected: (action) async {
                                  final repo = context.read<AuthRepository>();
                                  if (action == 'password') {
                                    _resetPassword(user);
                                  } else if (action == 'delete') {
                                    _deleteUser(user);
                                  } else if (action == 'toggle') {
                                    await repo.setActive(user.id!, !user.isActive);
                                    await _load();
                                  } else if (action == 'branch') {
                                    _setBranch(user);
                                  } else if (action == 'screens') {
                                    if (!context.mounted) return;
                                    final saved = await Navigator.of(context).push<bool>(
                                      MaterialPageRoute<bool>(
                                        builder: (_) => UserScreensScreen(user: user),
                                      ),
                                    );
                                    if (saved == true) await _load();
                                  } else if (action.startsWith('role:')) {
                                    await repo.updateRole(user.id!, UserRole.fromString(action.substring(5)));
                                    if (mounted) {
                                      showAppSnackBar(context, strings.t('role_changed'), type: AppSnackType.success);
                                    }
                                    await _load();
                                  }
                                },
                                itemBuilder: (context) => <PopupMenuEntry<String>>[
                                  PopupMenuItem<String>(
                                    value: 'toggle',
                                    child: Text(strings.t(user.isActive ? 'user_inactive' : 'user_active')),
                                  ),
                                  for (final r in roles)
                                    PopupMenuItem<String>(value: 'role:${r.value}', child: Text(_roleLabel(r))),
                                  if (!user.role.isGeneralManager)
                                    PopupMenuItem<String>(
                                      value: 'screens',
                                      child: Text(permText(strings, 'perm_menu_screens')),
                                    ),
                                  PopupMenuItem<String>(value: 'branch', child: Text(strings.t('branch'))),
                                  PopupMenuItem<String>(value: 'password', child: Text(strings.t('reset_password'))),
                                  if (currentUser?.id != user.id)
                                    PopupMenuItem<String>(value: 'delete', child: Text(strings.t('delete'))),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}
