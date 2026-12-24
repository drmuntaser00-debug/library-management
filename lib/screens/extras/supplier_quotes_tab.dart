import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/database/app_database.dart';
import '../../data/repositories/supplier_docs_repository.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/extras_v5_strings.dart';
import '../../models/supplier_docs.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/loading_state.dart';
import '../../widgets/section_header.dart';
import '../../widgets/status_badge.dart';

/// عروض أسعار الموردين مع مقارنة الأصناف وترتيب الأرخص أولاً.
class SupplierQuotesTab extends StatefulWidget {
  const SupplierQuotesTab({super.key});

  @override
  State<SupplierQuotesTab> createState() => _SupplierQuotesTabState();
}

class _SupplierQuotesTabState extends State<SupplierQuotesTab> {
  late final SupplierDocsRepository _repo;
  Map<String, List<SupplierQuote>> _grouped = <String, List<SupplierQuote>>{};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _repo = SupplierDocsRepository(context.read<AppDatabase>());
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final grouped = await _repo.quotesByProduct();
      if (!mounted) return;
      setState(() {
        _grouped = grouped;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openEditor() async {
    final strings = context.s;
    final supplierController = TextEditingController();
    final productController = TextEditingController();
    final qtyController = TextEditingController(text: '1');
    final priceController = TextEditingController();
    final notesController = TextEditingController();
    DateTime? validUntil;
    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(v5Text(strings, 'x5_add_quote')),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  AppTextField(
                    controller: supplierController,
                    label: v5Text(strings, 'x5_supplier'),
                    icon: Icons.local_shipping_outlined,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    controller: productController,
                    label: v5Text(strings, 'x5_product'),
                    icon: Icons.inventory_2_outlined,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: AppTextField(
                          controller: qtyController,
                          label: strings.t('quantity'),
                          icon: Icons.tag,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: AppTextField(
                          controller: priceController,
                          label: v5Text(strings, 'x5_unit_price'),
                          icon: Icons.sell_outlined,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.event_outlined),
                    label: Text(
                      validUntil == null
                          ? v5Text(strings, 'x5_valid_until')
                          : '${v5Text(strings, 'x5_valid_until')}: ${Formatters.date(validUntil)}',
                    ),
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: dialogContext,
                        initialDate: validUntil ?? DateTime.now().add(const Duration(days: 30)),
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                        helpText: v5Text(strings, 'x5_pick_date'),
                      );
                      if (picked != null) setDialogState(() => validUntil = picked);
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    controller: notesController,
                    label: strings.t('notes'),
                    icon: Icons.notes_outlined,
                  ),
                ],
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'cancel'),
              child: Text(strings.t('cancel')),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, 'save'),
              child: Text(strings.t('save')),
            ),
          ],
        ),
      ),
    );
    if (action != 'save' || !mounted) return;
    try {
      await _repo.saveQuote(
        SupplierQuote(
          supplierName: supplierController.text.trim(),
          productName: productController.text.trim(),
          quantity: double.tryParse(qtyController.text.trim()) ?? 1,
          unitPrice: double.tryParse(priceController.text.trim()) ?? 0,
          validUntil: validUntil,
          notes: notesController.text.trim().isEmpty ? null : notesController.text.trim(),
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      );
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  Future<void> _delete(SupplierQuote quote) async {
    final strings = context.s;
    if (quote.id == null) return;
    final confirmed = await showConfirmDialog(
      context,
      title: strings.t('delete'),
      message: v5Text(strings, 'x5_delete_confirm'),
      confirmLabel: strings.t('delete'),
      cancelLabel: strings.t('cancel'),
      danger: true,
    );
    if (!confirmed) return;
    await _repo.deleteQuote(quote.id!);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    if (_loading) return const LoadingState();
    final products = _grouped.keys.toList();
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: <Widget>[
        SectionHeader(
          title: v5Text(strings, 'x5_price_compare'),
          icon: Icons.compare_arrows,
          actionLabel: v5Text(strings, 'x5_add_quote'),
          onAction: _openEditor,
        ),
        const SizedBox(height: AppSpacing.sm),
        if (products.isEmpty)
          EmptyState(
            icon: Icons.local_shipping_outlined,
            title: v5Text(strings, 'x5_no_quotes'),
            actionLabel: v5Text(strings, 'x5_add_quote'),
            onAction: _openEditor,
          )
        else
          for (final product in products) ...<Widget>[
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.xs),
              child: Text(product, style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
            for (var i = 0; i < _grouped[product]!.length; i++)
              AppCard(
                margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            _grouped[product]![i].supplierName,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${Formatters.money(_grouped[product]![i].unitPrice)} / ${_grouped[product]![i].quantity.toStringAsFixed(0)} • ${v5Text(strings, 'x5_total_value')}: ${Formatters.money(_grouped[product]![i].total)}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    if (i == 0)
                      Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.xs),
                        child: StatusBadge(
                          label: v5Text(strings, 'x5_cheapest'),
                          color: colors.success,
                        ),
                      ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: strings.t('delete'),
                      onPressed: () => _delete(_grouped[product]![i]),
                    ),
                  ],
                ),
              ),
          ],
      ],
    );
  }
}
