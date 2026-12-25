import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/product_batch_repository.dart';
import '../data/repositories/product_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/pos_v2_strings.dart';
import '../models/models.dart';
import '../services/analytics/fuzzy_search.dart';
import '../state/app_settings_state.dart';
import '../state/branch_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import '../widgets/app_card.dart';
import '../widgets/app_filter_chips.dart';
import '../widgets/app_search_field.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/app_text_field.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/empty_state.dart';
import '../widgets/loading_state.dart';
import '../widgets/primary_button.dart';
import '../widgets/status_badge.dart';

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final TextEditingController _searchController = TextEditingController();
  bool _loading = true;
  String _query = '';
  String _category = 'all';
  bool _lowOnly = false;
  List<Product> _products = <Product>[];
  List<String> _categories = <String>[];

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
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final repo = context.read<ProductRepository>();
      final branchId = context.read<BranchState>().currentBranchId;
      final list = await repo.list(branchId: branchId);
      final categories = await repo.categories();
      if (!mounted) return;
      setState(() {
        _products = list;
        _categories = categories;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Product> get _filtered {
    var list = _products;
    if (_category != 'all') {
      list = list.where((p) => p.category == _category).toList();
    }
    if (_lowOnly) {
      list = list.where((p) => p.stock <= p.minStock).toList();
    }
    if (_query.trim().isEmpty) return list;
    return filterByFuzzy<Product>(
      list,
      _query,
      (p) => '${p.name} ${p.barcode ?? ''} ${p.category ?? ''}',
      threshold: 45,
    );
  }

  void _showError(Object error) {
    if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
  }

  Future<void> _openEditor([Product? product]) async {
    final strings = context.s;
    final settings = context.read<AppSettingsState>();
    final nameController = TextEditingController(text: product?.name ?? '');
    final barcodeController = TextEditingController(text: product?.barcode ?? '');
    final categoryController = TextEditingController(text: product?.category ?? '');
    final buyController = TextEditingController(text: (product?.buyPrice ?? 0).toStringAsFixed(2));
    final sellController = TextEditingController(text: (product?.sellPrice ?? 0).toStringAsFixed(2));
    final stockController = TextEditingController(text: (product?.stock ?? 0).toStringAsFixed(0));
    final minController = TextEditingController(text: (product?.minStock ?? 0).toStringAsFixed(0));
    final unitController = TextEditingController(text: product?.unit ?? settings.business.unitFor(settings.languageCode));
    final descController = TextEditingController(text: product?.description ?? '');
    final shelfController = TextEditingController(text: product?.shelfCode ?? '');
    var taxExempt = product?.taxExempt ?? false;
    final formKey = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.t(product == null ? 'add_product' : 'edit_product')),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (context, setDialogState) => Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  AppTextField(controller: nameController, label: strings.t('product_name'), icon: Icons.inventory_2_outlined,
                      validator: (v) => (v == null || v.trim().isEmpty) ? strings.t('required_field') : null),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    controller: barcodeController,
                    label: strings.t('barcode'),
                    icon: Icons.qr_code_2,
                    suffixIcon: IconButton(
                      tooltip: strings.t('generate_barcode'),
                      icon: const Icon(Icons.auto_fix_high),
                      onPressed: () {
                        barcodeController.text = 'P${DateTime.now().millisecondsSinceEpoch % 100000000}';
                      },
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(controller: categoryController, label: strings.t('category'), icon: Icons.category_outlined),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: <Widget>[
                      Expanded(child: AppTextField(controller: buyController, label: strings.t('buy_price'), icon: Icons.price_change_outlined, keyboardType: const TextInputType.numberWithOptions(decimal: true))),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(child: AppTextField(controller: sellController, label: strings.t('sell_price'), icon: Icons.sell_outlined, keyboardType: const TextInputType.numberWithOptions(decimal: true))),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: <Widget>[
                      Expanded(child: AppTextField(controller: stockController, label: strings.t('stock_qty'), icon: Icons.warehouse_outlined, keyboardType: const TextInputType.numberWithOptions(decimal: true), enabled: product == null)),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(child: AppTextField(controller: minController, label: strings.t('min_stock'), icon: Icons.warning_amber_outlined, keyboardType: const TextInputType.numberWithOptions(decimal: true))),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(controller: unitController, label: strings.t('unit'), icon: Icons.straighten),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(controller: descController, label: strings.t('description'), icon: Icons.notes_outlined, maxLines: 2),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(controller: shelfController, label: posV2Text(strings, 'shelf_code_field'), icon: Icons.shelves),
                  const SizedBox(height: AppSpacing.xs),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: taxExempt,
                    onChanged: (value) => setDialogState(() => taxExempt = value),
                    title: Text(posV2Text(strings, 'tax_exempt_field')),
                    subtitle: Text(
                      posV2Text(strings, 'tax_exempt_badge'),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(strings.t('cancel'))),
          ElevatedButton(
            onPressed: () {
              if (formKey.currentState!.validate()) Navigator.pop(dialogContext, true);
            },
            child: Text(strings.t('save')),
          ),
        ],
      ),
    );
    if (saved != true || !mounted) return;
    try {
      final repo = context.read<ProductRepository>();
      final branchId = context.read<BranchState>().currentBranchId;
      if (product == null) {
        await repo.create(
          name: nameController.text.trim(),
          barcode: barcodeController.text.trim().isEmpty ? null : barcodeController.text.trim(),
          category: categoryController.text.trim().isEmpty ? null : categoryController.text.trim(),
          buyPrice: double.tryParse(buyController.text.trim()) ?? 0,
          sellPrice: double.tryParse(sellController.text.trim()) ?? 0,
          stock: double.tryParse(stockController.text.trim()) ?? 0,
          minStock: double.tryParse(minController.text.trim()) ?? 0,
          unit: unitController.text.trim().isEmpty ? settings.business.unitFor(settings.languageCode) : unitController.text.trim(),
          description: descController.text.trim().isEmpty ? null : descController.text.trim(),
          branchId: branchId,
          taxExempt: taxExempt,
          shelfCode: shelfController.text.trim().isEmpty ? null : shelfController.text.trim(),
        );
      } else {
        await repo.update(
          product.copyWith(
            name: nameController.text.trim(),
            barcode: barcodeController.text.trim(),
            category: categoryController.text.trim(),
            buyPrice: double.tryParse(buyController.text.trim()) ?? product.buyPrice,
            sellPrice: double.tryParse(sellController.text.trim()) ?? product.sellPrice,
            minStock: double.tryParse(minController.text.trim()) ?? product.minStock,
            unit: unitController.text.trim().isEmpty ? product.unit : unitController.text.trim(),
            description: descController.text.trim(),
            taxExempt: taxExempt,
            shelfCode: shelfController.text.trim(),
          ),
        );
      }
      if (!mounted) return;
      showAppSnackBar(context, strings.t('product_saved'), type: AppSnackType.success);
      await _load();
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _openStockDialog(Product product) async {
    final strings = context.s;
    final tracksExpiry = context.read<AppSettingsState>().business.tracksExpiry;
    final quantityController = TextEditingController();
    final costController = TextEditingController(text: '0');
    final notesController = TextEditingController();
    final batchController = TextEditingController();
    final expiryController = TextEditingController();
    String type = 'purchase';
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(strings.t('adjust_stock')),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                DropdownButtonFormField<String>(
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
                  decoration: InputDecoration(
                    labelText: strings.t('quantity'),
                    helperText: product.stock.toStringAsFixed(0),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                if (type == 'purchase') ...<Widget>[
                  TextField(
                    controller: costController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: strings.t('buy_price')),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (tracksExpiry) ...<Widget>[
                    TextField(
                      controller: batchController,
                      decoration: InputDecoration(labelText: strings.t('batch_optional')),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextField(
                      controller: expiryController,
                      decoration: InputDecoration(
                        labelText: strings.t('expiry_date'),
                        hintText: strings.t('expiry_hint'),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                ],
                TextField(
                  controller: notesController,
                  decoration: InputDecoration(labelText: strings.t('notes')),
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
    final expiryText = expiryController.text.trim();
    DateTime? expiry;
    if (type == 'purchase' && tracksExpiry && expiryText.isNotEmpty) {
      expiry = DateTime.tryParse(expiryText);
      if (expiry == null) {
        showAppSnackBar(context, strings.t('expiry_wrong_format'), type: AppSnackType.warning);
        return;
      }
    }
    final branchId = context.read<BranchState>().currentBranchId;
    final cost = (double.tryParse(costController.text.trim()) ?? 0) * raw.abs();
    final notes = notesController.text.trim().isEmpty ? null : notesController.text.trim();
    try {
      if (type == 'purchase' && tracksExpiry) {
        await context.read<ProductBatchRepository>().addBatch(
              productId: product.id!,
              branchId: branchId,
              batchNo: batchController.text.trim().isEmpty ? null : batchController.text.trim(),
              expiryDate: expiry,
              quantity: raw,
              cost: cost,
              notes: notes,
            );
      } else {
        final signed = type == 'purchase' ? raw : -raw;
        await context.read<ProductRepository>().adjustStock(
              productId: product.id!,
              type: type,
              quantity: signed,
              cost: cost,
              notes: notes,
              branchId: branchId,
            );
      }
      if (!mounted) return;
      showAppSnackBar(
        context,
        strings.t(type == 'purchase' && tracksExpiry ? 'batch_added' : 'adjust_done'),
        type: AppSnackType.success,
      );
      await _load();
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _showHistory(Product product) async {
    final strings = context.s;
    final branchId = context.read<BranchState>().currentBranchId;
    final history = await context.read<ProductRepository>().stockHistory(product.id!, branchId: branchId);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('${strings.t('stock_history')} - ${product.name}'),
        content: SizedBox(
          width: 380,
          child: history.isEmpty
              ? Text(strings.t('history_empty'))
              : ListView(
                  shrinkWrap: true,
                  children: <Widget>[
                    for (final move in history)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(move.typeLabel),
                        subtitle: Text(Formatters.dateTime(move.createdAt)),
                        trailing: Text('${move.quantity.toStringAsFixed(0)} → ${move.newStock.toStringAsFixed(0)}'),
                      ),
                  ],
                ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(strings.t('close'))),
        ],
      ),
    );
  }

  Future<void> _delete(Product product) async {
    final strings = context.s;
    final confirmed = await showConfirmDialog(
      context,
      title: strings.t('delete'),
      message: strings.f('delete_product_confirm', <String, Object>{'name': product.name}),
      confirmLabel: strings.t('delete'),
      cancelLabel: strings.t('cancel'),
      danger: true,
    );
    if (!confirmed || !mounted) return;
    await context.read<ProductRepository>().softDelete(product.id!);
    if (!mounted) return;
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    return Column(
      children: <Widget>[
        Padding(
          padding: AppSpacing.pagePadding,
          child: Column(
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: AppSearchField(
                      controller: _searchController,
                      hint: strings.t('search_products'),
                      onChanged: (value) => setState(() => _query = value),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  AppPrimaryButton(
                    label: strings.t('add_product'),
                    icon: Icons.add,
                    onPressed: () => _openEditor(),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: <Widget>[
                  Expanded(
                    child: AppFilterChips(
                      selectedId: _category,
                      onSelected: (value) => setState(() => _category = value),
                      options: <AppFilterOption>[
                        AppFilterOption(id: 'all', label: strings.t('all_categories')),
                        for (final c in _categories) AppFilterOption(id: c, label: c),
                      ],
                    ),
                  ),
                  FilterChip(
                    label: Text(strings.t('kpi_low_stock')),
                    selected: _lowOnly,
                    onSelected: (value) => setState(() => _lowOnly = value),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? LoadingState(message: strings.t('loading'))
              : _filtered.isEmpty
                  ? EmptyState(
                      icon: Icons.inventory_2_outlined,
                      title: strings.t('no_products'),
                      message: _query.isEmpty ? strings.t('no_products_desc') : strings.t('search_no_results'),
                      actionLabel: strings.t('add_product'),
                      actionIcon: Icons.add,
                      onAction: () => _openEditor(),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      itemCount: _filtered.length,
                      itemBuilder: (context, index) {
                        final product = _filtered[index];
                        final out = product.stock <= 0;
                        final low = !out && product.stock <= product.minStock;
                        return AppCard(
                          margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                          padding: const EdgeInsets.all(AppSpacing.md),
                          onTap: () => _openEditor(product),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(product.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                                    const SizedBox(height: 2),
                                    Text(
                                      <String>[
                                        if ((product.category ?? '').isNotEmpty) product.category!,
                                        if ((product.barcode ?? '').isNotEmpty) product.barcode!,
                                        Formatters.money(product.sellPrice),
                                      ].join(' • '),
                                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.muted),
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: <Widget>[
                                        StatusBadge(
                                          label: '${product.stock.toStringAsFixed(0)}',
                                          color: out ? colors.danger : (low ? colors.warning : colors.success),
                                        ),
                                        if (low) ...<Widget>[
                                          const SizedBox(width: 6),
                                          StatusBadge(label: strings.t('stock_status_low'), color: colors.warning),
                                        ],
                                        if (out) ...<Widget>[
                                          const SizedBox(width: 6),
                                          StatusBadge(label: strings.t('stock_status_out'), color: colors.danger),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              PopupMenuButton<String>(
                                onSelected: (action) {
                                  switch (action) {
                                    case 'edit':
                                      _openEditor(product);
                                      break;
                                    case 'stock':
                                      _openStockDialog(product);
                                      break;
                                    case 'history':
                                      _showHistory(product);
                                      break;
                                    case 'delete':
                                      _delete(product);
                                      break;
                                  }
                                },
                                itemBuilder: (context) => <PopupMenuEntry<String>>[
                                  PopupMenuItem<String>(value: 'edit', child: Text(strings.t('edit'))),
                                  PopupMenuItem<String>(value: 'stock', child: Text(strings.t('adjust_stock'))),
                                  PopupMenuItem<String>(value: 'history', child: Text(strings.t('stock_history'))),
                                  PopupMenuItem<String>(value: 'delete', child: Text(strings.t('delete'))),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}
