import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/order_repository.dart';
import '../data/repositories/restaurant_table_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/saas_strings.dart';
import '../models/models.dart';
import '../state/branch_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/empty_state.dart';
import '../widgets/loading_state.dart';

/// شاشة المطبخ (KDS): الطلبات النشطة مقسمة جديد/تحضير/جاهز مع أزرار تقدم الحالة.
class KitchenDisplayScreen extends StatefulWidget {
  const KitchenDisplayScreen({super.key});

  @override
  State<KitchenDisplayScreen> createState() => _KitchenDisplayScreenState();
}

class _KitchenDisplayScreenState extends State<KitchenDisplayScreen> {
  static const List<String> _statuses = <String>['new', 'preparing', 'ready'];

  bool _loading = true;
  bool _busy = false;
  List<Sale> _orders = <Sale>[];
  Map<int, List<SaleItem>> _items = <int, List<SaleItem>>{};
  Map<int, String> _tableNames = <int, String>{};
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _load(silent: true));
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
      final orderRepo = context.read<OrderRepository>();
      final orders = await orderRepo.listOrders(branchId: branchId, activeOnly: true, limit: 100);
      final items = <int, List<SaleItem>>{};
      for (final order in orders) {
        final id = order.id;
        if (id == null) continue;
        items[id] = await orderRepo.itemsForOrder(id);
      }
      final tables = await context.read<RestaurantTableRepository>().list(branchId: branchId);
      final names = <int, String>{};
      for (final table in tables) {
        if (table.id != null) names[table.id!] = table.displayName;
      }
      if (!mounted) return;
      setState(() {
        _orders = orders;
        _items = items;
        _tableNames = names;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _advance(Sale order, String nextStatus) async {
    final strings = context.s;
    final id = order.id;
    if (id == null || _busy) return;
    if (nextStatus == 'cancelled') {
      final confirmed = await showConfirmDialog(
        context,
        title: saasText(strings, 'kitchen_cancel_order'),
        message: saasText(strings, 'kitchen_cancel_confirm'),
        confirmLabel: strings.t('confirm'),
        cancelLabel: strings.t('cancel'),
        danger: true,
      );
      if (!confirmed || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      await context.read<OrderRepository>().updateOrderStatus(id, nextStatus);
      if (!mounted) return;
      showAppSnackBar(context, saasText(strings, 'kitchen_updated'), type: AppSnackType.success);
      await _load(silent: true);
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _statusLabel(AppStrings strings, String status) {
    switch (status) {
      case 'new':
        return saasText(strings, 'kitchen_col_new');
      case 'preparing':
        return saasText(strings, 'kitchen_col_preparing');
      default:
        return saasText(strings, 'kitchen_col_ready');
    }
  }

  Color _statusColor(AppColors colors, String status) {
    switch (status) {
      case 'new':
        return colors.info;
      case 'preparing':
        return colors.warning;
      default:
        return colors.success;
    }
  }

  Widget _orderCard(AppStrings strings, AppColors colors, Sale order) {
    final id = order.id ?? 0;
    final items = _items[id] ?? <SaleItem>[];
    final tableName = order.tableId == null ? null : _tableNames[order.tableId];
    final place = tableName != null
        ? saasFormat(strings, 'kitchen_table', <String, Object>{'table': tableName})
        : saasText(strings, 'kitchen_no_table');
    final color = _statusColor(colors, order.orderStatus);
    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '#${order.invoiceNumber}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              Text(place, style: TextStyle(color: colors.muted, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            Formatters.dateTime(order.saleDate),
            style: TextStyle(color: colors.muted, fontSize: 11),
          ),
          const Divider(height: AppSpacing.lg),
          for (final item in items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 1),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      item.productName,
                      style: const TextStyle(fontSize: 13),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    '× ${item.quantity.toStringAsFixed(0)}',
                    style: TextStyle(fontWeight: FontWeight.w700, color: color, fontSize: 13),
                  ),
                ],
              ),
            ),
          if ((order.notes ?? '').trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                order.notes!,
                style: TextStyle(color: colors.warning, fontSize: 11.5),
              ),
            ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            Formatters.money(order.totalAmount),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: <Widget>[
              if (order.orderStatus == 'new')
                FilledButton.icon(
                  onPressed: _busy ? null : () => _advance(order, 'preparing'),
                  icon: const Icon(Icons.play_arrow, size: 16),
                  label: Text(saasText(strings, 'kitchen_start_preparing')),
                ),
              if (order.orderStatus == 'preparing')
                FilledButton.icon(
                  onPressed: _busy ? null : () => _advance(order, 'ready'),
                  icon: const Icon(Icons.check, size: 16),
                  label: Text(saasText(strings, 'kitchen_mark_ready')),
                ),
              if (order.orderStatus == 'ready')
                FilledButton.icon(
                  onPressed: _busy ? null : () => _advance(order, 'served'),
                  icon: const Icon(Icons.room_service_outlined, size: 16),
                  label: Text(saasText(strings, 'kitchen_mark_served')),
                ),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _advance(order, 'cancelled'),
                icon: const Icon(Icons.close, size: 16),
                label: Text(saasText(strings, 'kitchen_cancel_order')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _column(AppStrings strings, AppColors colors, String status) {
    final list = _orders.where((o) => o.orderStatus == status).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Row(
            children: <Widget>[
              Icon(Icons.circle, size: 10, color: _statusColor(colors, status)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _statusLabel(strings, status),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              Text('${list.length}', style: TextStyle(color: colors.muted)),
            ],
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? Center(
                  child: Text(
                    saasText(strings, 'kitchen_empty'),
                    style: TextStyle(color: colors.muted, fontSize: 12),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                  children: <Widget>[
                    for (final order in list) _orderCard(strings, colors, order),
                  ],
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    if (_loading) return LoadingState(message: strings.t('loading'));
    if (_orders.isEmpty) {
      return Center(
        child: EmptyState(
          icon: Icons.soup_kitchen_outlined,
          title: saasText(strings, 'kitchen_empty'),
          actionLabel: saasText(strings, 'kitchen_refresh'),
          actionIcon: Icons.refresh,
          onAction: _load,
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 820;
        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (var i = 0; i < _statuses.length; i++) ...<Widget>[
                if (i > 0) const VerticalDivider(width: 1),
                Expanded(child: _column(strings, colors, _statuses[i])),
              ],
            ],
          );
        }
        return DefaultTabController(
          length: _statuses.length,
          child: Column(
            children: <Widget>[
              TabBar(
                tabs: <Widget>[
                  for (final status in _statuses) Tab(text: _statusLabel(strings, status)),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: <Widget>[
                    for (final status in _statuses) _column(strings, colors, status),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
