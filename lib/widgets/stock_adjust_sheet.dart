import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/product_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/pos_v2_strings.dart';
import '../models/models.dart';
import '../state/branch_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'app_snackbar.dart';
import 'monogram_tile.dart';

/// لوحة تعديل المخزون: استلام / صرف / جرد (إعادة عد) مع ملاحظة.
/// تُرجع true لو تم الحفظ.
class StockAdjustSheet extends StatefulWidget {
  const StockAdjustSheet({super.key, required this.product});

  final Product product;

  static Future<bool> show(BuildContext context, {required Product product}) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => StockAdjustSheet(product: product),
    );
    return result == true;
  }

  @override
  State<StockAdjustSheet> createState() => _StockAdjustSheetState();
}

class _StockAdjustSheetState extends State<StockAdjustSheet> {
  String _mode = 'receive';
  final TextEditingController _qtyController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _qtyController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  String _qtyLabel(AppStrings strings) {
    switch (_mode) {
      case 'remove':
        return posV2Text(strings, 'stock_remove_qty');
      case 'recount':
        return posV2Text(strings, 'stock_recount_qty');
      default:
        return posV2Text(strings, 'stock_receive_qty');
    }
  }

  Future<void> _save() async {
    final strings = context.s;
    final raw = double.tryParse(_qtyController.text.trim());
    if (raw == null || !raw.isFinite) {
      showAppSnackBar(context, strings.t('required_field'), type: AppSnackType.warning);
      return;
    }
    if (_mode != 'recount' && raw <= 0) {
      showAppSnackBar(context, strings.t('required_field'), type: AppSnackType.warning);
      return;
    }
    setState(() => _saving = true);
    try {
      final branchId = context.read<BranchState>().currentBranchId;
      final product = await context.read<ProductRepository>().adjustStockByMode(
            productId: widget.product.id!,
            mode: _mode,
            quantity: raw,
            notes: _noteController.text.trim().isEmpty ? null : _noteController.text.trim(),
            branchId: branchId,
          );
      if (!mounted) return;
      showAppSnackBar(
        context,
        '${posV2Text(strings, 'stock_saved')} - ${posV2Format(strings, 'stock_new_balance', <String, Object>{'qty': product.stock.toStringAsFixed(0)})}',
        type: AppSnackType.success,
      );
      Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() => _saving = false);
        showAppSnackBar(context, '$error', type: AppSnackType.error);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    final product = widget.product;
    final unit = product.unit;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppSpacing.radiusXl),
          ),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Center(
                  child: Container(
                    width: 44,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: <Widget>[
                    MonogramTile(label: product.name, seed: product.category, size: 40),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            product.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          Text(
                            '${shelfCodeFor(shelfCode: product.shelfCode, category: product.category, productId: product.id)} • ${posV2Format(strings, 'stock_current', <String, Object>{'qty': '${product.stock.toStringAsFixed(0)} $unit'})}',
                            style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: Text(strings.t('cancel')),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    ChoiceChip(
                      label: Text(posV2Text(strings, 'stock_receive')),
                      selected: _mode == 'receive',
                      onSelected: (_) => setState(() => _mode = 'receive'),
                    ),
                    ChoiceChip(
                      label: Text(posV2Text(strings, 'stock_remove')),
                      selected: _mode == 'remove',
                      onSelected: (_) => setState(() => _mode = 'remove'),
                    ),
                    ChoiceChip(
                      label: Text(posV2Text(strings, 'stock_recount')),
                      selected: _mode == 'recount',
                      onSelected: (_) => setState(() => _mode = 'recount'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: _qtyController,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: _qtyLabel(strings),
                    suffixText: unit,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: _noteController,
                  decoration: InputDecoration(
                    labelText: posV2Text(strings, 'stock_note'),
                    prefixIcon: const Icon(Icons.notes_outlined),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                ElevatedButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.inventory_2_outlined),
                  label: Text(strings.t('save')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
