import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/product_batch_repository.dart';
import '../data/repositories/product_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/pos_v2_strings.dart';
import '../l10n/user_activity_strings.dart';
import '../models/models.dart';
import '../services/analytics/stock_alerts.dart';
import '../state/app_settings_state.dart';
import '../state/branch_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import '../widgets/empty_state.dart';
import '../widgets/kpi_tile.dart';
import '../widgets/loading_state.dart';
import '../widgets/monogram_tile.dart';
import '../widgets/stock_adjust_sheet.dart';
import '../widgets/surface_card.dart';

/// المخزون: قيمة المخزون بالتكلفة، النواقص والنافد (مرتبة حسب الاستعجال)،
/// تعديل سريع (استلام/صرف/جرد) وسجل حركة لكل صنف.
class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  bool _loading = true;
  List<Product> _products = <Product>[];
  List<ProductBatch> _nearExpiry = <ProductBatch>[];
  String _filter = 'all';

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
      var nearExpiry = <ProductBatch>[];
      try {
        nearExpiry = await batchRepo.nearExpiry(withinDays: 30, branchId: branchId);
      } catch (_) {
        nearExpiry = <ProductBatch>[];
      }
      if (!mounted) return;
      setState(() {
        _products = sortProductsByUrgency(products);
        _nearExpiry = nearExpiry;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _isLow(Product product) =>
      product.stock > 0 && product.minStock > 0 && product.stock <= product.minStock;

  bool _isOut(Product product) => product.stock <= 0;

  List<Product> get _visibleProducts {
    switch (_filter) {
      case 'out':
        return _products.where(_isOut).toList();
      case 'low':
        return _products.where(_isLow).toList();
      default:
        return _products;
    }
  }

  Future<void> _adjust(Product product) async {
    final saved = await StockAdjustSheet.show(context, product: product);
    if (saved != true || !mounted) return;
    await _loadProducts();
  }

  Future<void> _showHistory(Product product) async {
    final strings = context.s;
    final colors = AppColors.of(context);
    final branchId = context.read<BranchState>().currentBranchId;
    final history = await context.read<ProductRepository>().stockHistory(product.id!, branchId: branchId);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Container(
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppSpacing.radiusXl),
          ),
        ),
        padding: const EdgeInsets.all(AppSpacing.lg),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(sheetContext).size.height * 0.8,
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  MonogramTile(label: product.name, seed: product.category, size: 40),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          '${posV2Text(strings, 'movement_history_title')} - ${product.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(sheetContext)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          posV2Format(strings, 'stock_current', <String, Object>{
                            'qty': '${product.stock.toStringAsFixed(0)} ${product.unit}',
                          }),
                          style: TextStyle(color: colors.muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(sheetContext),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              if (history.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
                  child: Text(
                    posV2Text(strings, 'movement_history_empty'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.muted),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: history.length,
                    separatorBuilder: (_, __) => Divider(height: 1, color: colors.border),
                    itemBuilder: (context, index) => _movementTile(strings, colors, history[index]),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _movementTile(AppStrings strings, AppColors colors, InventoryMovement move) {
    final incoming = move.quantity >= 0;
    final qtyColor = incoming ? colors.success : colors.danger;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(move.typeLabel, style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(
                  Formatters.dateTime(move.createdAt),
                  style: TextStyle(fontSize: 11, color: colors.muted),
                ),
                if ((move.notes ?? '').trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      move.notes!,
                      style: TextStyle(fontSize: 12, color: colors.muted),
                    ),
                  ),
                if ((move.userName ?? '').trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      '${userActivityText(strings, 'by_label')}: ${move.userName!.trim()}',
                      style: TextStyle(fontSize: 11, color: colors.muted),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Text(
                '${incoming ? '+' : ''}${move.quantity.toStringAsFixed(0)}',
                style: TextStyle(fontWeight: FontWeight.w800, color: qtyColor),
              ),
              Text(
                '${move.oldStock.toStringAsFixed(0)} → ${move.newStock.toStringAsFixed(0)}',
                style: TextStyle(fontSize: 11, color: colors.muted),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _expirySection(AppStrings strings, AppColors colors) {
    return SurfaceCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.event_busy_outlined, size: 18, color: colors.warning),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  strings.t('near_expiry_title'),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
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
                              if ((batch.batchNo ?? '').isNotEmpty)
                                '${strings.t('batch_no')}: ${batch.batchNo}',
                              '${strings.t('expiry_date')}: ${Formatters.date(batch.expiryDate)}',
                              strings.f('expiry_qty', <String, Object>{'qty': batch.quantity.toStringAsFixed(0)}),
                            ].join(' • '),
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.muted),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: (batch.isExpired ? colors.danger : colors.warning).withOpacity(0.12),
                        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                      ),
                      child: Text(
                        batch.isExpired
                            ? strings.t('expiry_expired')
                            : strings.f('expiry_days_left', <String, Object>{'days': batch.daysUntilExpiry ?? 0}),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: batch.isExpired ? colors.danger : colors.warning,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  Widget _productCard(AppStrings strings, AppColors colors, Product product) {
    final theme = Theme.of(context);
    final out = _isOut(product);
    final low = _isLow(product);
    final stockColor = out ? colors.danger : (low ? colors.warning : colors.success);
    final stockValue = product.stock > 0 ? product.stock * product.buyPrice : 0.0;
    return SurfaceCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.md),
      onTap: () => _showHistory(product),
      borderColor: out ? colors.danger.withOpacity(0.35) : (low ? colors.warning.withOpacity(0.35) : null),
      child: Row(
        children: <Widget>[
          MonogramTile(label: product.name, seed: product.category ?? product.name, size: 46),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  product.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  '${posV2Text(strings, 'shelf_code_short')} ${shelfCodeFor(shelfCode: product.shelfCode, category: product.category, productId: product.id)}'
                  '${product.category == null || product.category!.trim().isEmpty ? '' : ' • ${product.category}'}'
                  '${stockValue > 0 ? ' • ${Formatters.money(stockValue)}' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: colors.muted),
                ),
                const SizedBox(height: 4),
                Row(
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: stockColor.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                      ),
                      child: Text(
                        '${product.stock.toStringAsFixed(0)} ${product.unit}',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: stockColor),
                      ),
                    ),
                    if (out || low) ...<Widget>[
                      const SizedBox(width: 6),
                      Text(
                        out
                            ? posV2Text(strings, 'inventory_out_count')
                            : posV2Text(strings, 'inventory_low_count'),
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: stockColor),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Column(
            children: <Widget>[
              IconButton(
                tooltip: posV2Text(strings, 'stock_adjust_title'),
                icon: Icon(Icons.tune, color: theme.colorScheme.primary),
                onPressed: () => _adjust(product),
              ),
              IconButton(
                tooltip: posV2Text(strings, 'stock_history_open'),
                icon: Icon(Icons.history, color: colors.muted),
                onPressed: () => _showHistory(product),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _filterChip(AppStrings strings, String id, String label, AppColors colors) {
    final selected = _filter == id;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => _filter = id),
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
    final visible = _visibleProducts;
    final value = inventoryValueAtCost(_products);
    final lowCount = _products.where(_isLow).length;
    final outCount = _products.where(_isOut).length;
    return RefreshIndicator(
      onRefresh: _loadProducts,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final tileWidth = width >= 760 ? (width - AppSpacing.pagePadding.horizontal - AppSpacing.md * 2) / 3 : (width - AppSpacing.pagePadding.horizontal - AppSpacing.md) / 2;
          return ListView(
            padding: AppSpacing.pagePadding,
            children: <Widget>[
              Wrap(
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.md,
                children: <Widget>[
                  SizedBox(
                    width: width >= 760 ? tileWidth : (width - AppSpacing.pagePadding.horizontal - AppSpacing.md) / 2,
                    child: KpiTile(
                      label: posV2Text(strings, 'inventory_value_cost'),
                      value: Formatters.money(value),
                      icon: Icons.inventory_2_outlined,
                      tint: colors.accent,
                      subtitle: '${_products.length} ${strings.t('inventory_products_title')}',
                    ),
                  ),
                  SizedBox(
                    width: tileWidth,
                    child: KpiTile(
                      label: posV2Text(strings, 'inventory_low_count'),
                      value: '$lowCount',
                      icon: Icons.warning_amber_outlined,
                      tint: colors.warning,
                      onTap: () => setState(() => _filter = 'low'),
                    ),
                  ),
                  SizedBox(
                    width: tileWidth,
                    child: KpiTile(
                      label: posV2Text(strings, 'inventory_out_count'),
                      value: '$outCount',
                      icon: Icons.error_outline,
                      tint: colors.danger,
                      onTap: () => setState(() => _filter = 'out'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              if (tracksExpiry) _expirySection(strings, colors),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  _filterChip(strings, 'all', posV2Text(strings, 'inventory_all'), colors),
                  _filterChip(strings, 'low', posV2Text(strings, 'inventory_low_count'), colors),
                  _filterChip(strings, 'out', posV2Text(strings, 'inventory_out_count'), colors),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              if (_products.isEmpty)
                Text(strings.t('no_products'), textAlign: TextAlign.center)
              else if (visible.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
                  child: Text(
                    strings.t('search_no_results'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.muted),
                  ),
                )
              else
                for (final product in visible) _productCard(strings, colors, product),
              const SizedBox(height: AppSpacing.xxl),
            ],
          );
        },
      ),
    );
  }
}
