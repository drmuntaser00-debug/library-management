import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/database/app_database.dart';
import '../data/repositories/accounting_repository.dart';
import '../data/repositories/attendance_repository.dart';
import '../data/repositories/employee_repository.dart';
import '../data/repositories/product_batch_repository.dart';
import '../data/repositories/product_repository.dart';
import '../data/repositories/sales_repository.dart';
import '../data/repositories/subscriber_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/attendance_shortcut_strings.dart';
import '../l10n/dashboard_strings.dart';
import '../l10n/erp_strings.dart';
import '../models/models.dart';
import '../navigation/home_section.dart';
import '../screens/attendance_checkin_screen.dart';
import '../services/accounting/ledger.dart';
import '../services/analytics/daily_series.dart';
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
import 'error_state.dart';
import 'loading_state.dart';
import 'section_header.dart';
import 'stat_card.dart';
import 'status_badge.dart';

/// لوحة التحكم: معلومات ورسوم ومؤشرات فقط (بدون اختصارات — الاختصارات كلها في القائمة الجانبية).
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
  List<DailyTotal> _weekly = <DailyTotal>[];
  List<AttendanceRecord> _attendanceToday = <AttendanceRecord>[];
  Map<String, double> _monthly = <String, double>{};
  int _employeesTotal = 0;
  int _employeesActive = 0;
  int _attendanceCheckedIn = 0;
  double _monthExpenses = 0;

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
      final database = context.read<AppDatabase>();
      final attendanceRepo = context.read<AttendanceRepository>();
      final tracksExpiry = context.read<AppSettingsState>().business.tracksExpiry;
      final now = DateTime.now();
      final todayStart = DateTime(now.year, now.month, now.day);
      final tomorrowStart = DateTime(now.year, now.month, now.day + 1);
      final weekStart = DateTime(now.year, now.month, now.day - 6);
      final subscribers = await subscriberRepo.list(branchId: branchId);
      final products = await productRepo.list(branchId: branchId);
      final sales = await salesRepo.listSales(
        branchId: branchId,
        limit: 300,
        completedOnly: true,
      );
      final weekSales = await salesRepo.listSales(
        branchId: branchId,
        from: weekStart,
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
      var monthExpenses = 0.0;
      try {
        final expenses = await AccountingRepository(database).listExpenses(
          branchId: branchId,
          month: DateTime(now.year, now.month),
        );
        monthExpenses = totalExpenses(expenses);
      } catch (_) {
        monthExpenses = 0;
      }
      var attendanceToday = <AttendanceRecord>[];
      try {
        attendanceToday = await attendanceRepo.list(
          from: todayStart,
          to: tomorrowStart,
          limit: 200,
        );
      } catch (_) {
        attendanceToday = <AttendanceRecord>[];
      }
      final checkedInKeys = <String>{};
      for (final record in attendanceToday) {
        if (!record.isCheckIn) continue;
        checkedInKeys.add(record.userId?.toString() ?? record.username ?? record.userName);
      }
      final weekly = buildDailySeries(weekSales, days: 7, reference: now);
      await financial.loadFinancialOverview();
      if (!mounted) return;
      setState(() {
        _subscribers = subscribers;
        _products = products;
        _sales = sales;
        _items = items;
        _monthly = monthly;
        _expiring = expiring;
        _weekly = weekly;
        _attendanceToday = attendanceToday;
        _attendanceCheckedIn = checkedInKeys.length;
        _monthExpenses = monthExpenses;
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

  String _timeLabel(DateTime at) =>
      '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final settings = context.watch<AppSettingsState>();
    final financial = context.watch<FinancialStateManager>();
    final colors = AppColors.of(context);
    final user = context.watch<AuthState>().currentUser;
    final sections = visibleSectionsFor(user, settings.business);
    final showSales = sections.contains(HomeSection.pos) ||
        sections.contains(HomeSection.sales) ||
        sections.contains(HomeSection.reports) ||
        (sections.contains(HomeSection.dashboard) && widget.showFinancials);
    final showEmployees = sections.contains(HomeSection.employees);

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
    final hasWeekly = _weekly.any((d) => d.total > 0);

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
          _kpiGrid(
            strings,
            financial,
            colors,
            activeCount,
            outCount,
            lowCount,
            settings,
            sections,
            _monthExpenses,
            _attendanceCheckedIn,
          ),
          if (showSales && hasWeekly) ...<Widget>[
            const SizedBox(height: AppSpacing.xl),
            SectionHeader(
              title: dashboardText(strings, 'dashboard_revenue_daily_title'),
              icon: Icons.show_chart,
            ),
            const SizedBox(height: AppSpacing.sm),
            AppCard(
              child: AppBarChart(
                color: colors.success,
                bars: <ChartBar>[
                  for (final day in _weekly) ChartBar(label: day.label, value: day.total),
                ],
              ),
            ),
          ],
          if (showSales && _monthly.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.xl),
            SectionHeader(title: strings.t('revenue_chart_title'), icon: Icons.calendar_month_outlined),
            const SizedBox(height: AppSpacing.sm),
            AppCard(
              child: AppBarChart(
                bars: <ChartBar>[
                  for (final entry in _monthly.entries) ChartBar(label: entry.key, value: entry.value),
                ],
              ),
            ),
          ],
          if (top.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.xl),
            SectionHeader(
              title: dashboardText(strings, 'dashboard_best_products_title'),
              icon: Icons.bar_chart,
            ),
            const SizedBox(height: AppSpacing.sm),
            AppCard(
              child: AppBarChart(
                color: colors.warning,
                bars: <ChartBar>[
                  for (final product in top) ChartBar(label: product.name, value: product.quantity),
                ],
              ),
            ),
          ],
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
          if (showEmployees && _attendanceToday.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.xl),
            SectionHeader(
              title: dashboardText(strings, 'dashboard_attendance_section_title'),
              icon: Icons.fingerprint,
            ),
            const SizedBox(height: AppSpacing.sm),
            AppCard(
              child: Column(
                children: <Widget>[
                  for (final record in _attendanceToday.take(6))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      leading: Icon(
                        record.isCheckIn ? Icons.login : Icons.logout,
                        color: record.isCheckIn ? colors.success : colors.warning,
                      ),
                      title: Text(
                        record.userName.trim().isEmpty
                            ? (record.username ?? '')
                            : record.userName,
                      ),
                      subtitle: Text(
                        '${record.isCheckIn ? dashboardText(strings, 'dashboard_attendance_in') : dashboardText(strings, 'dashboard_attendance_out')} • ${_timeLabel(record.at)}',
                      ),
                    ),
                ],
              ),
            ),
          ],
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
    double monthExpenses,
    int attendanceCheckedIn,
  ) {
    final t = (String key) => settings.term(strings, key);
    final showSales = sections.contains(HomeSection.pos) ||
        sections.contains(HomeSection.sales) ||
        sections.contains(HomeSection.reports) ||
        (sections.contains(HomeSection.dashboard) && widget.showFinancials);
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
        StatCard(
          title: t('kpi_sales_count'),
          value: '${financial.salesCount}',
          icon: Icons.receipt_long_outlined,
          color: colors.info,
          subtitle: dashboardFormat(strings, 'dashboard_avg_sale', <String, Object>{
            'amount': Formatters.money(financial.averageSale),
          }),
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
        StatCard(
          title: dashboardText(strings, 'dashboard_expenses_month'),
          value: Formatters.money(monthExpenses),
          icon: Icons.receipt_outlined,
          color: colors.danger,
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
      if (showEmployees) ...<Widget>[
        StatCard(
          title: t('kpi_employees'),
          value: '$_employeesTotal',
          icon: Icons.badge_outlined,
          color: colors.info,
          subtitle: strings.f('kpi_employees_active', <String, Object>{'count': _employeesActive}),
        ),
        StatCard(
          title: dashboardText(strings, 'dashboard_attendance_today'),
          value: '$attendanceCheckedIn',
          icon: Icons.fingerprint,
          color: colors.success,
          subtitle: dashboardFormat(strings, 'dashboard_attendance_subtitle', <String, Object>{
            'total': _employeesActive > 0 ? _employeesActive : _employeesTotal,
          }),
        ),
      ],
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
}
