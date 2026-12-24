import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../domain/verticals/role_templates.dart';
import '../l10n/app_strings.dart';
import '../l10n/saas_strings.dart';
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
import 'pos_screen.dart';
import 'products_screen.dart';
import 'purchases_screen.dart';
import 'sales_history_screen.dart';
import 'settings/settings_hub_screen.dart';
import 'subscription_plans_screen.dart';
import 'super_admin_dashboard.dart';
import 'tables_screen.dart';
import 'tenant_subscription_screen.dart';
import 'tools_screen.dart';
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
        final isAdmin = user?.role == UserRole.admin || isSuper;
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

  Widget _branchSelector(BuildContext context) {
    final strings = context.s;
    final branchState = context.watch<BranchState>();
    final items = <DropdownMenuItem<int?>>[
      DropdownMenuItem<int?>(value: null, child: Text(strings.t('all_branches'))),
      for (final branch in branchState.branches)
        DropdownMenuItem<int?>(value: branch.id, child: Text(branch.name)),
    ];
    final valid = items.any((item) => item.value == branchState.currentBranchId);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int?>(
          value: valid ? branchState.currentBranchId : null,
          items: items,
          onChanged: (value) => branchState.select(value),
        ),
      ),
    );
  }

  List<Widget> _actions(BuildContext context) => <Widget>[
        IconButton(
          tooltip: context.s.t('search'),
          icon: const Icon(Icons.search),
          onPressed: _openSearch,
        ),
        IconButton(
          tooltip: 'المزايا',
          icon: const Icon(Icons.apps),
          onPressed: _openHub,
        ),
        IconButton(
          tooltip: 'إضافات التشغيل',
          icon: const Icon(Icons.tune),
          onPressed: _openExtras,
        ),
        const NotificationsButton(),
        _branchSelector(context),
        IconButton(
          tooltip: context.s.t('logout'),
          icon: const Icon(Icons.logout),
          onPressed: _logout,
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthState>().currentUser;
    if (user == null) return const LoginScreen();
    final strings = context.s;
    final settings = context.watch<AppSettingsState>();
    final sections = visibleSectionsFor(user, settings.business);
    if (sections.isEmpty) {
      return Scaffold(
        appBar: AppBar(
          title: Text(strings.t('app_name')),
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
        appBar: AppBar(title: Text(title), actions: _actions(context)),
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
                      key: ValueKey<int?>(context.watch<BranchState>().currentBranchId),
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
      appBar: AppBar(title: Text(title), actions: _actions(context)),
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
                    Text(user.displayName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                    Text(roleText, style: Theme.of(context).textTheme.bodySmall),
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
                  ],
                ),
              ),
              const Divider(),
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
      ),
      body: Column(
        children: <Widget>[
          const BackupReminderBanner(),
          Expanded(
            child: KeyedSubtree(
              key: ValueKey<int?>(context.watch<BranchState>().currentBranchId),
              child: body,
            ),
          ),
        ],
      ),
    );
  }
}
