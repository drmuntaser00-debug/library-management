import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../domain/verticals/app_module.dart';
import '../domain/verticals/business_template.dart';
import '../l10n/app_strings.dart';
import '../l10n/saas_strings.dart';
import '../models/user.dart';
import '../navigation/home_section.dart';
import '../services/security/permissions.dart';
import '../state/app_settings_state.dart';
import '../state/auth_state.dart';
import '../state/branch_state.dart';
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
import 'financial_reports_screen.dart';
import 'global_search_screen.dart';
import 'inventory_screen.dart';
import 'kitchen_display_screen.dart';
import 'login_screen.dart';
import 'loyalty_screen.dart';
import 'pos_screen.dart';
import 'products_screen.dart';
import 'purchases_screen.dart';
import 'sales_history_screen.dart';
import 'subscription_plans_screen.dart';
import 'super_admin_dashboard.dart';
import 'system_settings_screen.dart';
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
  HomeSection _current = HomeSection.dashboard;

  static const Map<HomeSection, AppModule> _moduleOf = <HomeSection, AppModule>{
    HomeSection.dashboard: AppModule.dashboard,
    HomeSection.clients: AppModule.clients,
    HomeSection.pos: AppModule.pos,
    HomeSection.products: AppModule.products,
    HomeSection.debts: AppModule.debts,
    HomeSection.employees: AppModule.employees,
    HomeSection.reports: AppModule.reports,
    HomeSection.plans: AppModule.plans,
    HomeSection.users: AppModule.users,
    HomeSection.branches: AppModule.branches,
    HomeSection.inventory: AppModule.inventory,
    HomeSection.sales: AppModule.sales,
    HomeSection.tables: AppModule.tables,
    HomeSection.tools: AppModule.tools,
    HomeSection.settings: AppModule.settings,
    HomeSection.data: AppModule.data,
    HomeSection.kitchen: AppModule.kitchen,
    HomeSection.purchases: AppModule.purchases,
    HomeSection.loyalty: AppModule.loyalty,
    HomeSection.audit: AppModule.audit,
    HomeSection.subscription: AppModule.subscription,
    HomeSection.backup: AppModule.backup,
  };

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

  /// أقسام نصوصها في ملف نصوص المزايا الإضافية (saas_strings).
  static const Set<HomeSection> _saasSections = <HomeSection>{
    HomeSection.kitchen,
    HomeSection.purchases,
    HomeSection.loyalty,
    HomeSection.audit,
    HomeSection.subscription,
    HomeSection.backup,
  };

  /// عنوان القسم حسب اللغة ونوع النشاط.
  String _sectionLabel(AppSettingsState settings, AppStrings strings, HomeSection section) {
    final key = _titleKey[section] ?? 'app_name';
    if (_saasSections.contains(section)) return saasText(strings, key);
    return settings.term(strings, key);
  }

  List<HomeSection> _sectionsFor(User user) {
    final template = context.read<AppSettingsState>().business;
    final modules = modulesForTemplate(template);
    final list = <HomeSection>[];
    for (final section in HomeSection.values) {
      final module = _moduleOf[section];
      if (module == null || modules[module] != true) continue;
      // الصلاحيات تحدد ما يظهر لكل دور (الموظف / المدير / المسئول العام).
      if (!can(user, permissionForSection(section))) continue;
      list.add(section);
    }
    return list;
  }

  Widget _buildSection(HomeSection section) {
    switch (section) {
      case HomeSection.dashboard:
        final user = context.watch<AuthState>().currentUser;
        final isSuper = user?.role == UserRole.superAdmin;
        final isAdmin = user?.role == UserRole.admin || isSuper;
        if (isSuper) {
          return SuperAdminDashboard(onOpen: _open);
        }
        if (isAdmin) {
          return AdminDashboard(onOpen: _open);
        }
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
        return const SystemSettingsScreen();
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

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthState>().currentUser;
    if (user == null) return const LoginScreen();
    final strings = context.s;
    final settings = context.watch<AppSettingsState>();
    final sections = _sectionsFor(user);
    final active = sections.contains(_current) ? _current : sections.first;
    final title = _sectionLabel(settings, strings, active);
    final wide = MediaQuery.of(context).size.width >= AppSpacing.wideBreakpoint;
    final body = _buildSection(active);

    if (wide) {
      final extended = MediaQuery.of(context).size.width >= AppSpacing.railExtendedBreakpoint;
      return Scaffold(
        appBar: AppBar(
          title: Text(title),
          actions: <Widget>[
            IconButton(
              tooltip: strings.t('search'),
              icon: const Icon(Icons.search),
              onPressed: _openSearch,
            ),
            const NotificationsButton(),
            _branchSelector(context),
            IconButton(
              tooltip: strings.t('logout'),
              icon: const Icon(Icons.logout),
              onPressed: _logout,
            ),
          ],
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
      appBar: AppBar(
        title: Text(title),
        actions: <Widget>[
          IconButton(
            tooltip: strings.t('search'),
            icon: const Icon(Icons.search),
            onPressed: _openSearch,
          ),
          const NotificationsButton(),
          _branchSelector(context),
          IconButton(
            tooltip: strings.t('logout'),
            icon: const Icon(Icons.logout),
            onPressed: _logout,
          ),
        ],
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
                    Text(user.displayName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                    Text(strings.t('role_${_roleKey(user.role)}'), style: Theme.of(context).textTheme.bodySmall),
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

  String _roleKey(UserRole role) {
    switch (role) {
      case UserRole.superAdmin:
        return 'super_admin';
      case UserRole.admin:
        return 'admin';
      case UserRole.employee:
        return 'employee';
    }
  }
}
