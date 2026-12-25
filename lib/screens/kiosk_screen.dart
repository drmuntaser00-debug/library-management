import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/order_repository.dart';
import '../data/repositories/product_repository.dart';
import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/analytics/fuzzy_search.dart';
import '../services/analytics/money_math.dart';
import '../state/branch_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snackbar.dart';
import '../l10n/ui_strings.dart';

/// وضع الكشك (الخدمة الذاتية): شاشة كبيرة يختار منها الزبون بنفسه ويرسل طلبه
/// للمطبخ/الكاشير بدون تدخل الموظف. تعمل أوفلاين على نفس الجهاز.
class KioskScreen extends StatefulWidget {
  const KioskScreen({super.key});

  @override
  State<KioskScreen> createState() => _KioskScreenState();
}

class _KioskScreenState extends State<KioskScreen> {
  final TextEditingController _searchController = TextEditingController();
  final Map<int, double> _cart = <int, double>{};
  Map<int, Product> _byId = <int, Product>{};
  List<Product> _products = <Product>[];
  String _category = 'all';
  String _query = '';
  bool _loading = true;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final branchId = context.read<BranchState>().currentBranchId;
      final products = await context.read<ProductRepository>().list(branchId: branchId);
      if (!mounted) return;
      setState(() {
        _products = products.where((p) => p.stock > 0).toList();
        _byId = <int, Product>{
          for (final p in _products)
            if (p.id != null) p.id!: p,
        };
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<String> get _categories {
    final set = <String>{};
    for (final p in _products) {
      final c = p.category?.trim();
      if (c != null && c.isNotEmpty) set.add(c);
    }
    return set.toList()..sort();
  }

  List<Product> get _filtered {
    var list = _products;
    if (_category != 'all') list = list.where((p) => p.category == _category).toList();
    if (_query.trim().isEmpty) return list;
    return filterByFuzzy<Product>(list, _query, (p) => '${p.name} ${p.category ?? ''}', threshold: 40);
  }

  double get _total {
    var sum = 0.0;
    _cart.forEach((id, qty) {
      final product = _byId[id];
      if (product != null) sum += product.sellPrice * qty;
    });
    return round2(sum);
  }

  int get _itemCount => _cart.values.fold<int>(0, (sum, qty) => sum + qty.ceil());

  void _add(Product product) {
    final id = product.id;
    if (id == null) return;
    final current = _cart[id] ?? 0;
    if (current + 1 > product.stock) return;
    setState(() => _cart[id] = current + 1);
  }

  void _remove(Product product) {
    final id = product.id;
    if (id == null) return;
    final current = _cart[id] ?? 0;
    if (current <= 1) {
      setState(() => _cart.remove(id));
    } else {
      setState(() => _cart[id] = current - 1);
    }
  }

  Future<void> _submit() async {
    if (_cart.isEmpty || _sending) return;
    final strings = context.s;
    setState(() => _sending = true);
    try {
      final items = <OrderItemInput>[
        for (final entry in _cart.entries)
          if (entry.value > 0) OrderItemInput(productId: entry.key, quantity: entry.value),
      ];
      final order = await context.read<OrderRepository>().createCustomerOrder(
        items: items,
        orderType: 'takeaway',
        customerName: tr('kiosk_customer'),
      );
      if (!mounted) return;
      setState(() => _cart.clear());
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(tr('kiosk_sent')),
          content: Text(
            tr('kiosk_sent_body', <String, Object>{'n': order.invoiceNumber, 'total': Formatters.money(order.totalAmount)}),
          ),
          actions: <Widget>[
            ElevatedButton(onPressed: () => Navigator.pop(dialogContext), child: Text(strings.t('ok'))),
          ],
        ),
      );
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('kiosk_title')),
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
          : Column(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    children: <Widget>[
                      TextField(
                        controller: _searchController,
                        onChanged: (value) => setState(() => _query = value),
                        decoration: InputDecoration(
                          hintText: strings.t('pos_search'),
                          prefixIcon: const Icon(Icons.search),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: <Widget>[
                            for (final c in <String>['all', ..._categories])
                              Padding(
                                padding: const EdgeInsetsDirectional.only(end: 8),
                                child: ChoiceChip(
                                  label: Text(c == 'all' ? strings.t('all_categories') : c),
                                  selected: _category == c,
                                  onSelected: (_) => setState(() => _category = c),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: GridView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 200,
                      childAspectRatio: 0.92,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                    ),
                    itemCount: _filtered.length,
                    itemBuilder: (context, index) {
                      final product = _filtered[index];
                      final qty = product.id == null ? 0.0 : (_cart[product.id!] ?? 0);
                      return AppCard(
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        onTap: () => _add(product),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: <Widget>[
                            Expanded(
                              child: Center(
                                child: Text(
                                  product.name,
                                  textAlign: TextAlign.center,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                                ),
                              ),
                            ),
                            Text(
                              Formatters.money(product.sellPrice),
                              style: TextStyle(color: colors.success, fontWeight: FontWeight.w800, fontSize: 16),
                            ),
                            if (qty > 0)
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: <Widget>[
                                  IconButton(
                                    icon: const Icon(Icons.remove_circle_outline),
                                    onPressed: () => _remove(product),
                                  ),
                                  Text(qty.toStringAsFixed(0), style: const TextStyle(fontWeight: FontWeight.w800)),
                                  IconButton(
                                    icon: const Icon(Icons.add_circle_outline),
                                    onPressed: () => _add(product),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                SafeArea(
                  child: Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: colors.card,
                      border: Border(top: BorderSide(color: colors.border)),
                    ),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            tr('kiosk_summary', <String, Object>{'count': _itemCount, 'total': Formatters.money(_total)}),
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                          ),
                        ),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(minimumSize: const Size(150, 52)),
                          onPressed: _cart.isEmpty || _sending ? null : _submit,
                          icon: _sending
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.send),
                          label: Text(tr('kiosk_send')),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
