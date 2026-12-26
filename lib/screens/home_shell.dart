import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'clinic/clinic_screen.dart';

import '../domain/verticals/business_template.dart';
import '../domain/verticals/job_titles.dart';
import '../domain/verticals/role_templates.dart';
import '../l10n/app_strings.dart';
import '../l10n/platform_strings.dart';
import '../l10n/feature_strings.dart';
import '../l10n/saas_strings.dart';
import '../models/user.dart';
import '../domain/verticals/activity_layout.dart';
import '../navigation/app_nav.dart';
import '../navigation/attendance_shortcut_nav.dart';
import '../navigation/home_section.dart';
import '../services/attendance/attendance_shortcut_channel.dart';
import '../services/security/permissions.dart';
import '../services/sync/hub_server_account.dart';
import '../state/app_settings_state.dart';
import '../state/auth_state.dart';
import '../state/branch_state.dart';
import '../state/license_controller.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/backup_reminder_banner.dart';
import '../widgets/kpi_alert_banner.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/no_access_view.dart';
import '../widgets/notifications_button.dart';
import '../widgets/staff_identity_header.dart';
import 'admin_dashboard.dart';
import 'attendance_checkin_screen.dart';
import 'audit_log_screen.dart';
import 'backup_center_screen.dart';
import 'branches_screen.dart';
import 'clients_screen.dart';
import 'data_overview_screen.dart';
import 'debts_screen.dart';
import 'employee_dashboard.dart';
import 'employees_screen.dart';
import 'financial_reports_screen.dart';
import 'global_search_screen.dart';
import 'inventory_screen.dart';
import 'kitchen_display_screen.dart';
import 'licensing/plan_license_screen.dart';
import 'login_screen.dart';
import 'loyalty_screen.dart';
import 'pos_screen.dart';
import 'products_screen.dart';
import 'purchases_screen.dart';
import 'sales_history_screen.dart';
import 'settings/settings_hub_screen.dart';
import 'subscription_plans_screen.dart';
import 'super_admin_dashboard.dart';
import 'tables_screen.dart';
import 'tools_screen.dart';
import 'user_management_screen.dart';
import '../l10n/ui_strings.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  HomeSection? _current;

  @override
  void initState() {
    super.initState();
    AttendanceShortcut.pendingAction.addListener(_maybeOpenCheckinShortcut);
    AttendanceShortcut.init();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeOpenCheckinShortcut());
  }

  @override
  void dispose() {
    AttendanceShortcut.pendingAction.removeListener(_maybeOpenCheckinShortcut);
    super.dispose();
  }

  /// اختصار «تسجيل الحضور» من الشاشة الرئيسية للأندرويد: يفتح شاشة مسح QR
  /// بعد تسجيل الدخول، وبس للمستخدم النشط اللي يقدر يسجّل حضوره.
  void _maybeOpenCheckinShortcut() {
    if (!mounted) return;
    if (AttendanceShortcut.pendingAction.value != AttendanceShortcut.actionAttendance) return;
    final user = context.read<AuthState>().currentUser;
    if (user == null) return;
    AttendanceShortcut.takePending();
    if (!canUseSelfAttendance(user)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const AttendanceCheckinScreen(),
        ),
      );
    });
  }

  static const Map<HomeSection, String> _titleKey = <HomeSection, String>{
    HomeSection.dashboard: 'nav_dashboard',
    HomeSection.clients: 'nav_clients',
    HomeSection.pos: 'nav_pos',
    HomeSection.products: 'nav_products',
    HomeSection.debts: 'nav_debts',
    HomeSection.employees: 'nav_employees',
    HomeSection.reports: 'nav_reports',
    HomeSection.plans: 'nav_plans',
    HomeSection.users: 'nav_users',
    HomeSection.branches: 'nav_branches',
    HomeSection.inventory: 'nav_inventory',
    HomeSection.sales: 'nav_sales',
    HomeSection.tables: 'nav_tables',
    HomeSection.tools: 'nav_tools',
    HomeSection.settings: 'nav_settings',
    HomeSection.data: 'nav_data',
    HomeSection.kitchen: 'nav_kitchen',
    HomeSection.purchases: 'nav_purchases',
    HomeSection.loyalty: 'nav_loyalty',
    HomeSection.audit: 'nav_audit',
    HomeSection.subscription: 'nav_subscription',
    HomeSection.backup: 'nav_backup',
    HomeSection.clinic: 'nav_clinic',
  };

  static const Set<HomeSection> _saasSections = <HomeSection>{
    HomeSection.kitchen,
    HomeSection.purchases,
    HomeSection.loyalty,
    HomeSection.audit,
    HomeSection.subscription,
    HomeSection.backup,
  };

  String _sectionLabel(AppSettingsState settings, AppStrings strings, HomeSection section) {
    final key = _titleKey[section] ?? 'app_name';
    if (_saasSections.contains(section)) return saasText(strings, key);
    return settings.term(strings, key);
  }

  Widget _buildSection(HomeSection section) {
    final currentUser = context.watch<AuthState>().currentUser;
    final currentSettings = context.watch<AppSettingsState>();
    if (!canAccessSection(currentUser, section, currentSettings.business)) {
      return NoAccessView(
        onAction: () {
          final allowed = visibleSectionsFor(currentUser, currentSettings.business);
          final landing =
              landingSectionFor(currentUser, allowed, businessId: currentSettings.business.id);
          if (landing != null) _open(landing);
        },
      );
    }
    final license = context.watch<LicenseController>();
    final gate = licenseFeatureForSection(section);
    if (gate != null && !license.state.hasFeature(gate)) {
      final strings = context.s;
      final settings = context.watch<AppSettingsState>();
      return LicenseLockedView(
        section: section,
        title: _sectionLabel(settings, strings, section),
      );
    }
    switch (section) {
      case HomeSection.dashboard:
        final user = context.watch<AuthState>().currentUser;
        final isSuper = user?.role == UserRole.superAdmin;
        final isAdmin = user?.role == UserRole.admin ||
            user?.role == UserRole.branch_manager ||
            isSuper;
        if (isSuper) return SuperAdminDashboard(onOpen: _open);
        if (isAdmin) return AdminDashboard(onOpen: _open);
        return EmployeeDashboard(onOpen: _open);
      case HomeSection.clients:
        return const ClientsScreen();
      case HomeSection.pos:
        return const PosScreen();
      case HomeSection.products:
        return const ProductsScreen();
      case HomeSection.debts:
        return const DebtsScreen();
      case HomeSection.employees:
        return const EmployeesScreen();
      case HomeSection.reports:
        return const FinancialReportsScreen();
      case HomeSection.plans:
        return const SubscriptionPlansScreen();
      case HomeSection.users:
        return const UserManagementScreen();
      case HomeSection.branches:
        return const BranchesScreen();
      case HomeSection.inventory:
        return const InventoryScreen();
      case HomeSection.sales:
        return const SalesHistoryScreen();
      case HomeSection.tables:
        return const TablesScreen();
      case HomeSection.tools:
        return const ToolsScreen();
      case HomeSection.settings:
        return const SettingsHubScreen();
      case HomeSection.data:
        return const DataOverviewScreen();
      case HomeSection.kitchen:
        return const KitchenDisplayScreen();
      case HomeSection.purchases:
        return const PurchasesScreen();
      case HomeSection.loyalty:
        return const LoyaltyScreen();
      case HomeSection.audit:
        return const AuditLogScreen();
      case HomeSection.subscription:
        return const PlanLicenseScreen();
      case HomeSection.backup:
        return const BackupCenterScreen();
      case HomeSection.clinic:
        return const ClinicScreen();
    }
  }

  Future<void> _openSearch() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const GlobalSearchScreen()),
    );
  }

  void _open(HomeSection section) {
    if (!mounted) return;
    final user = context.read<AuthState>().currentUser;
    final settings = context.read<AppSettingsState>();
    if (!canAccessSection(user, section, settings.business)) {
      showAppSnackBar(
        context,
        context.s.t('no_access_message'),
        type: AppSnackType.error,
      );
      return;
    }
    setState(() => _current = section);
  }

  void _openEntry(AppNavEntry entry) {
    if (entry.section != null) {
      _open(entry.section!);
      return;
    }
    final builder = entry.builder;
    if (builder == null || !mounted) return;
    Navigator.of(context).push<void>(MaterialPageRoute<void>(builder: builder));
  }

  Future<void> _logout() async {
    final strings = context.s;
    final confirmed = await showConfirmDialog(
      context,
      title: strings.t('logout_confirm_title'),
      message: strings.t('logout_confirm_body'),
      confirmLabel: strings.t('logout'),
      cancelLabel: strings.t('cancel'),
      danger: true,
    );
    if (!confirmed || !mounted) return;
    await context.read<AuthState>().logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  /// اختيار الفرع كقائمة منسدلة مختصرة (أيقونة فقط حتى لا يزدحم الشريط العلوي).
  Widget _branchMenu(BuildContext context) {
    final strings = context.s;
    final branchState = context.watch<BranchState>();
    if (!branchState.showBranchMenu) return const SizedBox.shrink();
    final branches = branchState.visibleBranches;
    final current = branches.where((b) => b.id == branchState.currentBranchId).toList();
    final tooltip = current.isEmpty ? strings.t('all_branches') : current.first.name;
    return PopupMenuButton<int?>(
      tooltip: tooltip,
      enabled: branchState.canSwitchBranch,
      icon: const Icon(Icons.store_mall_directory_outlined),
      onSelected: (value) => branchState.select(value),
      itemBuilder: (context) => <PopupMenuEntry<int?>>[
        if (branchState.isGeneralManager)
          PopupMenuItem<int?>(value: null, child: Text(strings.t('all_branches'))),
        for (final branch in branches)
          PopupMenuItem<int?>(value: branch.id, child: Text(branch.name)),
      ],
    );
  }

  /// الشريط العلوي: بحث + إشعارات + اختيار الفرع فقط.
  List<Widget> _actions(BuildContext context) {
    final strings = context.s;
    return <Widget>[
      IconButton(
        tooltip: strings.t('search'),
        icon: const Icon(Icons.search),
        onPressed: _openSearch,
      ),
      const NotificationsButton(),
      _branchMenu(context),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthState>().currentUser;
    if (user == null) return const LoginScreen();
    final strings = context.s;
    // حساب السيرفر (الجهاز) لا يرى شاشات النشاط: إعدادات الشبكة والأجهزة فقط.
    if (HubServerAccount.isServerAccount(user)) {
      return Scaffold(
        appBar: AppBar(
          title: Text(
            featureText(strings, 'hub_server_screen_title'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: <Widget>[
            IconButton(
              tooltip: strings.t('logout'),
              icon: const Icon(Icons.logout),
              onPressed: _logout,
            ),
          ],
        ),
        body: Center(
          child: Padding(
            padding: AppSpacing.pagePadding,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Icon(Icons.dns_outlined, size: 48),
                const SizedBox(height: AppSpacing.md),
                Text(
                  platformText(strings, 'server_account_saas_title'),
                  style: Theme.of(context).textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  platformText(strings, 'server_account_saas_desc'),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      );
    }
    final settings = context.watch<AppSettingsState>();
    final branchState = context.watch<BranchState>();
    final colors = AppColors.of(context);

    if (branchState.scopeDenied) {
      return Scaffold(
        appBar: AppBar(
          title: Text(strings.t(activityAppTitleKey(settings.business.id)), maxLines: 1, overflow: TextOverflow.ellipsis),
          actions: <Widget>[
            IconButton(tooltip: strings.t('logout'), icon: const Icon(Icons.logout), onPressed: _logout),
          ],
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Text(
              tr('home_no_branch'),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }
    final sections = visibleSectionsFor(user, settings.business);
    final kpisVisible = kAppNavGroups
        .expand((g) => g.entries)
        .any((e) => e.id == 'kpis' && e.isVisible(user, sections, settings.business));
    if (sections.isEmpty) {
      return Scaffold(
        appBar: AppBar(
          title: Text(strings.t(activityAppTitleKey(settings.business.id)), maxLines: 1, overflow: TextOverflow.ellipsis),
          actions: <Widget>[
            IconButton(tooltip: strings.t('logout'), icon: const Icon(Icons.logout), onPressed: _logout),
          ],
        ),
        body: const NoAccessView(),
      );
    }
    final landing = landingSectionFor(user, sections, businessId: settings.business.id);
    final active = (_current != null && sections.contains(_current))
        ? _current!
        : (landing ?? sections.first);
    final title = _sectionLabel(settings, strings, active);
    final wide = MediaQuery.of(context).size.width >= AppSpacing.wideBreakpoint;
    final body = _buildSection(active);
    final jobTitle = (user.jobTitle ?? '').trim();
    final preset = jobTitle.isEmpty
        ? null
        : findJobTitlePreset(settings.business.id, jobTitle);
    final roleText = preset?.title(settings.languageCode) ??
        (jobTitle.isNotEmpty ? jobTitle : roleLabel(user.role, settings.languageCode));
    final serverAccount = isServerAccount(user);
    final branchName = branchState.currentBranch?.name ??
        (branchState.currentBranchId == null ? strings.t('all_branches') : '');
    final groups = withSelfAttendanceGroup(
      visibleAppNavGroups(user, sections, settings.business),
      user,
    );

    if (wide) {
      final navWidth = MediaQuery.of(context).size.width >= AppSpacing.railExtendedBreakpoint
          ? 272.0
          : 232.0;
      return Scaffold(
        appBar: AppBar(
          title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          titleSpacing: 16,
          actions: _actions(context),
        ),
        body: Column(
          children: <Widget>[
            const BackupReminderBanner(),
            KpiAlertBanner(enabled: kpisVisible),
            if (!serverAccount)
              StaffIdentityHeader(
                name: user.displayName,
                role: roleText,
                branch: branchName,
              ),
            Expanded(
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: navWidth,
                    child: Material(
                      color: Theme.of(context).colorScheme.surface,
                      child: _NavList(
                        groups: groups,
                        active: active,
                        settings: settings,
                        strings: strings,
                        onTapSection: _open,
                        onTapEntry: _openEntry,
                      ),
                    ),
                  ),
                  VerticalDivider(width: 1, color: colors.border),
                  Expanded(
                    child: KeyedSubtree(
                      key: ValueKey<int?>(branchState.currentBranchId),
                      child: body,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final currentBranchName = branchState.currentBranch?.name ??
        (branchState.currentBranchId == null ? strings.t('all_branches') : '');
    return Scaffold(
      appBar: AppBar(
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        titleSpacing: 4,
        actions: _actions(context),
      ),
      drawer: Drawer(
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.08),
                  border: Border(bottom: BorderSide(color: colors.border)),
                ),
                child: Row(
                  children: <Widget>[
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: Theme.of(context).colorScheme.primary,
                      foregroundColor: Colors.white,
                      child: Text(
                        user.displayName.trim().isEmpty ? '؟' : user.displayName.trim().substring(0, 1),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            user.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            currentBranchName.isEmpty ? roleText : '$roleText • $currentBranchName',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _NavList(
                  groups: groups,
                  active: active,
                  settings: settings,
                  strings: strings,
                  inDrawer: true,
                  onTapSection: (section) {
                    Navigator.of(context).pop();
                    _open(section);
                  },
                  onTapEntry: (entry) {
                    Navigator.of(context).pop();
                    _openEntry(entry);
                  },
                ),
              ),
              Divider(height: 1, color: colors.border),
              ListTile(
                leading: Icon(Icons.logout, color: colors.danger),
                title: Text(strings.t('nav_logout'), style: TextStyle(color: colors.danger)),
                onTap: () {
                  Navigator.of(context).pop();
                  _logout();
                },
              ),
            ],
          ),
        ),
      ),
      body: Column(
        children: <Widget>[
          const BackupReminderBanner(),
            KpiAlertBanner(enabled: kpisVisible),
          if (!serverAccount)
            StaffIdentityHeader(
              name: user.displayName,
              role: roleText,
              branch: branchName,
            ),
          Expanded(
            child: KeyedSubtree(
              key: ValueKey<int?>(branchState.currentBranchId),
              child: body,
            ),
          ),
        ],
      ),
    );
  }
}

class _NavList extends StatelessWidget {
  const _NavList({
    required this.groups,
    required this.active,
    required this.settings,
    required this.strings,
    required this.onTapSection,
    required this.onTapEntry,
    this.inDrawer = false,
  });

  final List<AppNavGroupData> groups;
  final HomeSection active;
  final AppSettingsState settings;
  final AppStrings strings;
  final void Function(HomeSection section) onTapSection;
  final void Function(AppNavEntry entry) onTapEntry;
  final bool inDrawer;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final children = <Widget>[];
    for (var i = 0; i < groups.length; i++) {
      final group = groups[i];
      if (i > 0) {
        children.add(Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
          child: Divider(height: 1, color: colors.border),
        ));
      }
      children.add(Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.md,
          i == 0 ? AppSpacing.sm : AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.xs,
        ),
        child: Row(
          children: <Widget>[
            Icon(group.icon, size: 15, color: scheme.primary),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                strings.t(group.titleKey),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: scheme.primary,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          ],
        ),
      ));
      for (final entry in group.entries) {
        final selected = entry.section != null && entry.section == active;
        final label = appNavEntryLabel(entry, settings, strings);
        children.add(Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          child: ListTile(
            dense: true,
            visualDensity: VisualDensity.compact,
            contentPadding: const EdgeInsets.symmetric(horizontal: 10),
            minLeadingWidth: 24,
            leading: Icon(
              entry.icon,
              size: 20,
              color: selected ? scheme.primary : colors.muted,
            ),
            title: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                color: selected ? scheme.primary : scheme.onSurface,
              ),
            ),
            trailing: entry.section == null
                ? Icon(Icons.chevron_left, size: 18, color: colors.muted)
                : null,
            selected: selected,
            selectedTileColor: scheme.primary.withValues(alpha: 0.10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            ),
            onTap: () {
              if (entry.section != null) {
                onTapSection(entry.section!);
              } else {
                onTapEntry(entry);
              }
            },
          ),
        ));
      }
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      children: children,
    );
  }
}
