import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/repositories/product_repository.dart';
import '../../data/repositories/sales_repository.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/extras_v5_strings.dart';
import '../../models/models.dart';
import '../../state/branch_state.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../utils/formatters.dart';

/// شاشة عرض للتلفزيون (digital signage) تعرض مبيعات اليوم لحظياً وتتحدث تلقائياً.
class TvDashboardScreen extends StatefulWidget {
  const TvDashboardScreen({super.key});

  @override
  State<TvDashboardScreen> createState() => _TvDashboardScreenState();
}

class _TvDashboardScreenState extends State<TvDashboardScreen> {
  static const Duration _refreshEvery = Duration(seconds: 30);

  Timer? _timer;
  bool _loading = true;
  double _todayTotal = 0;
  int _todayInvoices = 0;
  double _monthTotal = 0;
  DateTime _updatedAt = DateTime.now();
  List<Sale> _latest = <Sale>[];
  List<Product> _lowStock = <Product>[];
  List<MapEntry<String, double>> _topProducts = <MapEntry<String, double>>[];

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(_refreshEvery, (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!mounted) return;
    if (!silent) setState(() => _loading = true);
    try {
      final branchId = context.read<BranchState>().currentBranchId;
      final salesRepo = context.read<SalesRepository>();
      final productRepo = context.read<ProductRepository>();
      final now = DateTime.now();
      final startOfDay = DateTime(now.year, now.month, now.day);
      final startOfMonth = DateTime(now.year, now.month, 1);
      final today = await salesRepo.listSales(from: startOfDay, branchId: branchId, completedOnly: true);
      final month = await salesRepo.listSales(from: startOfMonth, branchId: branchId, completedOnly: true);
      final items = await salesRepo.listAllItems(from: startOfDay, branchId: branchId, completedOnly: true);
      final products = await productRepo.list(branchId: branchId);
      var todayTotal = 0.0;
      for (final sale in today) {
        todayTotal += sale.totalAmount;
      }
      var monthTotal = 0.0;
      for (final sale in month) {
        monthTotal += sale.totalAmount;
      }
      final totals = <String, double>{};
      for (final item in items) {
        totals[item.productName] = (totals[item.productName] ?? 0) + item.quantity;
      }
      final top = totals.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      final low = products.where((p) => p.stock <= p.minStock).toList()
        ..sort((a, b) => a.stock.compareTo(b.stock));
      if (!mounted) return;
      setState(() {
        _todayTotal = todayTotal;
        _todayInvoices = today.length;
        _monthTotal = monthTotal;
        _latest = today.take(6).toList();
        _lowStock = low.take(6).toList();
        _topProducts = top.take(6).toList();
        _updatedAt = DateTime.now();
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _bigStat(BuildContext context, String label, String value) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: scheme.onPrimary.withOpacity(0.12),
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              label,
              style: TextStyle(color: scheme.onPrimary.withOpacity(0.8), fontSize: 16),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.sm),
            FittedBox(
              child: Text(
                value,
                style: TextStyle(color: scheme.onPrimary, fontSize: 40, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final scheme = Theme.of(context).colorScheme;
    final colors = AppColors.of(context);
    return Scaffold(
      backgroundColor: scheme.primary,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: scheme.onPrimary,
        title: Text(v5Text(strings, 'x5_tv_title')),
        actions: <Widget>[
          IconButton(
            tooltip: strings.t('refresh'),
            icon: const Icon(Icons.refresh),
            onPressed: _load,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      _bigStat(context, v5Text(strings, 'x5_tv_today_sales'), Formatters.money(_todayTotal)),
                      const SizedBox(width: AppSpacing.lg),
                      _bigStat(context, v5Text(strings, 'x5_tv_today_invoices'), '$_todayInvoices'),
                      const SizedBox(width: AppSpacing.lg),
                      _bigStat(context, v5Text(strings, 'x5_tv_month_sales'), Formatters.money(_monthTotal)),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Expanded(
                          child: _panel(
                            context,
                            title: v5Text(strings, 'x5_tv_top_products'),
                            child: _topProducts.isEmpty
                                ? Text(v5Text(strings, 'x5_tv_no_data'), style: TextStyle(color: scheme.onPrimary))
                                : Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: <Widget>[
                                      for (final entry in _topProducts)
                                        Padding(
                                          padding: const EdgeInsets.symmetric(vertical: 6),
                                          child: Row(
                                            children: <Widget>[
                                              Expanded(
                                                child: Text(
                                                  entry.key,
                                                  style: TextStyle(color: scheme.onPrimary, fontSize: 18),
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                              Text(
                                                entry.value.toStringAsFixed(0),
                                                style: TextStyle(
                                                  color: scheme.onPrimary,
                                                  fontSize: 18,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                    ],
                                  ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.lg),
                        Expanded(
                          child: _panel(
                            context,
                            title: v5Text(strings, 'x5_tv_latest'),
                            child: _latest.isEmpty
                                ? Text(v5Text(strings, 'x5_tv_no_data'), style: TextStyle(color: scheme.onPrimary))
                                : Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: <Widget>[
                                      for (final sale in _latest)
                                        Padding(
                                          padding: const EdgeInsets.symmetric(vertical: 6),
                                          child: Row(
                                            children: <Widget>[
                                              Expanded(
                                                child: Text(
                                                  sale.invoiceNumber,
                                                  style: TextStyle(color: scheme.onPrimary, fontSize: 18),
                                                ),
                                              ),
                                              Text(
                                                Formatters.money(sale.totalAmount),
                                                style: TextStyle(
                                                  color: scheme.onPrimary,
                                                  fontSize: 18,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                    ],
                                  ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.lg),
                        Expanded(
                          child: _panel(
                            context,
                            title: v5Text(strings, 'x5_tv_low_stock'),
                            child: _lowStock.isEmpty
                                ? Text(
                                    strings.t('stock_status_ok'),
                                    style: TextStyle(color: scheme.onPrimary),
                                  )
                                : Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: <Widget>[
                                      for (final product in _lowStock)
                                        Padding(
                                          padding: const EdgeInsets.symmetric(vertical: 6),
                                          child: Row(
                                            children: <Widget>[
                                              Expanded(
                                                child: Text(
                                                  product.name,
                                                  style: TextStyle(color: scheme.onPrimary, fontSize: 18),
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                              Text(
                                                product.stock.toStringAsFixed(0),
                                                style: TextStyle(
                                                  color: colors.warning,
                                                  fontSize: 18,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                    ],
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(
                        v5Fmt(strings, 'x5_tv_updated_at', <String, String>{
                          'time': Formatters.dateTime(_updatedAt),
                        }),
                        style: TextStyle(color: scheme.onPrimary.withOpacity(0.75)),
                      ),
                      Text(
                        v5Fmt(strings, 'x5_tv_refresh', <String, String>{'sec': '${_refreshEvery.inSeconds}'}),
                        style: TextStyle(color: scheme.onPrimary.withOpacity(0.75)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
    );
  }

  Widget _panel(BuildContext context, {required String title, required Widget child}) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: scheme.onPrimary.withOpacity(0.08),
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            title,
            style: TextStyle(color: scheme.onPrimary, fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const Divider(color: Colors.white24),
          Expanded(child: SingleChildScrollView(child: child)),
        ],
      ),
    );
  }
}
