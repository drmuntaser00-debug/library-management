import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../domain/verticals/business_template.dart';
import '../domain/verticals/role_templates.dart';
import '../l10n/app_strings.dart';
import '../l10n/saas_strings.dart';
import '../l10n/update_strings.dart';
import '../models/user.dart';
import '../navigation/home_section.dart';
import '../services/security/permissions.dart';
import '../state/app_settings_state.dart';
import '../state/auth_state.dart';
import '../state/branch_state.dart';
import '../state/license_controller.dart';
import '../theme/app_spacing.dart';
import '../widgets/backup_reminder_banner.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/notifications_button.dart';
import 'admin_dashboard.dart';
import 'audit_log_screen.dart';
import 'backup_center_screen.dart';
import 'branches_screen.dart';
import 'clients_screen.dart';
import 'data_overview_screen.dart';
import 'debts_screen.dart';
import 'employee_dashboard.dart';
import 'employees_screen.dart';
import 'erp_settings_screen.dart';
import 'extras/extras_hub_screen.dart';
import 'financial_reports_screen.dart';
import 'global_search_screen.dart';
import 'inventory_screen.dart';
import 'kitchen_display_screen.dart';
import 'licensing/plan_license_screen.dart';
import 'login_screen.dart';
import 'loyalty_screen.dart';
import 'notifications_screen.dart';
import 'pos_screen.dart';
import 'products_screen.dart';
import 'purchases_screen.dart';
import 'sales_history_screen.dart';
import 'settings/about_app_screen.dart';
import 'settings/settings_hub_screen.dart';
import 'study_cafe/study_cafe_home_screen.dart';
import 'subscription_plans_screen.dart';
import 'super_admin_dashboard.dart';
import 'tables_screen.dart';
import 'tenant_subscription_screen.dart';
import 'tools_screen.dart';
import 'update_screen.dart';
import 'user_management_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  HomeSection? _current;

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
  };

  static const Map<HomeSection, IconData> _iconOf = <HomeSection, IconData>{
    HomeSection.dashboard: Icons.dashboard_outlined,
    HomeSection.clients: Icons.people_alt_outlined,
    HomeSection.pos: Icons.point_of_sale_outlined,
    HomeSection.products: Icons.inventory_2_outlined,
    HomeSection.debts: Icons.account_balance_wallet_outlined,
    HomeSection.employees: Icons.badge_outlined,
    HomeSection.reports: Icons.insert_chart_outlined,
    HomeSection.plans: Icons.card_membership_outlined,
    HomeSection.users: Icons.manage_accounts_outlined,
    HomeSection.branches: Icons.store_mall_directory_outlined,
    HomeSection.inventory: Icons.swap_vert_circle_outlined,
    HomeSection.sales: Icons.receipt_long_outlined,
    HomeSection.tables: Icons.table_restaurant_outlined,
    HomeSection.tools: Icons.build_outlined,
    HomeSection.settings: Icons.settings_outlined,
    HomeSection.data: Icons.storage_outlined,
    HomeSection.kitchen: Icons.soup_kitchen_outlined,
    HomeSection.purchases: Icons.local_shipping_outlined,
    HomeSection.loyalty: Icons.card_giftcard_outlined,
    HomeSection.audit: Icons.fact_check_outlined,
    HomeSection.subscription: Icons.workspace_premium_outlined,
    HomeSection.backup: Icons.backup_outlined,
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
        return const TenantSubscriptionScreen();
      case HomeSection.backup:
        return const BackupCenterScreen();
    }
  }

  Future<void> _openSearch() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const GlobalSearchScreen()),
    );
  }

  Future<void> _openExtras() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const ErpSettingsScreen()),
    );
  }

  Future<void> _openHub() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const ExtrasHubScreen()),
    );
  }

  Future<void> _openNotifications(int tab) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => NotificationsScreen(initialTab: tab)),
    );
  }

  Future<void> _openStudyCafe() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const StudyCafeHomeScreen()),
    );
  }

  Future<void> _openUpdate() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const UpdateScreen()),
    );
  }

  Future<void> _openAbout() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const AboutAppScreen()),
    );
  }

  void _open(HomeSection section) {
    if (!mounted) return;
    setState(() => _current = section);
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
  /// تظهر الفروع المسموح بها فقط، وتُخفى تماماً لو الفرع الوحيد أو المستخدم مربوط بفرع.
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

  /// الشريط العلوي للموبايل: بحث + إشعارات + اختيار الفرع (لو متاح).
  /// والمداخل الثانية كلها في القائمة الجانبية.
  List<Widget> _actions(BuildContext context, List<HomeSection> sections, {bool showMore = false}) {
    final strings = context.s;
    final isStudyCafe = context.watch<AppSettingsState>().business.id == BusinessTemplate.studyCafe.id;
    return <Widget>[
      IconButton(
        tooltip: strings.t('search'),
        icon: const Icon(Icons.search),
        onPressed: _openSearch,
      ),
      const NotificationsButton(),
      _branchMenu(context),
      if (showMore)
        PopupMenuButton<String>(
          tooltip: Localizations.localeOf(context).languageCode == 'en' ? 'More' : 'المزيد',
          icon: const Icon(Icons.more_vert),
          onSelected: (value) {
            if (value == 'study') {
              _openStudyCafe();
            } else if (value == 'hub') {
              _openHub();
            } else if (value == 'extras') {
              _openExtras();
            } else if (value == 'settings') {
              _open(HomeSection.settings);
            } else if (value == 'update') {
              _openUpdate();
            } else if (value == 'about') {
              _openAbout();
            } else if (value == 'logout') {
              _logout();
            }
          },
          itemBuilder: (context) => <PopupMenuEntry<String>>[
            if (isStudyCafe)
              const PopupMenuItem<String>(
                value: 'study',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.local_library_outlined),
                  title: Text('مكتبة الذاكرة'),
                ),
              ),
            const PopupMenuItem<String>(
              value: 'hub',
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.apps),
                title: Text('المزايا'),
              ),
            ),
            const PopupMenuItem<String>(
              value: 'extras',
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.tune),
                title: Text('إضافات التشغيل'),
              ),
            ),
            PopupMenuItem<String>(
              value: 'update',
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.system_update_alt),
                title: Text(updateText(strings, 'drawer_update')),
              ),
            ),
            if (sections.contains(HomeSection.settings))
              PopupMenuItem<String>(
                value: 'settings',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.settings_outlined),
                  title: Text(strings.t('nav_settings')),
                ),
              ),
            PopupMenuItem<String>(
              value: 'about',
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.info_outline),
                title: Text(updateText(strings, 'drawer_about')),
              ),
            ),
            const PopupMenuDivider(),
            PopupMenuItem<String>(
              value: 'logout',
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.logout),
                title: Text(strings.t('logout')),
              ),
            ),
          ],
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthState>().currentUser;
    if (user == null) return const LoginScreen();
    final strings = context.s;
    final settings = context.watch<AppSettingsState>();
    final branchState = context.watch<BranchState>();
    if (branchState.scopeDenied) {
      return Scaffold(
        appBar: AppBar(
          title: Text(strings.t('app_name'), maxLines: 1, overflow: TextOverflow.ellipsis),
          actions: <Widget>[
            IconButton(tooltip: strings.t('logout'), icon: const Icon(Icons.logout), onPressed: _logout),
          ],
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Text(
              'حسابك غير مربوط بفرع. اطلب من المدير العام تعيين فرعك ثم أعد تسجيل الدخول.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }
    final sections = visibleSectionsFor(user, settings.business);
    if (sections.isEmpty) {
      return Scaffold(
        appBar: AppBar(
          title: Text(strings.t('app_name'), maxLines: 1, overflow: TextOverflow.ellipsis),
          actions: <Widget>[
            IconButton(tooltip: strings.t('logout'), icon: const Icon(Icons.logout), onPressed: _logout),
          ],
        ),
        body: Center(child: Text(saasText(strings, 'forbidden'))),
      );
    }
    final landing = landingSectionFor(user, sections, businessId: settings.business.id);
    final active = (_current != null && sections.contains(_current))
        ? _current!
        : (landing ?? sections.first);
    final title = _sectionLabel(settings, strings, active);
    final wide = MediaQuery.of(context).size.width >= AppSpacing.wideBreakpoint;
    final body = _buildSection(active);
    final roleText = roleLabel(user.role, settings.languageCode);

    if (wide) {
      final extended = MediaQuery.of(context).size.width >= AppSpacing.railExtendedBreakpoint;
      return Scaffold(
        appBar: AppBar(
          title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          titleSpacing: 4,
          actions: _actions(context, sections, showMore: true),
        ),
        body: Column(
          children: <Widget>[
            const BackupReminderBanner(),
            Expanded(
              child: Row(
                children: <Widget>[
                  NavigationRail(
                    extended: extended,
                    selectedIndex: sections.indexOf(active),
                    onDestinationSelected: (index) => _open(sections[index]),
                    labelType: extended ? NavigationRailLabelType.none : NavigationRailLabelType.all,
                    destinations: <NavigationRailDestination>[
                      for (final section in sections)
                        NavigationRailDestination(
                          icon: Icon(_iconOf[section]),
                          selectedIcon: Icon(_iconOf[section]),
                          label: Text(_sectionLabel(settings, strings, section)),
                        ),
                    ],
                  ),
                  const VerticalDivider(width: 1),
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

    return Scaffold(
      appBar: AppBar(
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        titleSpacing: 4,
        actions: _actions(context, sections),
      ),
      drawer: Drawer(
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.lg),
                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.08),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      user.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                    Text(
                      roleText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  children: <Widget>[
                    for (final section in sections)
                      ListTile(
                        leading: Icon(_iconOf[section]),
                        title: Text(_sectionLabel(settings, strings, section)),
                        selected: section == active,
                        onTap: () {
                          Navigator.pop(context);
                          _open(section);
                        },
                      ),
                    if (settings.business.id == BusinessTemplate.studyCafe.id)
                      ListTile(
                        leading: const Icon(Icons.local_library_outlined),
                        title: const Text('مكتبة المذاكرة'),
                        onTap: () {
                          Navigator.pop(context);
                          _openStudyCafe();
                        },
                      ),
                    const Divider(),
                    ListTile(
                      leading: const Icon(Icons.notifications_none),
                      title: Text(updateText(strings, 'drawer_notifications')),
                      onTap: () {
                        Navigator.pop(context);
                        _openNotifications(0);
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.alarm),
                      title: Text(updateText(strings, 'drawer_reminders')),
                      onTap: () {
                        Navigator.pop(context);
                        _openNotifications(1);
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.system_update_alt),
                      title: Text(updateText(strings, 'drawer_update')),
                      onTap: () {
                        Navigator.pop(context);
                        _openUpdate();
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.apps),
                      title: const Text('المزايا'),
                      onTap: () {
                        Navigator.pop(context);
                        _openHub();
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.tune),
                      title: const Text('إضافات التشغيل'),
                      onTap: () {
                        Navigator.pop(context);
                        _openExtras();
                      },
                    ),
                    if (sections.contains(HomeSection.settings))
                      ListTile(
                        leading: const Icon(Icons.settings_outlined),
                        title: Text(strings.t('nav_settings')),
                        onTap: () {
                          Navigator.pop(context);
                          _open(HomeSection.settings);
                        },
                      ),
                    ListTile(
                      leading: const Icon(Icons.info_outline),
                      title: Text(updateText(strings, 'drawer_about')),
                      onTap: () {
                        Navigator.pop(context);
                        _openAbout();
                      },
                    ),
                    const Divider(),
                    ListTile(
                      leading: const Icon(Icons.logout),
                      title: Text(strings.t('logout')),
                      onTap: () {
                        Navigator.pop(context);
                        _logout();
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      body: Column(
        children: <Widget>[
          const BackupReminderBanner(),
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
