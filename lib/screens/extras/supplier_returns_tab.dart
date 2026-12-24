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

/// مرتجعات البضاعة للموردين مع حالتها.
class SupplierReturnsTab extends StatefulWidget {
  const SupplierReturnsTab({super.key});

  @override
  State<SupplierReturnsTab> createState() => _SupplierReturnsTabState();
}

class _SupplierReturnsTabState extends State<SupplierReturnsTab> {
  late final SupplierDocsRepository _repo;
  List<SupplierReturn> _returns = <SupplierReturn>[];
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
      final list = await _repo.listReturns();
      if (!mounted) return;
      setState(() {
        _returns = list;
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
    final costController = TextEditingController();
    final reasonController = TextEditingController();
    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(v5Text(strings, 'x5_add_return')),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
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
                        controller: costController,
                        label: strings.t('buy_price'),
                        icon: Icons.price_change_outlined,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                AppTextField(
                  controller: reasonController,
                  label: v5Text(strings, 'x5_reason'),
                  icon: Icons.report_outlined,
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
    );
    if (action != 'save' || !mounted) return;
    try {
      await _repo.saveReturn(
        SupplierReturn(
          supplierName: supplierController.text.trim(),
          productName: productController.text.trim(),
          quantity: double.tryParse(qtyController.text.trim()) ?? 0,
          unitCost: double.tryParse(costController.text.trim()) ?? 0,
          reason: reasonController.text.trim().isEmpty ? null : reasonController.text.trim(),
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      );
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  Future<void> _delete(SupplierReturn item) async {
    final strings = context.s;
    if (item.id == null) return;
    final confirmed = await showConfirmDialog(
      context,
      title: strings.t('delete'),
      message: v5Text(strings, 'x5_delete_confirm'),
      confirmLabel: strings.t('delete'),
      cancelLabel: strings.t('cancel'),
      danger: true,
    );
    if (!confirmed) return;
    await _repo.deleteReturn(item.id!);
    await _load();
  }

  String _statusLabel(AppStrings strings, String status) {
    switch (status) {
      case 'returned':
        return v5Text(strings, 'x5_return_done');
      case 'credited':
        return v5Text(strings, 'x5_return_credited');
      case 'cancelled':
        return v5Text(strings, 'x5_chq_cancelled');
      default:
        return v5Text(strings, 'x5_return_pending');
    }
  }

  Color _statusColor(AppColors colors, String status) {
    switch (status) {
      case 'returned':
        return colors.info;
      case 'credited':
        return colors.success;
      case 'cancelled':
        return colors.muted;
      default:
        return colors.warning;
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    if (_loading) return const LoadingState();
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: <Widget>[
        SectionHeader(
          title: v5Text(strings, 'x5_returns_tab'),
          icon: Icons.assignment_return_outlined,
          actionLabel: v5Text(strings, 'x5_add_return'),
          onAction: _openEditor,
        ),
        const SizedBox(height: AppSpacing.sm),
        if (_returns.isEmpty)
          EmptyState(
            icon: Icons.assignment_return_outlined,
            title: v5Text(strings, 'x5_no_returns'),
            actionLabel: v5Text(strings, 'x5_add_return'),
            onAction: _openEditor,
          )
        else
          for (final item in _returns)
            AppCard(
              margin: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          '${item.supplierName} • ${item.productName}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${item.quantity.toStringAsFixed(0)} × ${Formatters.money(item.unitCost)} = ${Formatters.money(item.total)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (item.reason != null && item.reason!.isNotEmpty)
                          Text(item.reason!, style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                  ),
                  StatusBadge(label: _statusLabel(strings, item.status), color: _statusColor(colors, item.status)),
                  PopupMenuButton<String>(
                    tooltip: strings.t('actions'),
                    onSelected: (value) async {
                      if (value == 'delete') {
                        await _delete(item);
                      } else if (item.id != null) {
                        await _repo.setReturnStatus(item.id!, value);
                        await _load();
                      }
                    },
                    itemBuilder: (_) => <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(
                        value: 'returned',
                        child: Text(v5Text(strings, 'x5_return_done')),
                      ),
                      PopupMenuItem<String>(
                        value: 'credited',
                        child: Text(v5Text(strings, 'x5_return_credited')),
                      ),
                      PopupMenuItem<String>(value: 'delete', child: Text(strings.t('delete'))),
                    ],
                  ),
                ],
              ),
            ),
      ],
    );
  }
}
