import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/product_repository.dart';
import '../data/repositories/purchase_repository.dart';
import '../data/repositories/supplier_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/saas_strings.dart';
import '../models/models.dart';
import '../services/security/access_guard.dart';
import '../services/security/permissions.dart';
import '../state/auth_state.dart';
import '../state/branch_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/empty_state.dart';
import '../widgets/loading_state.dart';
import '../widgets/primary_button.dart';
import '../widgets/purchase_form_dialog.dart';
import '../widgets/supplier_form_dialog.dart';

/// المشتريات والموردون: فواتير شراء تزيد المخزون + إدارة الموردين.
class PurchasesScreen extends StatefulWidget {
  const PurchasesScreen({super.key});

  @override
  State<PurchasesScreen> createState() => _PurchasesScreenState();
}

class _PurchasesScreenState extends State<PurchasesScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  bool _loading = true;
  bool _busy = false;
  List<PurchaseOrder> _purchases = <PurchaseOrder>[];
  List<Supplier> _suppliers = <Supplier>[];
  List<Product> _products = <Product>[];

  @override
  void initState() {
    super.initState();
    _tabs.addListener(_onTabChanged);
    _load();
  }

  void _onTabChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _tabs.removeListener(_onTabChanged);
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final branchId = context.read<BranchState>().currentBranchId;
      final repo = context.read<PurchaseRepository>();
      final purchases = await repo.listPurchases(branchId: branchId, limit: 200);
      final suppliers = await context.read<SupplierRepository>().list();
      final products = await context.read<ProductRepository>().list(branchId: branchId);
      if (!mounted) return;
      setState(() {
        _purchases = purchases;
        _suppliers = suppliers;
        _products = products;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _guard() {
    try {
      requirePermission(context.read<AuthState>().currentUser, AppPermission.managePurchases);
      return true;
    } catch (error) {
      showAppSnackBar(context, '$error', type: AppSnackType.error);
      return false;
    }
  }

  Future<void> _newPurchase() async {
    final strings = context.s;
    if (!_guard()) return;
    if (_products.isEmpty) {
      showAppSnackBar(context, saasText(strings, 'purchases_need_products'), type: AppSnackType.warning);
      return;
    }
    final draft = await showDialog<PurchaseDraft>(
      context: context,
      builder: (_) => PurchaseFormDialog(
        suppliers: _suppliers,
        products: _products,
      ),
    );
    if (draft == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final branchId = context.read<BranchState>().currentBranchId;
      await context.read<PurchaseRepository>().createPurchase(
            supplierId: draft.supplierId,
            items: draft.items,
            paidAmount: draft.paidAmount,
            invoiceNo: draft.invoiceNo,
            notes: draft.notes,
            branchId: branchId,
          );
      if (!mounted) return;
      showAppSnackBar(context, saasText(strings, 'purchases_saved'), type: AppSnackType.success);
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addSupplier([Supplier? supplier]) async {
    final strings = context.s;
    if (!_guard()) return;
    final draft = await showDialog<SupplierDraft>(
      context: context,
      builder: (_) => SupplierFormDialog(supplier: supplier),
    );
    if (draft == null || !mounted) return;
    try {
      final repo = context.read<SupplierRepository>();
      if (supplier == null) {
        await repo.create(
          name: draft.name,
          phone: draft.phone,
          email: draft.email,
          address: draft.address,
          notes: draft.notes,
        );
      } else {
        await repo.update(
          supplier.copyWith(
            name: draft.name,
            phone: draft.phone,
            email: draft.email,
            address: draft.address,
            notes: draft.notes,
          ),
        );
      }
      if (!mounted) return;
      showAppSnackBar(context, saasText(strings, 'supplier_saved'), type: AppSnackType.success);
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  Future<void> _deleteSupplier(Supplier supplier) async {
    final strings = context.s;
    if (!_guard()) return;
    final id = supplier.id;
    if (id == null) return;
    final ok = await showConfirmDialog(
      context,
      title: strings.t('delete'),
      message: saasText(strings, 'supplier_delete_confirm'),
      confirmLabel: strings.t('delete'),
      cancelLabel: strings.t('cancel'),
      danger: true,
    );
    if (!ok || !mounted) return;
    try {
      await context.read<SupplierRepository>().softDelete(id);
      if (!mounted) return;
      showAppSnackBar(context, saasText(strings, 'supplier_deleted'), type: AppSnackType.success);
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  Future<void> _showPurchaseItems(PurchaseOrder order) async {
    final strings = context.s;
    final id = order.id;
    final items = id == null
        ? <PurchaseItem>[]
        : await context.read<PurchaseRepository>().itemsForPurchase(id);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(order.invoiceNo),
        content: SizedBox(
          width: 380,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (final item in items)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: <Widget>[
                        Expanded(child: Text(item.productName)),
                        Text('${item.quantity.toStringAsFixed(0)} × ${Formatters.money(item.unitCost)}'),
                        const SizedBox(width: AppSpacing.sm),
                        Text(Formatters.money(item.total)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(strings.t('close')),
          ),
        ],
      ),
    );
  }

  Widget _purchasesTab(AppStrings strings, AppColors colors) {
    if (_purchases.isEmpty) {
      return EmptyState(
        icon: Icons.local_shipping_outlined,
        title: saasText(strings, 'purchases_empty'),
        actionLabel: saasText(strings, 'purchases_new'),
        actionIcon: Icons.add,
        onAction: _busy ? null : _newPurchase,
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: AppSpacing.pagePadding,
        children: <Widget>[
          for (final order in _purchases)
            AppCard(
              margin: const EdgeInsets.only(bottom: AppSpacing.sm),
              padding: const EdgeInsets.all(AppSpacing.md),
              onTap: () => _showPurchaseItems(order),
              child: Row(
                children: <Widget>[
                  Icon(Icons.local_shipping_outlined, color: colors.info, size: 20),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(order.invoiceNo, style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(
                          <String>[
                            if ((order.supplierName ?? '').isNotEmpty) order.supplierName!,
                            Formatters.date(order.purchaseDate),
                          ].join(' • '),
                          style: TextStyle(color: colors.muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      Text(
                        Formatters.money(order.totalAmount),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      if (order.remainingAmount > 0)
                        Text(
                          Formatters.money(order.remainingAmount),
                          style: TextStyle(color: colors.danger, fontSize: 11),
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

  Widget _suppliersTab(AppStrings strings, AppColors colors) {
    if (_suppliers.isEmpty) {
      return EmptyState(
        icon: Icons.store_outlined,
        title: saasText(strings, 'suppliers_empty'),
        actionLabel: saasText(strings, 'supplier_add'),
        actionIcon: Icons.person_add_alt_1,
        onAction: _busy ? null : () => _addSupplier(),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: AppSpacing.pagePadding,
        children: <Widget>[
          for (final supplier in _suppliers)
            AppCard(
              margin: const EdgeInsets.only(bottom: AppSpacing.sm),
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: <Widget>[
                  Icon(Icons.store_outlined, color: colors.info, size: 20),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(supplier.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                        if ((supplier.phone ?? '').isNotEmpty)
                          Text(
                            supplier.phone!,
                            style: TextStyle(color: colors.muted, fontSize: 12),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: strings.t('edit'),
                    icon: const Icon(Icons.edit_outlined, size: 20),
                    onPressed: _busy ? null : () => _addSupplier(supplier),
                  ),
                  IconButton(
                    tooltip: strings.t('delete'),
                    icon: Icon(Icons.delete_outline, size: 20, color: colors.danger),
                    onPressed: _busy ? null : () => _deleteSupplier(supplier),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    if (_loading) return LoadingState(message: strings.t('loading'));
    return Column(
      children: <Widget>[
        TabBar(
          controller: _tabs,
          tabs: <Widget>[
            Tab(text: saasText(strings, 'purchases_tab')),
            Tab(text: saasText(strings, 'suppliers_tab')),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  saasText(strings, 'purchases_title'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              AppPrimaryButton(
                label: saasText(
                  strings,
                  _tabs.index == 0 ? 'purchases_new' : 'supplier_add',
                ),
                icon: Icons.add,
                onPressed: _busy
                    ? null
                    : () => _tabs.index == 0 ? _newPurchase() : _addSupplier(),
              ),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: <Widget>[
              _purchasesTab(strings, colors),
              _suppliersTab(strings, colors),
            ],
          ),
        ),
      ],
    );
  }
}
