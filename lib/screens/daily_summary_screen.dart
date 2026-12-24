import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/sales_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/repositories/subscriber_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/pos_v2_strings.dart';
import '../models/models.dart';
import '../services/analytics/daily_summary.dart';
import '../state/branch_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import '../widgets/app_bar_chart.dart';
import '../widgets/kpi_tile.dart';
import '../widgets/sale_receipt_dialog.dart';
import '../widgets/surface_card.dart';

/// ملخص اليوم لنقطة البيع: المحصّل، صافي المبيعات، عدد الفواتير، متوسط الفاتورة،
/// المبيعات حسب الساعة، نقدي/بطاقة، النقدية المتوقعة في الدرج، الأكثر مبيعاً،
/// وأحدث الفواتير مع إعادة الطباعة.
class DailySummaryScreen extends StatefulWidget {
  const DailySummaryScreen({super.key, this.initialDay});

  final DateTime? initialDay;

  @override
  State<DailySummaryScreen> createState() => _DailySummaryScreenState();
}

class _DailySummaryScreenState extends State<DailySummaryScreen> {
  late DateTime _day;
  bool _loading = true;
  DailySummaryData? _data;
  String _storeName = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    _day = _dateOnly(widget.initialDay ?? DateTime.now());
    // ننتظر أول frame حتى يصبح سياق Localizations جاهزاً قبل قراءة النصوص.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  DateTime _dateOnly(DateTime value) => DateTime(value.year, value.month, value.day);

  Future<void> _load() async {
    if (!mounted) return;
    final fallbackName = context.s.t('app_name');
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final branchId = context.read<BranchState>().currentBranchId;
      final salesRepo = context.read<SalesRepository>();
      final settingsRepo = context.read<SettingsRepository>();
      final subscriberRepo = context.read<SubscriberRepository>();
      final start = _day;
      final end = start.add(const Duration(days: 1));
      final endInclusive = end.subtract(const Duration(seconds: 1));
      final sales = await salesRepo.listSales(
        from: start,
        to: endInclusive,
        branchId: branchId,
        completedOnly: true,
      );
      final items = await salesRepo.listAllItems(
        from: start,
        to: endInclusive,
        branchId: branchId,
        completedOnly: true,
      );
      var debtPayments = <Payment>[];
      try {
        debtPayments = await subscriberRepo.debtPaymentsInRange(
          from: start,
          to: end,
          branchId: branchId,
        );
      } catch (_) {
        debtPayments = <Payment>[];
      }
      var storeName = fallbackName;
      try {
        storeName = await settingsRepo.getString('app_name', fallback: fallbackName);
      } catch (_) {
        storeName = fallbackName;
      }
      final data = buildDailySummary(
        day: _day,
        sales: sales,
        items: items,
        debtPayments: debtPayments,
      );
      if (!mounted) return;
      setState(() {
        _data = data;
        _storeName = storeName;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$error';
      });
    }
  }

  void _shiftDay(int delta) {
    final today = _dateOnly(DateTime.now());
    final next = _day.add(Duration(days: delta));
    if (next.isAfter(today)) return;
    setState(() => _day = next);
    _load();
  }

  Future<void> _reprint(Sale sale) async {
    if (sale.id == null) return;
    final strings = context.s;
    final items = await context.read<SalesRepository>().itemsForSale(sale.id!);
    if (!mounted) return;
    await showSaleReceiptDialog(
      context,
      sale: sale,
      items: items,
      storeName: _storeName.isEmpty ? strings.t('app_name') : _storeName,
    );
  }

  Widget _daySwitcher(AppStrings strings, AppColors colors) {
    final theme = Theme.of(context);
    final today = _dateOnly(DateTime.now());
    final isToday = _day == today;
    return SurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
      child: Row(
        children: <Widget>[
          IconButton(
            icon: const Icon(Icons.chevron_left),
            onPressed: () => _shiftDay(-1),
          ),
          Expanded(
            child: Column(
              children: <Widget>[
                Text(
                  isToday ? '${posV2Text(strings, 'today')} • ${Formatters.date(_day)}' : Formatters.date(_day),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right),
            onPressed: isToday ? null : () => _shiftDay(1),
          ),
        ],
      ),
    );
  }

  Widget _kpiWrap(AppStrings strings, AppColors colors, DailySummaryData data) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width >= 900 ? 4 : 2;
        final spacing = AppSpacing.md;
        final tileWidth = (width - spacing * (columns - 1)) / columns;
        final tiles = <Widget>[
          KpiTile(
            label: posV2Text(strings, 'kpi_takings'),
            value: Formatters.money(data.takings),
            icon: Icons.payments_outlined,
            tint: colors.accent,
            subtitle: '${posV2Text(strings, 'sales_tax_collected')}: ${Formatters.money(data.taxTotal)}',
          ),
          KpiTile(
            label: posV2Text(strings, 'kpi_net_sales'),
            value: Formatters.money(data.netSales),
            icon: Icons.trending_up,
            tint: colors.success,
            subtitle: data.discountTotal > 0
                ? '${posV2Text(strings, 'total_discounts')}: ${Formatters.money(data.discountTotal)}'
                : null,
          ),
          KpiTile(
            label: posV2Text(strings, 'kpi_transactions'),
            value: '${data.transactionCount}',
            icon: Icons.receipt_long_outlined,
            tint: colors.info,
          ),
          KpiTile(
            label: posV2Text(strings, 'kpi_average_sale'),
            value: Formatters.money(data.averageSale),
            icon: Icons.calculate_outlined,
            tint: colors.warning,
          ),
        ];
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: <Widget>[
            for (final tile in tiles) SizedBox(width: tileWidth, child: tile),
          ],
        );
      },
    );
  }

  Widget _hourCard(AppStrings strings, AppColors colors, DailySummaryData data) {
    final theme = Theme.of(context);
    final entries = data.hourlyTakings.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final Widget chart;
    if (entries.isEmpty) {
      chart = Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: Text(
          posV2Text(strings, 'hour_chart_empty'),
          textAlign: TextAlign.center,
          style: TextStyle(color: colors.muted),
        ),
      );
    } else {
      final compact = entries.length > 8;
      chart = AppBarChart(
        color: colors.accent,
        height: 180,
        bars: <ChartBar>[
          for (final entry in entries)
            ChartBar(
              label: compact ? '${entry.key}' : '${entry.key}:00',
              value: entry.value,
            ),
        ],
      );
    }
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            posV2Text(strings, 'takings_by_hour'),
            style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: AppSpacing.sm),
          chart,
        ],
      ),
    );
  }

  Widget _methodRow(String label, double amount, double base, Color color, AppColors colors) {
    final ratio = base > 0 ? (amount / base).clamp(0.0, 1.0).toDouble() : 0.0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
              Text(Formatters.money(amount), style: const TextStyle(fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 8,
              backgroundColor: colors.border,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${(ratio * 100).toStringAsFixed(0)}%',
            style: TextStyle(fontSize: 11, color: colors.muted),
          ),
        ],
      ),
    );
  }

  Widget _paymentsCard(AppStrings strings, AppColors colors, DailySummaryData data) {
    final theme = Theme.of(context);
    final base = data.takings > 0 ? data.takings : data.grossSales;
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            posV2Text(strings, 'cash_vs_card'),
            style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: AppSpacing.xs),
          _methodRow(strings.t('pos_pay_cash'), data.cashTotal, base, colors.success, colors),
          _methodRow(strings.t('pos_pay_card'), data.cardTotal, base, colors.info, colors),
          if (data.creditTotal > 0)
            _methodRow(strings.t('pos_pay_credit'), data.creditTotal, base, colors.warning, colors),
          const Divider(height: 24),
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: colors.accentSurface,
              borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
            ),
            child: Row(
              children: <Widget>[
                Icon(Icons.account_balance_wallet_outlined, color: colors.accent),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        posV2Text(strings, 'expected_cash_drawer'),
                        style: TextStyle(color: colors.muted, fontWeight: FontWeight.w600),
                      ),
                      Text(
                        Formatters.money(data.expectedCash),
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: colors.accent,
                        ),
                      ),
                      if (data.debtCollected > 0)
                        Text(
                          '${posV2Text(strings, 'debt_collected_cash')}: ${Formatters.money(data.debtCollected)}',
                          style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _topProductsCard(AppStrings strings, AppColors colors, DailySummaryData data) {
    final theme = Theme.of(context);
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            posV2Text(strings, 'top_products_title'),
            style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (data.topProducts.isEmpty)
            Text(posV2Text(strings, 'top_products_empty'), style: TextStyle(color: colors.muted))
          else
            for (var i = 0; i < data.topProducts.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 26,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: i == 0 ? colors.accentSurface : colors.surface,
                        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                      ),
                      child: Text(
                        '${i + 1}',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: i == 0 ? colors.accent : colors.muted,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        data.topProducts[i].name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        Text(
                          Formatters.money(data.topProducts[i].revenue),
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          '× ${_qty(data.topProducts[i].quantity)}',
                          style: TextStyle(fontSize: 11, color: colors.muted),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  String _qty(double value) {
    if (value == value.roundToDouble()) return value.toStringAsFixed(0);
    return value.toStringAsFixed(2);
  }

  Widget _recentCard(AppStrings strings, AppColors colors, DailySummaryData data) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: Text(
            posV2Text(strings, 'recent_transactions'),
            style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        if (data.sales.isEmpty)
          SurfaceCard(
            child: Text(
              posV2Text(strings, 'no_sales_day'),
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.muted),
            ),
          )
        else
          for (final sale in data.sales)
            SurfaceCard(
              margin: const EdgeInsets.only(bottom: AppSpacing.sm),
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          sale.invoiceNumber,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          '${Formatters.dateTime(sale.saleDate)} • ${sale.paymentMethodLabel}',
                          style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      Text(
                        Formatters.money(sale.totalAmount),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 30),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () => _reprint(sale),
                        child: Text(posV2Text(strings, 'reprint')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
      ],
    );
  }

  Widget _buildBody(AppStrings strings, AppColors colors, DailySummaryData data) {
    return ListView(
      padding: AppSpacing.pagePadding,
      children: <Widget>[
        _daySwitcher(strings, colors),
        const SizedBox(height: AppSpacing.md),
        _kpiWrap(strings, colors, data),
        const SizedBox(height: AppSpacing.md),
        _hourCard(strings, colors, data),
        const SizedBox(height: AppSpacing.md),
        _paymentsCard(strings, colors, data),
        const SizedBox(height: AppSpacing.md),
        _topProductsCard(strings, colors, data),
        const SizedBox(height: AppSpacing.md),
        _recentCard(strings, colors, data),
        const SizedBox(height: AppSpacing.xxl),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final data = _data;
    Widget body;
    if (_loading) {
      body = Center(child: Text(strings.t('loading')));
    } else if (_error != null) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Text(_error!, textAlign: TextAlign.center),
        ),
      );
    } else if (data == null) {
      body = const SizedBox.shrink();
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: _buildBody(strings, colors, data),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(posV2Text(strings, 'daily_summary_title')),
        actions: <Widget>[
          IconButton(
            tooltip: strings.t('refresh'),
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: body,
    );
  }
}
