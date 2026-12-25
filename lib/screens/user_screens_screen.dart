import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/auth_repository.dart';
import '../domain/verticals/business_template.dart';
import '../domain/verticals/role_templates.dart';
import '../l10n/app_strings.dart';
import '../l10n/permission_strings.dart';
import '../models/user.dart';
import '../navigation/app_nav.dart';
import '../services/security/permissions.dart';
import '../state/app_settings_state.dart';
import '../state/auth_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snackbar.dart';

/// شاشة «الشاشات المسموحة»: المدير بيحدد كل موظف يشوف أنهي صفحات.
/// القائمة بتتحفظ في users.allowed_screens، وبتتطبق في القائمة والتنقل،
/// وسيرفر الشبكة بيمنع مزامنة أي بيانات مش تبع الشاشات دي.
class UserScreensScreen extends StatefulWidget {
  const UserScreensScreen({super.key, required this.user});

  final User user;

  @override
  State<UserScreensScreen> createState() => _UserScreensScreenState();
}

class _UserScreensScreenState extends State<UserScreensScreen> {
  late bool _custom;
  late Set<String> _selected;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _custom = widget.user.hasCustomScreens;
    _selected = Set<String>.from(
      widget.user.allowedScreens ?? defaultScreensForRole(widget.user.role),
    );
  }

  /// عناصر القائمة اللي ينفع تتدي للموظف ده حسب نشاط المحل.
  List<AppNavGroupData> _grantableGroups(BusinessTemplate template) {
    final modules = modulesForTemplate(template);
    final result = <AppNavGroupData>[];
    for (final group in kAppNavGroups) {
      final entries = group.entries.where((entry) {
        if (kManagerOnlyScreens.contains(entry.id)) return false;
        if (permissionForScreen(entry.id) == null) return false;
        final section = entry.section ?? entry.gatedBySection;
        if (section != null && modules[moduleForSection(section)] != true) return false;
        if (entry.when != null && !entry.when!(template)) return false;
        return true;
      }).toList();
      if (entries.isNotEmpty) result.add(AppNavGroupData(group.group, entries));
    }
    return result;
  }

  Future<void> _save() async {
    final strings = context.s;
    if (_custom && _selected.isEmpty) {
      showAppSnackBar(context, permText(strings, 'perm_none_selected'), type: AppSnackType.error);
      return;
    }
    final id = widget.user.id;
    if (id == null) return;
    setState(() => _saving = true);
    try {
      await context
          .read<AuthRepository>()
          .updateAllowedScreens(id, _custom ? Set<String>.from(_selected) : null);
      if (!mounted) return;
      final auth = context.read<AuthState>();
      if (auth.currentUser?.id == id) await auth.refreshCurrentUser();
      if (!mounted) return;
      showAppSnackBar(
        context,
        permText(strings, 'perm_saved', <String, Object>{'name': widget.user.displayName}),
        type: AppSnackType.success,
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showAppSnackBar(context, '$e', type: AppSnackType.error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final settings = context.watch<AppSettingsState>();
    final user = widget.user;
    final roleName = roleLabel(user.role, settings.languageCode);
    final title = permText(strings, 'perm_title', <String, Object>{'name': user.displayName});

    if (user.role.isGeneralManager) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: Padding(
          padding: AppSpacing.pagePadding,
          child: AppCard(child: Text(permText(strings, 'perm_manager_note'))),
        ),
      );
    }

    final groups = _grantableGroups(settings.business);
    final allIds = <String>{for (final g in groups) for (final e in g.entries) e.id};

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.check),
            label: Text(permText(strings, 'perm_save')),
          ),
        ),
      ),
      body: ListView(
        padding: AppSpacing.pagePadding,
        children: <Widget>[
          AppCard(
            padding: EdgeInsets.zero,
            child: RadioGroup<bool>(
              groupValue: _custom,
              onChanged: (v) => setState(() => _custom = v ?? false),
              child: Column(
                children: <Widget>[
                  RadioListTile<bool>(
                    value: false,
                    title: Text(permText(strings, 'perm_mode_role')),
                    subtitle: Text(permText(strings, 'perm_mode_role_desc', <String, Object>{'role': roleName})),
                  ),
                  const Divider(height: 1),
                  RadioListTile<bool>(
                    value: true,
                    title: Text(permText(strings, 'perm_mode_custom')),
                    subtitle: Text(permText(strings, 'perm_mode_custom_desc')),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (_custom) ...<Widget>[
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text(
                  permText(strings, 'perm_count', <String, Object>{
                    'count': _selected.where(allIds.contains).length,
                  }),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                OutlinedButton(
                  onPressed: () => setState(() => _selected = Set<String>.from(allIds)),
                  child: Text(permText(strings, 'perm_select_all')),
                ),
                OutlinedButton(
                  onPressed: () => setState(() => _selected = <String>{}),
                  child: Text(permText(strings, 'perm_clear_all')),
                ),
                OutlinedButton(
                  onPressed: () => setState(
                    () => _selected = defaultScreensForRole(user.role).intersection(allIds),
                  ),
                  child: Text(permText(strings, 'perm_from_role')),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            for (final group in groups) ...<Widget>[
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.xs),
                child: Row(
                  children: <Widget>[
                    Icon(group.group.icon, size: 18, color: colors.muted),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      strings.t(group.group.titleKey),
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(color: colors.muted),
                    ),
                  ],
                ),
              ),
              AppCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: <Widget>[
                    for (final entry in group.entries)
                      CheckboxListTile(
                        value: _selected.contains(entry.id),
                        onChanged: (v) => setState(() {
                          if (v == true) {
                            _selected.add(entry.id);
                          } else {
                            _selected.remove(entry.id);
                          }
                        }),
                        secondary: Icon(entry.icon),
                        title: Text(appNavEntryLabel(entry, settings, strings)),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            Text(
              permText(strings, 'perm_group_note'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.muted),
            ),
          ],
        ],
      ),
    );
  }
}
