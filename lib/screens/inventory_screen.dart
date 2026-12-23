import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/product_batch_repository.dart';
import '../data/repositories/product_repository.dart';
import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../state/app_settings_state.dart';
import '../state/branch_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import '../widgets/app_card.dart';
import '../widgets/app_dropdown.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/empty_state.dart';
import '../widgets/loading_state.dart';
import '../widgets/section_header.dart';
import '../widgets/status_badge.dart';

/// حركة المخزون لمنتج محدد مع إمكانية تعديل الكمية وتنبيهات الصلاحية للصيدلية.
class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  bool _loading = true;
  List<Product> _products = <Product>[];
  List<InventoryMovement> _movements = <InventoryMovement>[];
  List<ProductBatch> _nearExpiry = <ProductBatch>[];
  int? _selectedId;

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  Future<void> _loadProducts() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final branchId = context.read<BranchState>().currentBranchId;
      final productRepo = context.read<ProductRepository>();
      final batchRepo = context.read<ProductBatchRepository>();
      final products = await productRepo.list(branchId: branchId);
      final nearExpiry = await batchRepo.nearExpiry(withinDays: 30, branchId: branchId);
      if (!mounted) return;
      setState(() {
        _products = products;
        _nearExpiry = nearExpiry;
        _loading = false;
      });
      if (products.isNotEmpty) {
        await _select(products.first.id);
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _select(int? productId) async {
    if (!mounted) return;
    setState(() {
      _selectedId = productId;
      _movements = <InventoryMovement>[];
    });
    if (productId == null) return;
    final branchId = context.read<BranchState>().currentBranchId;
    final list = await context.read<ProductRepository>().stockHistory(productId, branchId: branchId);
    if (!mounted) return;
    setState(() => _movements = list);
  }

  Future<void> _adjust(Product product) async {
    final strings = context.s;
    final quantityController = TextEditingController();
    String type = 'purchase';
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(strings.t('adjust_stock')),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                DropdownButtonFormField<String>(
                  // ignore: deprecated_member_use
                  value: type,
                  items: <DropdownMenuItem<String>>[
                    DropdownMenuItem<String>(value: 'purchase', child: Text(strings.t('movement_purchase'))),
                    DropdownMenuItem<String>(value: 'adjustment', child: Text(strings.t('movement_adjustment'))),
                    DropdownMenuItem<String>(value: 'damage', child: Text(strings.t('movement_damage'))),
                  ],
                  onChanged: (value) => setDialogState(() => type = value ?? 'purchase'),
                  decoration: InputDecoration(labelText: strings.t('movement_type')),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: quantityController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: strings.t('quantity')),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(strings.t('cancel'))),
            ElevatedButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(strings.t('confirm'))),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final raw = double.tryParse(quantityController.text.trim()) ?? 0;
    final signed = type == 'purchase' ? raw : -raw;
    final branchId = context.read<BranchState>().currentBranchId;
    try {
      await context.read<ProductRepository>().adjustStock(
            productId: product.id!,
            type: type,
            quantity: signed,
            branchId: branchId,
          );
      if (!mounted) return;
      showAppSnackBar(context, strings.t('adjust_done'), type: AppSnackType.success);
      await _loadProducts();
      await _select(product.id);
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  Widget _expirySection(AppStrings strings, AppColors colors) {
    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SectionHeader(title: strings.t('near_expiry_title'), icon: Icons.event_busy_outlined),
          const SizedBox(height: AppSpacing.sm),
          if (_nearExpiry.isEmpty)
            Text(strings.t('near_expiry_empty'), style: TextStyle(color: colors.muted))
          else
            for (final batch in _nearExpiry.take(8))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            batch.productName ?? '#${batch.productId}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            <String>[
                              if ((batch.batchNo ?? '').isNotEmpty) '${strings.t('batch_no')}: ${batch.batchNo}',
                              '${strings.t('expiry_date')}: ${Formatters.date(batch.expiryDate)}',
                              strings.f('expiry_qty', <String, Object>{'qty': batch.quantity.toStringAsFixed(0)}),
                            ].join(' • '),
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.muted),
                          ),
                        ],
                      ),
                    ),
                    StatusBadge(
                      label: batch.isExpired
                          ? strings.t('expiry_expired')
                          : strings.f('expiry_days_left', <String, Object>{'days': batch.daysUntilExpiry ?? 0}),
                      color: batch.isExpired ? colors.danger : colors.warning,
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
    final tracksExpiry = context.watch<AppSettingsState>().business.tracksExpiry;
    if (_products.isEmpty && _nearExpiry.isEmpty) {
      return EmptyState(icon: Icons.inventory_2_outlined, title: strings.t('no_products'));
    }
    Product? selected;
    for (final p in _products) {
      if (p.id == _selectedId) selected = p;
    }
    return RefreshIndicator(
      onRefresh: _loadProducts,
      child: ListView(
        padding: AppSpacing.pagePadding,
        children: <Widget>[
          if (tracksExpiry) _expirySection(strings, colors),
          if (_products.isEmpty)
            Text(strings.t('no_products'), textAlign: TextAlign.center)
          else ...<Widget>[
            AppDropdownField<int>(
              value: _selectedId,
              label: strings.t('inventory_pick'),
              icon: Icons.inventory_2_outlined,
              items: <DropdownMenuItem<int>>[
                for (final p in _products.where((p) => p.id != null))
                  DropdownMenuItem<int>(value: p.id, child: Text('${p.name} (${p.stock.toStringAsFixed(0)})')),
              ],
              onChanged: _select,
            ),
            const SizedBox(height: AppSpacing.md),
            if (selected != null)
              AppCard(
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        '${selected.name}: ${selected.stock.toStringAsFixed(0)} ${selected.unit}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    TextButton(
                      onPressed: () => _adjust(selected!),
                      child: Text(strings.t('adjust_stock')),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: AppSpacing.md),
            if (_movements.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
                child: Text(strings.t('inventory_no_moves'), textAlign: TextAlign.center),
              )
            else
              for (final move in _movements)
                AppCard(
                  margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(move.typeLabel, style: const TextStyle(fontWeight: FontWeight.w600)),
                            Text(
                              Formatters.dateTime(move.createdAt),
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.muted),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '${move.quantity.toStringAsFixed(0)} → ${move.newStock.toStringAsFixed(0)}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
          ],
        ],
      ),
    );
  }
}
