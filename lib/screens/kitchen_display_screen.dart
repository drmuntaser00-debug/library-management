import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/repositories/order_repository.dart';
import '../data/repositories/restaurant_table_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/activity_ui_strings.dart';
import '../l10n/erp_strings.dart';
import '../l10n/saas_strings.dart';
import '../models/models.dart';
import '../services/notifications/local_notification_service.dart';
import '../services/security/permissions.dart';
import '../state/auth_state.dart';
import '../state/branch_state.dart';
import '../state/live_refresh.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/empty_state.dart';
import '../widgets/loading_state.dart';

/// شاشة المطبخ (KDS): طلبات جديدة/تحضير/جاهز مع مؤقت زمني ملوّن،
/// تنبيه صوتي للطلبات الجديدة، فلترة بالفرع وتحديث لحظي.
class KitchenDisplayScreen extends StatefulWidget {
  const KitchenDisplayScreen({super.key});

  @override
  State<KitchenDisplayScreen> createState() => _KitchenDisplayScreenState();
}

class _KitchenDisplayScreenState extends State<KitchenDisplayScreen>
    with LiveRefresh<KitchenDisplayScreen> {
  static const List<String> _statuses = <String>['new', 'preparing', 'ready'];
  static const int _pollSeconds = 4;

  bool _loading = true;
  bool _busy = false;
  bool _soundEnabled = true;
  List<Sale> _orders = <Sale>[];
  Map<int, List<SaleItem>> _items = <int, List<SaleItem>>{};
  Map<int, String> _tableNames = <int, String>{};
  int? _branchFilter;

  /// محطة التحضير المعروضة (null = كل المحطات).
  String? _station;
  bool _initialLoadDone = false;
  Set<int> _knownIds = <int>{};
  Timer? _pollTimer;
  Timer? _tickTimer;

  @override
  void initState() {
    super.initState();
    _branchFilter = context.read<BranchState>().currentBranchId;
    startLiveRefresh();
    _load();
    _pollTimer = Timer.periodic(
      const Duration(seconds: _pollSeconds),
      (_) => _load(silent: true),
    );
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _orders.isNotEmpty) setState(() {});
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _tickTimer?.cancel();
    stopLiveRefresh();
    super.dispose();
  }

  @override
  void onLiveDataChanged() => _load(silent: true);

  Future<void> _load({bool silent = false}) async {
    if (!mounted) return;
    if (!silent) setState(() => _loading = true);
    try {
      final orderRepo = context.read<OrderRepository>();
      final orders = await orderRepo.listOrders(
        branchId: _branchFilter,
        activeOnly: true,
        limit: 100,
      );
      final items = <int, List<SaleItem>>{};
      for (final order in orders) {
        final id = order.id;
        if (id == null) continue;
        items[id] = await orderRepo.itemsForOrder(id);
      }
      final tables = await context.read<RestaurantTableRepository>().list(branchId: _branchFilter);
      final names = <int, String>{
        for (final table in tables)
          if (table.id != null) table.id!: table.displayName,
      };
      final currentIds = <int>{for (final o in orders) if (o.id != null) o.id!};
      if (_initialLoadDone && _soundEnabled) {
        final fresh = orders.where((o) => o.id != null && !_knownIds.contains(o.id)).toList();
        for (final order in fresh) {
          final place = order.tableId == null
              ? saasText(context.s, 'kitchen_no_table')
              : (names[order.tableId] != null
                  ? saasFormat(context.s, 'kitchen_table', <String, Object>{'table': names[order.tableId]!})
                  : saasText(context.s, 'kitchen_no_table'));
          HapticFeedback.mediumImpact();
          SystemSound.play(SystemSoundType.alert);
          LocalNotificationService.instance.showNewOrder(
            title: erpText(context.s, 'kitchen_new_order'),
            body: erpFormat(context.s, 'kitchen_new_order_body', <String, Object>{
              'invoice': order.invoiceNumber,
              'place': place,
            }),
          );
        }
      }
      _initialLoadDone = true;
      _knownIds = currentIds;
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

  int _elapsedMinutes(Sale order) => DateTime.now().difference(order.saleDate).inMinutes;

  Color _urgencyColor(AppColors colors, int minutes) {
    if (minutes < 5) return colors.success;
    if (minutes <= 10) return colors.warning;
    return colors.danger;
  }

  Color _urgencySurface(AppColors colors, int minutes) {
    if (minutes < 5) return colors.successSurface;
    if (minutes <= 10) return colors.warningSurface;
    return colors.dangerSurface;
  }

  String _elapsedLabel(AppStrings strings, int minutes) {
    if (minutes < 60) {
      return erpFormat(strings, 'kitchen_elapsed', <String, Object>{'min': minutes});
    }
    final h = minutes ~/ 60;
    final m = (minutes % 60).toString().padLeft(2, '0');
    return '$h:$m';
  }

  Widget _orderCard(AppStrings strings, AppColors colors, Sale order, bool showPrices) {
    final id = order.id ?? 0;
    final allItems = _items[id] ?? <SaleItem>[];
    final items = _station == null ? allItems : allItems.where((i) => (i.kitchenStation ?? '') == _station).toList();
    final typeColor = switch (order.orderType) {
      'delivery' => colors.accent,
      'takeaway' => colors.warning,
      _ => colors.info,
    };
    final tableName = order.tableId == null ? null : _tableNames[order.tableId];
    final place = tableName != null
        ? saasFormat(strings, 'kitchen_table', <String, Object>{'table': tableName})
        : saasText(strings, 'kitchen_no_table');
    final minutes = _elapsedMinutes(order);
    final urgency = _urgencyColor(colors, minutes);
    final surface = _urgencySurface(colors, minutes);
    final statusColor = _statusColor(colors, order.orderStatus);

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(color: urgency.withValues(alpha: 0.55), width: 2),
        boxShadow: <BoxShadow>[
          BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '#${order.invoiceNumber}',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(Icons.timer_outlined, size: 16, color: urgency),
                    const SizedBox(width: 4),
                    Text(
                      _elapsedLabel(strings, minutes),
                      style: TextStyle(fontWeight: FontWeight.w800, color: urgency, fontSize: 14),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(place, style: TextStyle(color: colors.muted, fontSize: 13, fontWeight: FontWeight.w600)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _statusLabel(strings, order.orderStatus),
                  style: TextStyle(color: statusColor, fontWeight: FontWeight.w700, fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Wrap(
            spacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: typeColor.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(8)),
                child: Text(
                  activityUiText(strings, 'kds_type_${order.orderType}'),
                  style: TextStyle(color: typeColor, fontWeight: FontWeight.w800, fontSize: 12),
                ),
              ),
              if ((order.customerName ?? '').isNotEmpty) Text(order.customerName!, style: TextStyle(color: colors.muted, fontSize: 12)),
              Text(Formatters.dateTime(order.saleDate), style: TextStyle(color: colors.muted, fontSize: 12)),
            ],
          ),
          const Divider(height: AppSpacing.lg),
          for (final item in items)
            InkWell(
              // ضغطة على الصنف: المحطة خلّصته (لما كل الأصناف تجهز الطلب كله بيبقى جاهز).
              onTap: (_busy || item.id == null || item.kitchenStatus == null)
                  ? null
                  : () => _toggleItem(item),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (item.kitchenStatus != null)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 6, top: 2),
                        child: Icon(
                          item.kitchenStatus == 'ready' ? Icons.check_circle : Icons.radio_button_unchecked,
                          size: 20,
                          color: item.kitchenStatus == 'ready' ? colors.success : colors.muted,
                        ),
                      ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            item.productName,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              decoration: item.kitchenStatus == 'ready' ? TextDecoration.lineThrough : null,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          if ((item.note ?? '').isNotEmpty)
                            Text(item.note!, style: TextStyle(color: colors.warning, fontWeight: FontWeight.w700, fontSize: 14)),
                          if (_station == null && (item.kitchenStation ?? '').isNotEmpty)
                            Text(item.kitchenStation!, style: TextStyle(color: colors.muted, fontSize: 12)),
                        ],
                      ),
                    ),
                    Text(
                      '× ${item.quantity.toStringAsFixed(0)}',
                      style: TextStyle(fontWeight: FontWeight.w900, color: statusColor, fontSize: 16),
                    ),
                  ],
                ),
              ),
            ),
          if (order.orderType == 'delivery' && ((order.deliveryAddress ?? '').isNotEmpty || (order.deliveryPhone ?? '').isNotEmpty))
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                <String>[if ((order.deliveryPhone ?? '').isNotEmpty) order.deliveryPhone!, if ((order.deliveryAddress ?? '').isNotEmpty) order.deliveryAddress!].join(' · '),
                style: TextStyle(color: colors.muted, fontSize: 12),
              ),
            ),
          if ((order.notes ?? '').trim().isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: AppSpacing.sm),
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: colors.warningSurface,
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(Icons.sticky_note_2_outlined, size: 18, color: colors.warning),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      order.notes!,
                      style: TextStyle(color: colors.warning, fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          // تذكرة مطبخ مكتبة المذاكرة: الحساب على تاب الطالب، فمفيش سعر هنا.
          if (showPrices && order.status != 'kitchen_ticket') ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Text(
              Formatters.money(order.totalAmount),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          Row(
            children: <Widget>[
              Expanded(
                child: order.orderStatus == 'new'
                    ? FilledButton.icon(
                        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                        onPressed: _busy ? null : () => _advance(order, 'preparing'),
                        icon: const Icon(Icons.play_arrow),
                        label: Text(saasText(strings, 'kitchen_start_preparing')),
                      )
                    : order.orderStatus == 'preparing'
                        ? FilledButton.icon(
                            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                            onPressed: _busy ? null : () => _advance(order, 'ready'),
                            icon: const Icon(Icons.check),
                            label: Text(saasText(strings, 'kitchen_mark_ready')),
                          )
                        : FilledButton.icon(
                            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                            onPressed: _busy ? null : () => _advance(order, 'served'),
                            icon: const Icon(Icons.room_service_outlined),
                            label: Text(saasText(strings, 'kitchen_mark_served')),
                          ),
              ),
              const SizedBox(width: AppSpacing.sm),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: _busy ? null : () => _advance(order, 'cancelled'),
                icon: const Icon(Icons.close),
                label: Text(saasText(strings, 'kitchen_cancel_order')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _toggleItem(SaleItem item) async {
    setState(() => _busy = true);
    try {
      await context.read<OrderRepository>().setItemKitchenStatus(item.id!, item.kitchenStatus == 'ready' ? 'preparing' : 'ready');
      await _load(silent: true);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// المحطات اللي عليها أصناف دلوقتي.
  List<String> get _stations => <String>{
        for (final list in _items.values)
          for (final i in list)
            if ((i.kitchenStation ?? '').isNotEmpty) i.kitchenStation!,
      }.toList()
        ..sort();

  Widget _column(AppStrings strings, AppColors colors, String status, bool showPrices) {
    final list = _orders.where((o) {
      if (o.orderStatus != status) return false;
      if (_station == null) return true;
      return (_items[o.id ?? 0] ?? const <SaleItem>[]).any((i) => (i.kitchenStation ?? '') == _station);
    }).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Row(
            children: <Widget>[
              Icon(Icons.circle, size: 12, color: _statusColor(colors, status)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _statusLabel(strings, status),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: _statusColor(colors, status).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${list.length}',
                  style: TextStyle(fontWeight: FontWeight.w800, color: _statusColor(colors, status)),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? Center(
                  child: Text(
                    saasText(strings, 'kitchen_empty'),
                    style: TextStyle(color: colors.muted, fontSize: 13),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                  children: <Widget>[
                    for (final order in list) _orderCard(strings, colors, order, showPrices),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _controls(AppStrings strings, AppColors colors) {
    final branchState = context.watch<BranchState>();
    final branches = branchState.branches;
    final values = <int?>[null, ...branches.map((b) => b.id)];
    final selected = values.contains(_branchFilter) ? _branchFilter : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.sm, AppSpacing.sm, AppSpacing.sm, 0),
      child: Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          DropdownButton<int?>(
            value: selected,
            items: <DropdownMenuItem<int?>>[
              DropdownMenuItem<int?>(
                value: null,
                child: Text(erpText(strings, 'kitchen_all_branches')),
              ),
              for (final b in branches)
                DropdownMenuItem<int?>(value: b.id, child: Text(b.name)),
            ],
            onChanged: (value) {
              setState(() => _branchFilter = value);
              _load();
            },
          ),
          if (_stations.isNotEmpty)
            DropdownButton<String?>(
              value: _stations.contains(_station) ? _station : null,
              hint: Text(activityUiText(strings, 'kds_all_stations')),
              items: <DropdownMenuItem<String?>>[
                DropdownMenuItem<String?>(value: null, child: Text(activityUiText(strings, 'kds_all_stations'))),
                for (final st in _stations) DropdownMenuItem<String?>(value: st, child: Text(st)),
              ],
              onChanged: (v) => setState(() => _station = v),
            ),
          FilterChip(
            avatar: Icon(
              _soundEnabled ? Icons.volume_up_outlined : Icons.volume_off_outlined,
              size: 18,
              color: _soundEnabled ? colors.success : colors.muted,
            ),
            label: Text(
              _soundEnabled
                  ? erpText(strings, 'kitchen_sound_on')
                  : erpText(strings, 'kitchen_sound_off'),
            ),
            selected: _soundEnabled,
            onSelected: (value) => setState(() => _soundEnabled = value),
          ),
          OutlinedButton.icon(
            onPressed: () => _load(),
            icon: const Icon(Icons.refresh, size: 18),
            label: Text(saasText(strings, 'kitchen_refresh')),
          ),
          Text(
            erpFormat(strings, 'kitchen_auto_refresh', <String, Object>{'sec': _pollSeconds}),
            style: TextStyle(color: colors.muted, fontSize: 12),
          ),
          Text(activityUiText(strings, 'kds_tap_item_hint'), style: TextStyle(color: colors.muted, fontSize: 12)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final user = context.watch<AuthState>().currentUser;
    final showPrices = can(user, AppPermission.viewPrices);
    if (_loading) return LoadingState(message: strings.t('loading'));
    final content = _orders.isEmpty
        ? Expanded(
            child: EmptyState(
              icon: Icons.soup_kitchen_outlined,
              title: saasText(strings, 'kitchen_empty'),
              actionLabel: saasText(strings, 'kitchen_refresh'),
              actionIcon: Icons.refresh,
              onAction: _load,
            ),
          )
        : Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 820;
                if (wide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      for (var i = 0; i < _statuses.length; i++) ...<Widget>[
                        if (i > 0) const VerticalDivider(width: 1),
                        Expanded(child: _column(strings, colors, _statuses[i], showPrices)),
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
                            for (final status in _statuses) _column(strings, colors, status, showPrices),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          );
    return Column(
      children: <Widget>[
        _controls(strings, colors),
        if (!showPrices)
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.xs, AppSpacing.md, 0),
            child: Row(
              children: <Widget>[
                Icon(Icons.visibility_off_outlined, size: 14, color: colors.muted),
                const SizedBox(width: 4),
                Text(erpText(strings, 'kitchen_no_prices'), style: TextStyle(color: colors.muted, fontSize: 12)),
              ],
            ),
          ),
        content,
      ],
    );
  }
}
