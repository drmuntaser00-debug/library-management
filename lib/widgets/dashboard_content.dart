import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/employee_repository.dart';
import '../data/repositories/product_batch_repository.dart';
import '../data/repositories/product_repository.dart';
import '../data/repositories/sales_repository.dart';
import '../data/repositories/subscriber_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/erp_strings.dart';
import '../l10n/attendance_shortcut_strings.dart';
import '../models/models.dart';
import '../navigation/home_section.dart';
import '../screens/attendance_checkin_screen.dart';
import '../services/analytics/due_subscribers.dart';
import '../services/analytics/insights.dart';
import '../services/analytics/stock_alerts.dart';
import '../services/analytics/top_products.dart';
import '../services/security/permissions.dart';
import '../state/app_settings_state.dart';
import '../state/auth_state.dart';
import '../state/branch_state.dart';
import '../state/financial_state_manager.dart';
import '../state/live_refresh.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import 'app_bar_chart.dart';
import 'app_card.dart';
import 'app_map_section.dart';
import 'error_state.dart';
import 'loading_state.dart';
import 'quick_action_grid.dart';
import 'section_header.dart';
import 'stat_card.dart';
import 'status_badge.dart';

class DashboardContent extends StatefulWidget {
  const DashboardContent({
    super.key,
    required this.onOpen,
    this.showFinancials = true,
    this.showAdminActions = false,
  });

  final void Function(HomeSection section) onOpen;
  final bool showFinancials;
  final bool showAdminActions;

  @override
  State<DashboardContent> createState() => _DashboardContentState();
}

class _DashboardContentState extends State<DashboardContent>
    with LiveRefresh<DashboardContent> {
  bool _loading = true;
  String? _error;
  List<Subscriber> _subscribers = <Subscriber>[];
  List<Product> _products = <Product>[];
  List<Sale> _sales = <Sale>[];
  List<SaleItem> _items = <SaleItem>[];
  List<ProductBatch> _expiring = <ProductBatch>[];
  Map<String, double> _monthly = <String, double>{};
  int _employeesTotal = 0;
  int _employeesActive = 0;

  @override
  void initState() {
    super.initState();
    startLiveRefresh();
    _load();
  }

  @override
  void dispose() {
    stopLiveRefresh();
    super.dispose();
  }

  @override
  void onLiveDataChanged() => _load(silent: true);

  Future<void> _load({bool silent = false}) async {
    if (!mounted) return;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final branchId = context.read<BranchState>().currentBranchId;
      final financial = context.read<FinancialStateManager>();
      final subscriberRepo = context.read<SubscriberRepository>();
      final productRepo = context.read<ProductRepository>();
      final salesRepo = context.read<SalesRepository>();
      final employeeRepo = context.read<EmployeeRepository>();
      final tracksExpiry = context.read<AppSettingsState>().business.tracksExpiry;
      final subscribers = await subscriberRepo.list(branchId: branchId);
      final products = await productRepo.list(branchId: branchId);
      final sales = await salesRepo.listSales(
        branchId: branchId,
        limit: 300,
        completedOnly: true,
      );
      final items = await salesRepo.listAllItems(branchId: branchId, completedOnly: true);
      final monthly = await salesRepo.monthlyRevenue(months: 6, branchId: branchId);
      final expiring = tracksExpiry
          ? await context
              .read<ProductBatchRepository>()
              .nearExpiry(withinDays: 30, branchId: branchId)
          : <ProductBatch>[];
      var employeesTotal = 0;
      var employeesActive = 0;
      try {
        employeesTotal = await employeeRepo.count();
        employeesActive = await employeeRepo.countActive();
      } catch (_) {
        employeesTotal = 0;
        employeesActive = 0;
      }
      await financial.loadFinancialOverview();
      if (!mounted) return;
      setState(() {
        _subscribers = subscribers;
        _products = products;
        _sales = sales;
        _items = items;
        _monthly = monthly;
        _expiring = expiring;
        _employeesTotal = employeesTotal;
        _employeesActive = employeesActive;
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = '$error';
        _loading = false;
      });
    }
  }

  String _insightText(AppStrings strings, Insight insight) {
    switch (insight.type) {
      case InsightType.salesUp:
        return strings.f('insight_sales_up', <String, Object>{
          'percent': insight.number.toStringAsFixed(1),
        });
      case InsightType.salesDown:
        return strings.f('insight_sales_down', <String, Object>{
          'percent': insight.number.toStringAsFixed(1),
        });
      case InsightType.noSalesThisMonth:
        return strings.t('insight_no_sales');
      case InsightType.lowStock:
        return strings.f('insight_low_stock', <String, Object>{'count': insight.number.toInt()});
      case InsightType.outOfStock:
        return strings.f('insight_out_of_stock', <String, Object>{'count': insight.number.toInt()});
      case InsightType.debtsHigh:
        return strings.f('insight_debts_high', <String, Object>{
          'amount': Formatters.money(insight.number),
          'count': insight.text,
        });
      case InsightType.expiringSoon:
        return strings.f('insight_expiring_soon', <String, Object>{
          'count': insight.number.toInt(),
          'days': insight.text,
        });
      case InsightType.topProduct:
        return strings.f('insight_top_product', <String, Object>{'name': insight.text});
      case InsightType.peakHour:
        return erpFormat(strings, 'insight_peak_hour', <String, Object>{
          'hour': insight.number.toInt(),
          'orders': insight.text,
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final settings = context.watch<AppSettingsState>();
    final financial = context.watch<FinancialStateManager>();
    final colors = AppColors.of(context);
    final user = context.watch<AuthState>().currentUser;
    final sections = visibleSectionsFor(user, settings.business);

    if (_loading) return LoadingState(message: strings.t('loading'));
    if (_error != null) {
      return ErrorState(message: _error!, onRetry: _load, retryLabel: strings.t('retry'));
    }

    final alerts = analyzeStock(_products);
    final outCount = alerts.where((a) => a.level == StockAlertLevel.out).length;
    final lowCount = alerts.where((a) => a.level == StockAlertLevel.low).length;
    final activeCount = countActiveSubscribers(_subscribers);
    final due = subscribersDueSoon(_subscribers, withinDays: 7, includeOverdue: false);
    final insights = buildInsights(
      sales: _sales,
      products: _products,
      subscribers: _subscribers,
      totalDebts: financial.totalDebts,
      debtorsCount: financial.debtorsCount,
      saleItems: _items,
    );
    final top = topProductsByQuantity(_items, limit: 5);

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: AppSpacing.pagePadding,
        children: <Widget>[
          if (user != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs, bottom: AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    strings.f('welcome_user', <String, Object>{'name': user.displayName}),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    settings.business.label(settings.languageCode),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.muted),
                  ),
                ],
              ),
            ),
          if (user != null && canUseSelfAttendance(user)) ...<Widget>[
            _attendanceShortcutCard(context, strings, colors),
            const SizedBox(height: AppSpacing.xl),
          ],
          _kpiGrid(strings, financial, colors, activeCount, outCount, lowCount, settings, sections),
          if (_expiring.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.xl),
            SectionHeader(
              title: strings.t('near_expiry_title'),
              icon: Icons.event_busy_outlined,
              actionLabel: strings.t('view_all'),
              onAction: () => widget.onOpen(HomeSection.inventory),
            ),
            const SizedBox(height: AppSpacing.sm),
            AppCard(
              child: Column(
                children: <Widget>[
                  for (final batch in _expiring.take(5))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      leading: const Icon(Icons.medication_outlined),
                      title: Text(batch.productName ?? '#${batch.productId}'),
                      subtitle: Text(
                        <String>[
                          if ((batch.batchNo ?? '').isNotEmpty)
                            '${strings.t('batch_no')}: ${batch.batchNo}',
                          '${strings.t('expiry_date')}: ${Formatters.date(batch.expiryDate)}',
                        ].join(' • '),
                      ),
                      trailing: StatusBadge(
                        label: batch.isExpired
                            ? strings.t('expiry_expired')
                            : strings.f('expiry_days_left', <String, Object>{
                                'days': batch.daysUntilExpiry ?? 0,
                              }),
                        color: batch.isExpired ? colors.danger : colors.warning,
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.xl),
          SectionHeader(title: strings.t('quick_actions'), icon: Icons.bolt_outlined),
          const SizedBox(height: AppSpacing.sm),
          _quickActions(strings, colors, sections),
          const SizedBox(height: AppSpacing.xl),
          AppMapSection(onOpen: widget.onOpen),
          if (insights.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.xl),
            SectionHeader(title: strings.t('insights_title'), icon: Icons.auto_awesome_outlined),
            const SizedBox(height: AppSpacing.sm),
            AppCard(
              child: Column(
                children: <Widget>[
                  for (final insight in insights)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Icon(Icons.circle, size: 8, color: Theme.of(context).colorScheme.primary),
                          const SizedBox(width: 10),
                          Expanded(child: Text(_insightText(strings, insight))),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (_monthly.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.xl),
            SectionHeader(title: strings.t('revenue_chart_title'), icon: Icons.show_chart),
            const SizedBox(height: AppSpacing.sm),
            AppCard(
              child: AppBarChart(
                bars: <ChartBar>[
                  for (final entry in _monthly.entries) ChartBar(label: entry.key, value: entry.value),
                ],
              ),
            ),
          ],
          if (due.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.xl),
            SectionHeader(
              title: strings.t('expiring_title'),
              icon: Icons.event_busy_outlined,
              actionLabel: strings.t('view_all'),
              onAction: () => widget.onOpen(HomeSection.clients),
            ),
            const SizedBox(height: AppSpacing.sm),
            AppCard(
              child: Column(
                children: <Widget>[
                  for (final entry in due.take(5))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      leading: const Icon(Icons.person_outline),
                      title: Text(entry.subscriber.name),
                      subtitle: Text(entry.subscriber.phone ?? ''),
                      trailing: StatusBadge(
                        label: strings.f('expiring_in_days', <String, Object>{'days': entry.daysLeft}),
                        color: entry.daysLeft <= 2 ? colors.danger : colors.warning,
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (_sales.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.xl),
            SectionHeader(
              title: strings.t('recent_sales_title'),
              icon: Icons.receipt_long_outlined,
              actionLabel: strings.t('view_all'),
              onAction: () => widget.onOpen(HomeSection.sales),
            ),
            const SizedBox(height: AppSpacing.sm),
            AppCard(
              child: Column(
                children: <Widget>[
                  for (final sale in _sales.take(5))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      leading: const Icon(Icons.receipt_outlined),
                      title: Text(sale.invoiceNumber),
                      subtitle: Text(sale.customerName ?? ''),
                      trailing: Text(
                        Formatters.money(sale.totalAmount),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (top.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.xl),
            SectionHeader(title: strings.t('top_products_title'), icon: Icons.star_outline),
            const SizedBox(height: AppSpacing.sm),
            AppCard(
              child: Column(
                children: <Widget>[
                  for (final product in top)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      leading: const Icon(Icons.inventory_2_outlined),
                      title: Text(product.name),
                      trailing: Text('${product.quantity.toStringAsFixed(0)}'),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }

  /// اختصار بارز لتسجيل حضور الموظف بمسح QR البوابة من غير ما يدوّر في القائمة.
  Widget _attendanceShortcutCard(
    BuildContext context,
    AppStrings strings,
    AppColors colors,
  ) {
    final primary = Theme.of(context).colorScheme.primary;
    return AppCard(
      key: const ValueKey<String>('dashboard_attendance_shortcut'),
      onTap: () => _openAttendanceCheckin(context),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(
        children: <Widget>[
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: primary.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.qr_code_scanner, color: primary, size: 28),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  strings.t('nav_attendance_checkin'),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
                const SizedBox(height: 2),
                Text(
                  attendanceShortcutText(strings, 'attendance_quick_desc'),
                  style: TextStyle(color: colors.muted, fontSize: 12.5),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_left, color: colors.muted),
        ],
      ),
    );
  }

  void _openAttendanceCheckin(BuildContext context) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const AttendanceCheckinScreen(),
      ),
    );
  }

  Widget _kpiGrid(
    AppStrings strings,
    FinancialStateManager financial,
    AppColors colors,
    int activeCount,
    int outCount,
    int lowCount,
    AppSettingsState settings,
    List<HomeSection> sections,
  ) {
    final t = (String key) => settings.term(strings, key);
    final showSales = sections.contains(HomeSection.pos) ||
        sections.contains(HomeSection.sales) ||
        sections.contains(HomeSection.reports) ||
        sections.contains(HomeSection.dashboard) && widget.showFinancials;
    final showDebts = sections.contains(HomeSection.debts);
    final showSubscribers = sections.contains(HomeSection.clients);
    final showProducts = sections.contains(HomeSection.products) ||
        sections.contains(HomeSection.inventory);
    final showEmployees = sections.contains(HomeSection.employees);
    final cards = <Widget>[
      if (showSales) ...<Widget>[
        StatCard(
          title: t('kpi_today_sales'),
          value: Formatters.money(financial.todaySales),
          icon: Icons.today_outlined,
          color: colors.success,
        ),
        StatCard(
          title: t('kpi_month_sales'),
          value: Formatters.money(financial.monthSales),
          icon: Icons.calendar_month_outlined,
          color: colors.info,
        ),
      ],
      if (widget.showFinancials) ...<Widget>[
        StatCard(
          title: t('kpi_total_sales'),
          value: Formatters.money(financial.totalSales),
          icon: Icons.payments_outlined,
          color: Theme.of(context).colorScheme.primary,
        ),
        StatCard(
          title: t('kpi_profit'),
          value: Formatters.money(financial.profit),
          icon: Icons.trending_up,
          color: colors.success,
        ),
      ],
      if (showDebts)
        StatCard(
          title: t('kpi_debts'),
          value: Formatters.money(financial.totalDebts),
          icon: Icons.account_balance_wallet_outlined,
          color: colors.danger,
          subtitle: '${financial.debtorsCount}',
        ),
      if (showSubscribers)
        StatCard(
          title: t('kpi_subscribers'),
          value: '${_subscribers.length}',
          icon: Icons.people_alt_outlined,
          color: colors.info,
          subtitle: strings.f('kpi_active_subscribers') + ': $activeCount',
        ),
      if (showEmployees)
        StatCard(
          title: t('kpi_employees'),
          value: '$_employeesTotal',
          icon: Icons.badge_outlined,
          color: colors.info,
          subtitle: strings.f('kpi_employees_active', <String, Object>{'count': _employeesActive}),
        ),
      if (showProducts) ...<Widget>[
        StatCard(
          title: t('kpi_products'),
          value: '${_products.length}',
          icon: Icons.inventory_2_outlined,
          color: Theme.of(context).colorScheme.primary,
        ),
        StatCard(
          title: t('kpi_low_stock'),
          value: '$lowCount',
          icon: Icons.warning_amber_outlined,
          color: colors.warning,
        ),
        StatCard(
          title: t('kpi_out_of_stock'),
          value: '$outCount',
          icon: Icons.remove_shopping_cart_outlined,
          color: colors.danger,
        ),
      ],
      if (widget.showFinancials)
        StatCard(
          title: t('kpi_inventory_value'),
          value: Formatters.money(financial.totalInventoryValue),
          icon: Icons.inventory_outlined,
          color: colors.info,
        ),
    ];
    if (cards.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = (constraints.maxWidth / 190).floor().clamp(2, 6);
        final width = (constraints.maxWidth - (columns - 1) * AppSpacing.md) / columns;
        return Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.md,
          children: <Widget>[
            for (final card in cards) SizedBox(width: width, height: 112, child: card),
          ],
        );
      },
    );
  }

  Widget _quickActions(
    AppStrings strings,
    AppColors colors,
    List<HomeSection> sections,
  ) {
    final actions = <QuickAction>[
      if (sections.contains(HomeSection.pos))
        QuickAction(
          icon: Icons.point_of_sale_outlined,
          label: strings.t('nav_pos'),
          color: colors.success,
          onTap: () => widget.onOpen(HomeSection.pos),
        ),
      if (sections.contains(HomeSection.clients)) ...<QuickAction>[
        QuickAction(
          icon: Icons.person_add_alt_1_outlined,
          label: strings.t('add_subscriber'),
          color: colors.info,
          onTap: () => widget.onOpen(HomeSection.clients),
        ),
        QuickAction(
          icon: Icons.people_alt_outlined,
          label: strings.t('nav_clients'),
          color: Theme.of(context).colorScheme.primary,
          onTap: () => widget.onOpen(HomeSection.clients),
        ),
      ],
      if (sections.contains(HomeSection.debts))
        QuickAction(
          icon: Icons.account_balance_wallet_outlined,
          label: strings.t('nav_debts'),
          color: colors.danger,
          onTap: () => widget.onOpen(HomeSection.debts),
        ),
      if (sections.contains(HomeSection.products))
        QuickAction(
          icon: Icons.inventory_2_outlined,
          label: strings.t('nav_products'),
          color: colors.warning,
          onTap: () => widget.onOpen(HomeSection.products),
        ),
      if (widget.showAdminActions && sections.contains(HomeSection.reports))
        QuickAction(
          icon: Icons.insert_chart_outlined,
          label: strings.t('nav_reports'),
          color: colors.info,
          onTap: () => widget.onOpen(HomeSection.reports),
        ),
      if (widget.showAdminActions && sections.contains(HomeSection.branches))
        QuickAction(
          icon: Icons.store_mall_directory_outlined,
          label: strings.t('nav_branches'),
          color: Theme.of(context).colorScheme.primary,
          onTap: () => widget.onOpen(HomeSection.branches),
        ),
    ];
    if (actions.isEmpty) return const SizedBox.shrink();
    return QuickActionGrid(actions: actions);
  }
}
