import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/order_repository.dart';
import '../data/repositories/restaurant_table_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/lan_strings.dart';
import '../models/models.dart';
import '../state/branch_state.dart';
import '../state/live_refresh.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import '../widgets/app_card.dart';
import '../widgets/app_page.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/empty_state.dart';
import '../widgets/loading_state.dart';
import '../widgets/primary_button.dart';
import '../widgets/status_badge.dart';

/// الطلبات الواردة من منيو الشبكة المحلية — تحديث تلقائي كل 3 ثوانٍ + لحظي.
class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> with LiveRefresh<OrdersScreen> {
  Timer? _timer;
  bool _loading = true;
  bool _fetching = false;
  List<Sale> _orders = <Sale>[];
  Map<int, RestaurantTable> _tables = <int, RestaurantTable>{};

  @override
  void initState() {
    super.initState();
    startLiveRefresh();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    stopLiveRefresh();
    super.dispose();
  }

  @override
  void onLiveDataChanged() => _load(silent: true);

  Future<void> _load({bool silent = false}) async {
    if (_fetching) return;
    _fetching = true;
    try {
      final branchId = context.read<BranchState>().currentBranchId;
      final orderRepo = context.read<OrderRepository>();
      final tableRepo = context.read<RestaurantTableRepository>();
      final orders = await orderRepo.listOrders(branchId: branchId, activeOnly: true);
      final tables = await tableRepo.list(includeDeleted: false);
      if (!mounted) return;
      setState(() {
        _orders = orders;
        _tables = <int, RestaurantTable>{
          for (final table in tables)
            if (table.id != null) table.id!: table,
        };
        _loading = false;
      });
    } catch (_) {
      if (!silent && mounted) setState(() => _loading = false);
    } finally {
      _fetching = false;
    }
  }

  String _nextStatus(String current) {
    switch (current) {
      case 'new':
        return 'preparing';
      case 'preparing':
        return 'ready';
      case 'ready':
        return 'served';
      default:
        return 'served';
    }
  }

  String _statusLabel(AppStrings strings, String status) {
    switch (status) {
      case 'new':
        return lanText(strings, 'lan_status_new');
      case 'preparing':
        return lanText(strings, 'lan_status_preparing');
      case 'ready':
        return lanText(strings, 'lan_status_ready');
      case 'served':
        return lanText(strings, 'lan_status_served');
      case 'cancelled':
        return lanText(strings, 'lan_status_cancelled');
      default:
        return status;
    }
  }

  Color _statusColor(String status, AppColors colors) {
    switch (status) {
      case 'new':
        return colors.info;
      case 'preparing':
        return colors.warning;
      case 'ready':
        return colors.success;
      case 'served':
        return colors.muted;
      case 'cancelled':
        return colors.danger;
      default:
        return colors.muted;
    }
  }

  Future<void> _setStatus(Sale order, String status) async {
    if (order.id == null) return;
    try {
      await context.read<OrderRepository>().updateOrderStatus(order.id!, status);
      if (!mounted) return;
      await _load(silent: true);
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    return AppPage(
      title: lanText(strings, 'lan_orders_title'),
      actions: <Widget>[
        IconButton(
          tooltip: strings.t('refresh'),
          icon: const Icon(Icons.refresh),
          onPressed: () => _load(),
        ),
      ],
      body: _loading
          ? LoadingState(message: strings.t('loading'))
          : _orders.isEmpty
              ? EmptyState(
                  icon: Icons.receipt_long_outlined,
                  title: lanText(strings, 'lan_orders_empty'),
                  message: lanText(strings, 'lan_desc'),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    itemCount: _orders.length,
                    itemBuilder: (context, index) {
                      final order = _orders[index];
                      final table = order.tableId == null ? null : _tables[order.tableId];
                      final next = _nextStatus(order.orderStatus);
                      return AppCard(
                        margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: Text(order.invoiceNumber, style: const TextStyle(fontWeight: FontWeight.w700)),
                                ),
                                StatusBadge(
                                  label: _statusLabel(strings, order.orderStatus),
                                  color: _statusColor(order.orderStatus, colors),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              <String>[
                                if (table != null) '${lanText(strings, 'lan_order_table')}: ${table.displayName}',
                                if ((order.customerName ?? '').isNotEmpty) order.customerName!,
                                Formatters.dateTime(order.saleDate),
                              ].join(' • '),
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.muted),
                            ),
                            if ((order.notes ?? '').isNotEmpty) ...<Widget>[
                              const SizedBox(height: 4),
                              Text(order.notes!, style: const TextStyle(fontStyle: FontStyle.italic)),
                            ],
                            const SizedBox(height: 8),
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: Text(
                                    '${lanText(strings, 'lan_order_total')}: ${Formatters.money(order.totalAmount)}',
                                    style: const TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                ),
                                if (order.orderStatus != 'served' && order.orderStatus != 'cancelled') ...<Widget>[
                                  TextButton(
                                    onPressed: () => _setStatus(order, 'cancelled'),
                                    child: Text(lanText(strings, 'lan_status_cancelled')),
                                  ),
                                  const SizedBox(width: 4),
                                  AppPrimaryButton(
                                    label: _statusLabel(strings, next),
                                    icon: Icons.arrow_back_ios_new,
                                    onPressed: () => _setStatus(order, next),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}
