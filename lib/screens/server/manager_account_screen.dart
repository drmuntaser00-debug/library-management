import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/manager_account_strings.dart';
import '../../models/user.dart';
import '../../services/sync/hub_server_account.dart';
import '../../services/sync/manager_device_binding.dart';
import '../../state/lan_sync_state.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/loading_state.dart';
import '../../widgets/primary_button.dart';
import '../../widgets/section_header.dart';

/// شاشة «حساب المدير وربط الأجهزة» داخل تطبيق السيرفر:
/// إنشاء حسابات المدير العام، وعرض الجهاز المربوط لكل حساب مع «إعادة ربط»
/// و«فك الربط وإلغاء الجلسات».
class ManagerAccountScreen extends StatefulWidget {
  const ManagerAccountScreen({super.key});

  @override
  State<ManagerAccountScreen> createState() => _ManagerAccountScreenState();
}

class _ManagerAccountScreenState extends State<ManagerAccountScreen> {
  bool _loading = true;
  List<User> _managers = <User>[];
  Map<String, ManagerDeviceBinding> _bindings = <String, ManagerDeviceBinding>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final auth = context.read<AuthRepository>();
      final store = ManagerDeviceBindingStore(context.read<SettingsRepository>());
      final users = await auth.listUsers();
      final bindings = await store.loadAll();
      if (!mounted) return;
      setState(() {
        _managers = users
            .where((u) =>
                u.role.isGeneralManager &&
                !HubServerAccount.isReservedUsername(u.username))
            .toList();
        _bindings = bindings;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createManager() async {
    final strings = context.s;
    final usernameController = TextEditingController();
    final fullNameController = TextEditingController();
    final passwordController = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(managerAccountText(strings, 'mgr_create')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(
                controller: usernameController,
                decoration: InputDecoration(
                  labelText: managerAccountText(strings, 'mgr_username'),
                ),
              ),
              TextField(
                controller: fullNameController,
                decoration: InputDecoration(
                  labelText: managerAccountText(strings, 'mgr_full_name'),
                ),
              ),
              TextField(
                controller: passwordController,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: managerAccountText(strings, 'mgr_password'),
                ),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(managerAccountText(strings, 'mgr_cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(managerAccountText(strings, 'mgr_save')),
          ),
        ],
      ),
    );
    if (saved != true || !mounted) return;
    final username = usernameController.text.trim();
    final password = passwordController.text;
    if (username.length < 3) {
      showAppSnackBar(
        context,
        managerAccountText(strings, 'mgr_username_short'),
        type: AppSnackType.warning,
      );
      return;
    }
    if (password.length < 6) {
      showAppSnackBar(
        context,
        managerAccountText(strings, 'mgr_password_short'),
        type: AppSnackType.warning,
      );
      return;
    }
    try {
      await context.read<AuthRepository>().createUser(
            username: username,
            password: password,
            fullName: fullNameController.text.trim().isEmpty
                ? null
                : fullNameController.text.trim(),
            role: UserRole.admin,
          );
      if (!mounted) return;
      showAppSnackBar(
        context,
        managerAccountText(strings, 'mgr_created'),
        type: AppSnackType.success,
      );
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  Future<void> _rebind(User user) async {
    final strings = context.s;
    final store = ManagerDeviceBindingStore(context.read<SettingsRepository>());
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(managerAccountText(strings, 'mgr_rebind')),
        content: Text(managerAccountFormat(
          strings,
          'mgr_rebind_confirm',
          <String, Object>{'name': user.displayName},
        )),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(managerAccountText(strings, 'mgr_cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(managerAccountText(strings, 'mgr_confirm')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await store.clear(user.username);
    if (!mounted) return;
    showAppSnackBar(
      context,
      managerAccountText(strings, 'mgr_rebound'),
      type: AppSnackType.success,
    );
    await _load();
  }

  Future<void> _unbind(User user) async {
    final strings = context.s;
    final store = ManagerDeviceBindingStore(context.read<SettingsRepository>());
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(managerAccountText(strings, 'mgr_unbind')),
        content: Text(managerAccountFormat(
          strings,
          'mgr_unbind_confirm',
          <String, Object>{'name': user.displayName},
        )),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(managerAccountText(strings, 'mgr_cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(managerAccountText(strings, 'mgr_confirm')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await store.clear(user.username);
    var revoked = 0;
    try {
      revoked = context.read<LanSyncState>().hub.sessions.revokeForUsername(user.username);
    } catch (_) {}
    if (!mounted) return;
    showAppSnackBar(
      context,
      managerAccountFormat(strings, 'mgr_unbound_done', <String, Object>{
        'count': revoked,
      }),
      type: AppSnackType.success,
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(managerAccountText(strings, 'mgr_title'))),
      body: _loading
          ? LoadingState(message: strings.t('loading'))
          : ListView(
              padding: AppSpacing.pagePadding,
              children: <Widget>[
                AppCard(
                  child: Text(
                    managerAccountText(strings, 'mgr_desc'),
                    style: TextStyle(color: colors.muted, fontSize: 12.5, height: 1.5),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                AppPrimaryButton(
                  label: managerAccountText(strings, 'mgr_create'),
                  icon: Icons.person_add_alt_1,
                  expanded: true,
                  onPressed: _createManager,
                ),
                const SizedBox(height: AppSpacing.lg),
                SectionHeader(
                  title: managerAccountText(strings, 'mgr_list_title'),
                  icon: Icons.manage_accounts_outlined,
                ),
                const SizedBox(height: AppSpacing.sm),
                if (_managers.isEmpty)
                  EmptyState(
                    icon: Icons.manage_accounts_outlined,
                    title: managerAccountText(strings, 'mgr_empty'),
                  ),
                for (final user in _managers)
                  Builder(builder: (context) {
                    final binding = _bindings[user.username.trim().toLowerCase()];
                    final deviceLabel = binding == null
                        ? ''
                        : (binding.deviceName.isNotEmpty
                            ? binding.deviceName
                            : binding.deviceId);
                    return AppCard(
                      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Text(
                            user.displayName,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                          ),
                          Text(
                            '@${user.username} • ${user.role.labelAr}',
                            style: TextStyle(color: colors.muted, fontSize: 12),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            binding == null
                                ? managerAccountText(strings, 'mgr_unbound')
                                : managerAccountFormat(
                                    strings,
                                    'mgr_bound_device',
                                    <String, Object>{'device': deviceLabel},
                                  ),
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: binding == null ? colors.warning : colors.success,
                            ),
                          ),
                          if (binding != null && binding.boundAt != null)
                            Text(
                              managerAccountFormat(
                                strings,
                                'mgr_bound_at',
                                <String, Object>{
                                  'date': Formatters.dateTime(binding.boundAt!),
                                },
                              ),
                              style: TextStyle(color: colors.muted, fontSize: 11.5),
                            ),
                          const SizedBox(height: AppSpacing.sm),
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => _rebind(user),
                                  child: Text(managerAccountText(strings, 'mgr_rebind')),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => _unbind(user),
                                  child: Text(managerAccountText(strings, 'mgr_unbind')),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }),
                const SizedBox(height: AppSpacing.xxl),
              ],
            ),
    );
  }
}
