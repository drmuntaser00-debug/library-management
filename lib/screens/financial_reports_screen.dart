import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/repositories/product_batch_repository.dart';
import '../data/repositories/product_repository.dart';
import '../data/repositories/sales_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/repositories/subscriber_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/extra_strings.dart';
import '../l10n/user_activity_strings.dart';
import 'user_activity_report_screen.dart';
import '../models/models.dart';
import '../services/analytics/report_summary.dart';
import '../services/analytics/top_products.dart';
import '../services/export/csv_builder.dart';
import '../services/export/excel_extended_reports.dart';
import '../services/export/excel_sales_export.dart';
import '../services/export/export_file_service.dart';
import '../services/export/pdf_customer_statements.dart';
import '../services/export/pdf_financial_report.dart';
import '../services/export/pdf_inventory_valuation.dart';
import '../services/export/pdf_profit_report.dart';
import '../services/reports/customer_statement.dart';
import '../services/reports/expiry_report.dart';
import '../services/reports/inventory_valuation.dart';
import '../services/reports/monthly_comparison.dart';
import '../services/reports/profit_report.dart';
import '../services/reports/top_debtors.dart';
import '../state/branch_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import '../widgets/app_bar_chart.dart';
import '../widgets/app_card.dart';
import '../widgets/app_filter_chips.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/loading_state.dart';
import '../widgets/section_header.dart';
import '../widgets/stat_card.dart';

class FinancialReportsScreen extends StatefulWidget {
  const FinancialReportsScreen({super.key});

  @override
  State<FinancialReportsScreen> createState() => _FinancialReportsScreenState();
}

class _FinancialReportsScreenState extends State<FinancialReportsScreen> {
  bool _loading = true;
  bool _busy = false;
  String _period = 'all';
  List<Sale> _sales = <Sale>[];
  List<Sale> _allSales = <Sale>[];
  List<SaleItem> _items = <SaleItem>[];
  List<Subscriber> _subscribers = <Subscriber>[];
  List<Product> _products = <Product>[];
  List<ProductBatch> _nearExpiryBatches = <ProductBatch>[];
  Map<String, double> _monthly = <String, double>{};
  double _purchases = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  DateTime? get _from {
    final now = DateTime.now();
    switch (_period) {
      case 'month':
        return DateTime(now.year, now.month, 1);
      case '30':
        return now.subtract(const Duration(days: 30));
      default:
        return null;
    }
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final salesRepo = context.read<SalesRepository>();
      final productRepo = context.read<ProductRepository>();
      final subscriberRepo = context.read<SubscriberRepository>();
      final batchRepo = context.read<ProductBatchRepository>();
      final branchId = context.read<BranchState>().currentBranchId;
      final from = _from;
      final sales = await salesRepo.listSales(from: from, branchId: branchId);
      final allSales = await salesRepo.listSales(branchId: branchId, limit: 5000);
      final items = await salesRepo.listAllItems(from: from);
      final monthly = await salesRepo.monthlyRevenue(months: 6);
      final purchases = await salesRepo.totalPurchasesCost();
      final subscribers = await subscriberRepo.list(branchId: branchId);
      final products = await productRepo.list(branchId: branchId);
      final batches = await batchRepo.nearExpiry(withinDays: 60, branchId: branchId);
      if (!mounted) return;
      setState(() {
        _sales = sales;
        _allSales = allSales;
        _items = items;
        _monthly = monthly;
        _purchases = purchases;
        _subscribers = subscribers;
        _products = products;
        _nearExpiryBatches = batches;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _exportCsv() async {
    final strings = context.s;
    final csv = buildCsv(
      <String>['invoice', 'customer', 'sale_date', 'subtotal', 'discount', 'tax', 'total', 'paid', 'remaining', 'payment_method'],
      _sales
          .map((s) => <String>[
                s.invoiceNumber,
                s.customerName ?? '',
                Formatters.dateTime(s.saleDate),
                s.subtotal.toStringAsFixed(2),
                s.discount.toStringAsFixed(2),
                s.taxAmount.toStringAsFixed(2),
                s.totalAmount.toStringAsFixed(2),
                s.paidAmount.toStringAsFixed(2),
                s.remainingAmount.toStringAsFixed(2),
                s.paymentMethod,
              ])
          .toList(),
    );
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.t('report_csv_title')),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(child: SelectableText(csv)),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(strings.t('close'))),
          ElevatedButton.icon(
            icon: const Icon(Icons.copy),
            label: Text(strings.t('copy')),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: csv));
              if (!mounted) return;
              showAppSnackBar(context, strings.t('copied'), type: AppSnackType.success);
            },
          ),
        ],
      ),
    );
  }

  Future<String> _storeName(AppStrings strings) async {
    return context.read<SettingsRepository>().getString('app_name', fallback: strings.t('app_name'));
  }

  Future<void> _saveExport(String fileName, List<int> bytes) async {
    final strings = context.s;
    try {
      final path = await context.read<ExportFileService>().saveBytes(fileName: fileName, bytes: bytes);
      if (!mounted) return;
      showAppSnackBar(
        context,
        strings.f('export_saved_at', <String, Object>{'path': path}),
        type: AppSnackType.success,
      );
    } catch (_) {
      if (mounted) showAppSnackBar(context, strings.t('export_failed'), type: AppSnackType.error);
    }
  }

  Future<void> _exportPdf() async {
    final strings = context.s;
    setState(() => _busy = true);
    try {
      final files = context.read<ExportFileService>();
      final storeName = await _storeName(strings);
      final periodLabel = _period == 'month'
          ? strings.t('this_month')
          : (_period == '30' ? strings.t('report_period_30') : strings.t('all_time'));
      final bytes = await buildFinancialReportPdf(
        strings: strings,
        storeName: storeName,
        periodLabel: periodLabel,
        summary: buildReportSummary(_sales),
        purchases: _purchases,
        sales: _sales,
        items: _items,
      );
      final stamp = files.timestamp();
      await _saveExport('financial_report_$stamp.pdf', bytes);
    } catch (_) {
      if (mounted) showAppSnackBar(context, strings.t('export_failed'), type: AppSnackType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportExcel() async {
    final strings = context.s;
    setState(() => _busy = true);
    try {
      final bytes = buildSalesExcel(_sales, strings);
      final stamp = context.read<ExportFileService>().timestamp();
      await _saveExport('sales_$stamp.xlsx', bytes);
    } catch (_) {
      if (mounted) showAppSnackBar(context, strings.t('export_failed'), type: AppSnackType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _runReportExport(Future<void> Function(AppStrings strings, ExportFileService files, String storeName) action) async {
    if (_busy) return;
    final strings = context.s;
    final files = context.read<ExportFileService>();
    setState(() => _busy = true);
    try {
      final storeName = await _storeName(strings);
      await action(strings, files, storeName);
    } catch (_) {
      if (mounted) showAppSnackBar(context, strings.t('export_failed'), type: AppSnackType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  ProfitReport get _profitReport => buildProfitReport(items: _items, products: _products);

  List<MonthlyComparisonRow> get _monthlyRows => buildMonthlyComparison(_sales, months: 6);

  List<TopDebtor> get _topDebtorsList => topDebtors(_subscribers, limit: 10);

  List<ExpiryRow> get _expiryRows => buildExpiryReport(_nearExpiryBatches, withinDays: 60);

  InventoryValuation get _valuation => buildInventoryValuation(_products);

  Future<void> _exportStatementsPdf() => _runReportExport((strings, files, storeName) async {
        final subscriberRepo = context.read<SubscriberRepository>();
        final statements = <CustomerStatement>[];
        for (final subscriber in _subscribers.where((s) => s.debts > 0)) {
          final history = subscriber.id == null
              ? <DebtEntry>[]
              : await subscriberRepo.debtHistory(subscriber.id!);
          statements.add(
            buildCustomerStatement(
              subscriber: subscriber,
              sales: _allSales,
              debtEntries: history,
            ),
          );
        }
        final bytes = await buildStatementsReportPdf(
          strings: strings,
          storeName: storeName,
          statements: statements,
        );
        await _saveExport('customer_statements_${files.timestamp()}.pdf', bytes);
      });

  Future<void> _exportAdvancedPdf() => _runReportExport((strings, files, storeName) async {
        final bytes = await buildProfitReportPdf(
          strings: strings,
          storeName: storeName,
          profit: _profitReport,
          monthly: _monthlyRows,
          debtors: _topDebtorsList,
          expiry: _expiryRows,
        );
        await _saveExport('advanced_report_${files.timestamp()}.pdf', bytes);
      });

  Future<void> _exportValuationPdf() => _runReportExport((strings, files, storeName) async {
        final bytes = await buildValuationReportPdf(
          strings: strings,
          storeName: storeName,
          valuation: _valuation,
        );
        await _saveExport('inventory_valuation_${files.timestamp()}.pdf', bytes);
      });

  Future<void> _exportValuationExcel() => _runReportExport((strings, files, _) async {
        final bytes = buildValuationExcel(_valuation, strings);
        await _saveExport('inventory_valuation_${files.timestamp()}.xlsx', bytes);
      });

  Future<void> _exportProfitExcel() => _runReportExport((strings, files, _) async {
        final bytes = buildProfitExcel(_profitReport, strings);
        await _saveExport('profit_report_${files.timestamp()}.xlsx', bytes);
      });

  Future<void> _exportDebtorsExcel() => _runReportExport((strings, files, _) async {
        final bytes = buildTopDebtorsExcel(_topDebtorsList, strings);
        await _saveExport('top_debtors_${files.timestamp()}.xlsx', bytes);
      });

  Future<void> _exportExpiryExcel() => _runReportExport((strings, files, _) async {
        final bytes = buildExpiryExcel(_expiryRows, strings);
        await _saveExport('expiry_list_${files.timestamp()}.xlsx', bytes);
      });

  Widget _tableCard(AppStrings strings, List<String> headers, List<List<String>> rows) {
    final colors = AppColors.of(context);
    if (rows.isEmpty) {
      return AppCard(child: Text(extraText(strings, 'report_no_data_yet'), style: TextStyle(color: colors.muted)));
    }
    return AppCard(
      padding: EdgeInsets.zero,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowHeight: 40,
          dataRowMinHeight: 36,
          dataRowMaxHeight: 44,
          columns: <DataColumn>[for (final h in headers) DataColumn(label: Text(h, style: const TextStyle(fontWeight: FontWeight.w700)))],
          rows: <DataRow>[
            for (final row in rows)
              DataRow(cells: <DataCell>[for (final cell in row) DataCell(Text(cell))]),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final e = (String key) => extraText(strings, key);
    if (_loading) return LoadingState(message: strings.t('loading'));
    final summary = buildReportSummary(_sales);
    final profit = summary.revenue - _purchases;
    final margin = summary.revenue > 0 ? (profit / summary.revenue) * 100 : 0.0;
    final top = topProductsByRevenue(_items, limit: 5);
    final profitReport = _profitReport;
    final monthlyRows = _monthlyRows;
    final topDebtorsList = _topDebtorsList;
    final expiryRows = _expiryRows;
    final valuation = _valuation;

    final now = DateTime.now();
    final todaySales = _allSales.where((s) => s.saleDate.year == now.year && s.saleDate.month == now.month && s.saleDate.day == now.day).toList();
    var todayCash = 0.0;
    var todayCard = 0.0;
    var todayCredit = 0.0;
    var todayCollected = 0.0;
    var todayRemaining = 0.0;
    for (final sale in todaySales) {
      switch (sale.paymentMethod) {
        case 'card':
          todayCard += sale.totalAmount;
          break;
        case 'credit':
          todayCredit += sale.totalAmount;
          break;
        default:
          todayCash += sale.totalAmount;
          break;
      }
      todayCollected += sale.paidAmount;
      todayRemaining += sale.remainingAmount;
    }
    final todayTotal = todayCash + todayCard + todayCredit;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: AppSpacing.pagePadding,
        children: <Widget>[
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              AppFilterChips(
                selectedId: _period,
                onSelected: (value) {
                  setState(() => _period = value);
                  _load();
                },
                options: <AppFilterOption>[
                  AppFilterOption(id: 'all', label: strings.t('all_time')),
                  AppFilterOption(id: 'month', label: strings.t('this_month')),
                  AppFilterOption(id: '30', label: strings.t('report_period_30')),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: <Widget>[
                  TextButton.icon(
                    onPressed: _busy ? null : _exportCsv,
                    icon: const Icon(Icons.table_view_outlined),
                    label: Text(strings.t('report_export_csv')),
                  ),
                  TextButton.icon(
                    onPressed: _busy ? null : _exportPdf,
                    icon: const Icon(Icons.picture_as_pdf_outlined),
                    label: Text(strings.t('report_pdf')),
                  ),
                  TextButton.icon(
                    onPressed: _busy ? null : _exportExcel,
                    icon: const Icon(Icons.grid_on_outlined),
                    label: Text(strings.t('report_excel')),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.md,
            children: <Widget>[
              SizedBox(width: 190, height: 112, child: StatCard(title: strings.t('report_revenue'), value: Formatters.money(summary.revenue), icon: Icons.payments_outlined, color: colors.success)),
              SizedBox(width: 190, height: 112, child: StatCard(title: strings.t('report_purchases'), value: Formatters.money(_purchases), icon: Icons.shopping_cart_outlined, color: colors.warning)),
              SizedBox(width: 190, height: 112, child: StatCard(title: strings.t('report_profit'), value: Formatters.money(profit), icon: Icons.trending_up, color: colors.info)),
              SizedBox(width: 190, height: 112, child: StatCard(title: strings.t('report_margin'), value: '${margin.toStringAsFixed(1)}%', icon: Icons.percent, color: Theme.of(context).colorScheme.primary)),
              SizedBox(width: 190, height: 112, child: StatCard(title: strings.t('kpi_sales_count'), value: '${summary.salesCount}', icon: Icons.receipt_long_outlined, color: colors.info)),
              SizedBox(width: 190, height: 112, child: StatCard(title: strings.t('debts_average'), value: Formatters.money(summary.averageSale), icon: Icons.calculate_outlined, color: colors.muted)),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          SectionHeader(title: e('day_close_title'), icon: Icons.point_of_sale_outlined),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(e('day_close_desc'), style: TextStyle(color: colors.muted)),
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: AppSpacing.lg,
                  runSpacing: AppSpacing.sm,
                  children: <Widget>[
                    _dayCloseItem(strings, e('day_close_cash'), todayCash, colors.success),
                    _dayCloseItem(strings, e('day_close_card'), todayCard, colors.info),
                    _dayCloseItem(strings, e('day_close_credit'), todayCredit, colors.warning),
                    _dayCloseItem(strings, e('day_close_total'), todayTotal, Theme.of(context).colorScheme.primary),
                    _dayCloseItem(strings, e('day_close_collected'), todayCollected, colors.success),
                    _dayCloseItem(strings, e('day_close_remaining'), todayRemaining, colors.danger),
                    _dayCloseItem(strings, e('day_close_count'), todaySales.length.toDouble(), colors.muted, isCount: true),
                  ],
                ),
              ],
            ),
          ),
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
          const SizedBox(height: AppSpacing.xl),
          SectionHeader(title: strings.t('report_top_products'), icon: Icons.star_outline),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            child: top.isEmpty
                ? Text(strings.t('no_data_yet'))
                : Column(
                    children: <Widget>[
                      for (final product in top)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          leading: const Icon(Icons.inventory_2_outlined),
                          title: Text(product.name),
                          subtitle: Text('${strings.t('report_units_sold')}: ${product.quantity.toStringAsFixed(0)}'),
                          trailing: Text(
                            Formatters.money(product.revenue),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: AppSpacing.xl),
          SectionHeader(title: e('report_extended_title'), icon: Icons.analytics_outlined),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: <Widget>[
              AppSecondaryAction(label: e('report_export_pdf_all'), icon: Icons.picture_as_pdf_outlined, onPressed: _busy ? null : _exportAdvancedPdf),
              AppSecondaryAction(label: e('report_customer_statements'), icon: Icons.receipt_long_outlined, onPressed: _busy ? null : _exportStatementsPdf),
              AppSecondaryAction(label: e('report_inventory_valuation'), icon: Icons.inventory_outlined, onPressed: _busy ? null : _exportValuationPdf),
              AppSecondaryAction(label: e('report_export_excel_valuation'), icon: Icons.grid_on_outlined, onPressed: _busy ? null : _exportValuationExcel),
              AppSecondaryAction(label: e('report_export_excel_profit'), icon: Icons.grid_on_outlined, onPressed: _busy ? null : _exportProfitExcel),
              AppSecondaryAction(label: e('report_export_excel_debtors'), icon: Icons.grid_on_outlined, onPressed: _busy ? null : _exportDebtorsExcel),
              AppSecondaryAction(label: e('report_export_excel_expiry'), icon: Icons.grid_on_outlined, onPressed: _busy ? null : _exportExpiryExcel),
              AppSecondaryAction(
                label: userActivityText(strings, 'nav_user_activity'),
                icon: Icons.history_edu_outlined,
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const UserActivityReportScreen()),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(e('report_profit_by_product'), style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: AppSpacing.sm),
          _tableCard(
            strings,
            <String>[e('col_product'), e('col_qty'), e('col_revenue'), e('col_cost'), e('col_profit')],
            <List<String>>[
              for (final line in profitReport.byProduct.take(10))
                <String>[
                  line.name,
                  line.quantity.toStringAsFixed(0),
                  Formatters.money(line.revenue),
                  Formatters.money(line.cost),
                  Formatters.money(line.profit),
                ],
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(e('report_profit_by_category'), style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: AppSpacing.sm),
          _tableCard(
            strings,
            <String>[e('col_category'), e('col_revenue'), e('col_cost'), e('col_profit')],
            <List<String>>[
              for (final line in profitReport.byCategory)
                <String>[
                  line.name,
                  Formatters.money(line.revenue),
                  Formatters.money(line.cost),
                  Formatters.money(line.profit),
                ],
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(e('report_monthly_comparison'), style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: AppSpacing.sm),
          _tableCard(
            strings,
            <String>[e('col_month'), e('col_revenue'), e('col_orders'), e('col_change')],
            <List<String>>[
              for (final row in monthlyRows)
                <String>[
                  row.key,
                  Formatters.money(row.revenue),
                  '${row.orders}',
                  row.changePercent == null ? '-' : '${row.changePercent!.toStringAsFixed(1)}%',
                ],
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(e('report_inventory_valuation'), style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(child: Text('${e('col_value')}: ${Formatters.money(valuation.totalCost)}', style: const TextStyle(fontWeight: FontWeight.w700))),
                    Expanded(child: Text('${e('col_revenue')}: ${Formatters.money(valuation.totalPotentialRevenue)}')),
                    Expanded(child: Text('${e('col_profit')}: ${Formatters.money(valuation.totalPotentialProfit)}')),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                if (valuation.rows.isEmpty)
                  Text(e('report_no_data_yet'), style: TextStyle(color: colors.muted))
                else
                  for (final row in valuation.rows.take(8))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(row.product.name),
                      subtitle: Text('${row.quantity.toStringAsFixed(0)} × ${Formatters.money(row.unitCost)}'),
                      trailing: Text(Formatters.money(row.totalCost), style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(e('report_top_debtors'), style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: AppSpacing.sm),
          _tableCard(
            strings,
            <String>[strings.t('col_name'), strings.t('phone'), e('col_debt'), e('col_share')],
            <List<String>>[
              for (final debtor in topDebtorsList)
                <String>[
                  debtor.subscriber.name,
                  debtor.subscriber.phone ?? '-',
                  Formatters.money(debtor.debt),
                  '${debtor.sharePercent.toStringAsFixed(1)}%',
                ],
            ],
          ),
          if (expiryRows.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            Text(e('report_expiry_list'), style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: AppSpacing.sm),
            _tableCard(
              strings,
              <String>[e('col_product'), e('col_batch'), e('col_expiry'), e('col_days_left'), e('col_qty')],
              <List<String>>[
                for (final row in expiryRows.take(15))
                  <String>[
                    row.batch.productName ?? '#${row.batch.productId}',
                    row.batch.batchNo ?? '-',
                    Formatters.date(row.batch.expiryDate),
                    '${row.daysLeft}',
                    row.batch.quantity.toStringAsFixed(0),
                  ],
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }

  Widget _dayCloseItem(AppStrings strings, String label, double value, Color color, {bool isCount = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
        Text(
          isCount ? value.toStringAsFixed(0) : Formatters.money(value),
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
        ),
      ],
    );
  }
}

/// زر إجراء ثانوي خفيف داخل شاشة التقارير.
class AppSecondaryAction extends StatelessWidget {
  const AppSecondaryAction({super.key, required this.label, required this.icon, this.onPressed});

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 18),
      label: Text(label),
    );
  }
}
