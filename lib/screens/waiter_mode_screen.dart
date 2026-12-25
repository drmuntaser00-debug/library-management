import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/order_repository.dart';
import '../data/repositories/product_repository.dart';
import '../data/repositories/restaurant_table_repository.dart';
import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/analytics/money_math.dart';
import '../state/branch_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snackbar.dart';
import '../l10n/ui_strings.dart';

/// وضع الويتر: شبكة طاولات، لكل طاولة طلباتها النشطة، وإضافة طلب جديد
/// من موبايل الويتر على نفس الشبكة المحلية (بدون إنترنت).
class WaiterModeScreen extends StatefulWidget {
  const WaiterModeScreen({super.key});

  @override
  State<WaiterModeScreen> createState() => _WaiterModeScreenState();
}

class _WaiterModeScreenState extends State<WaiterModeScreen> {
  List<RestaurantTable> _tables = <RestaurantTable>[];
  Map<int, int> _activeByTable = <int, int>{};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final branchId = context.read<BranchState>().currentBranchId;
      final tables = await context.read<RestaurantTableRepository>().list(branchId: branchId);
      final orders = await context.read<OrderRepository>().listOrders(branchId: branchId, activeOnly: true);
      final counts = <int, int>{};
      for (final order in orders) {
        final tableId = order.tableId;
        if (tableId == null) continue;
        counts[tableId] = (counts[tableId] ?? 0) + 1;
      }
      if (!mounted) return;
      setState(() {
        _tables = tables;
        _activeByTable = counts;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openTable(RestaurantTable table) async {
    final products = await context.read<ProductRepository>().list(
          branchId: context.read<BranchState>().currentBranchId,
        );
    if (!mounted) return;
    final cart = <int, double>{};
    var query = '';
    final submitted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final filtered = query.trim().isEmpty
              ? products
              : products
                  .where((p) => p.name.toLowerCase().contains(query.trim().toLowerCase()))
                  .toList();
          final byId = <int, Product>{
            for (final p in products)
              if (p.id != null) p.id!: p,
          };
          var total = 0.0;
          cart.forEach((id, qty) {
            final product = byId[id];
            if (product != null) total += product.sellPrice * qty;
          });
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(sheetContext).viewInsets.bottom),
              child: SizedBox(
                height: MediaQuery.of(sheetContext).size.height * 0.8,
                child: Column(
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              tr('waiter_order_for', <String, Object>{'table': table.displayName}),
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                            ),
                          ),
                          Text(Formatters.money(round2(total)), style: const TextStyle(fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                      child: TextField(
                        onChanged: (value) => setSheetState(() => query = value),
                        decoration: InputDecoration(
                          hintText: tr('waiter_search'),
                          prefixIcon: Icon(Icons.search),
                          isDense: true,
                        ),
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final product = filtered[index];
                          final id = product.id;
                          final qty = id == null ? 0.0 : (cart[id] ?? 0);
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(product.name),
                            subtitle: Text(Formatters.money(product.sellPrice)),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                IconButton(
                                  icon: const Icon(Icons.remove_circle_outline),
                                  onPressed: id == null
                                      ? null
                                      : () => setSheetState(() {
                                            final next = (cart[id] ?? 0) - 1;
                                            if (next <= 0) {
                                              cart.remove(id);
                                            } else {
                                              cart[id] = next;
                                            }
                                          }),
                                ),
                                Text(qty.toStringAsFixed(0), style: const TextStyle(fontWeight: FontWeight.w700)),
                                IconButton(
                                  icon: const Icon(Icons.add_circle_outline),
                                  onPressed: id == null || qty >= product.stock
                                      ? null
                                      : () => setSheetState(() => cart[id] = qty + 1),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.pop(sheetContext, false),
                              child: Text(tr('cancel')),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: cart.isEmpty ? null : () => Navigator.pop(sheetContext, true),
                              icon: const Icon(Icons.send),
                              label: Text(tr('waiter_send_kitchen')),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    if (submitted != true || cart.isEmpty || !mounted) return;
    try {
      final order = await context.read<OrderRepository>().createCustomerOrder(
            tableId: table.id,
            branchId: table.branchId,
            items: <OrderItemInput>[
              for (final entry in cart.entries)
                OrderItemInput(productId: entry.key, quantity: entry.value),
            ],
            orderType: 'dine_in',
          );
      if (!mounted) return;
      showAppSnackBar(
        context,
        tr('waiter_sent', <String, Object>{'n': order.invoiceNumber}),
        type: AppSnackType.success,
      );
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('waiter_title')),
        actions: <Widget>[
          IconButton(
            tooltip: strings.t('close'),
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : GridView.builder(
              padding: const EdgeInsets.all(AppSpacing.md),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 190,
                childAspectRatio: 1.15,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
              ),
              itemCount: _tables.length,
              itemBuilder: (context, index) {
                final table = _tables[index];
                final active = table.id == null ? 0 : (_activeByTable[table.id] ?? 0);
                return AppCard(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  onTap: () => _openTable(table),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Icon(
                        active > 0 ? Icons.table_restaurant : Icons.table_restaurant_outlined,
                        size: 30,
                        color: active > 0 ? colors.warning : colors.success,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        table.displayName,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                      ),
                      Text(
                        active > 0 ? tr('waiter_active', <String, Object>{'n': active}) : tr('waiter_free'),
                        style: TextStyle(color: active > 0 ? colors.warning : colors.muted, fontSize: 12),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
