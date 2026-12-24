import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/database/app_database.dart';
import '../../data/repositories/product_repository.dart';
import '../../data/repositories/stocktake_repository.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/extras_v5_strings.dart';
import '../../l10n/saas_strings.dart';
import '../../models/stocktake.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_page.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/barcode_input_field.dart';
import '../../widgets/barcode_scanner_sheet.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/loading_state.dart';

/// تفاصيل جرد: عد الأصناف بالمسح أو بالإدخال ثم ترحيل الفروقات.
class StocktakeDetailScreen extends StatefulWidget {
  const StocktakeDetailScreen({super.key, required this.stocktake});

  final Stocktake stocktake;

  @override
  State<StocktakeDetailScreen> createState() => _StocktakeDetailScreenState();
}

class _StocktakeDetailScreenState extends State<StocktakeDetailScreen> {
  late final StocktakeRepository _repo;
  final TextEditingController _barcodeController = TextEditingController();
  List<StocktakeItem> _items = <StocktakeItem>[];
  bool _loading = true;
  int _counted = 0;

  @override
  void initState() {
    super.initState();
    _repo = StocktakeRepository(
      context.read<AppDatabase>(),
      ProductRepository(context.read<AppDatabase>()),
    );
    _load();
  }

  @override
  void dispose() {
    _barcodeController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final id = widget.stocktake.id;
    if (id == null) return;
    setState(() => _loading = true);
    try {
      final items = await _repo.items(id);
      final counted = await _repo.countedItems(id);
      if (!mounted) return;
      setState(() {
        _items = items;
        _counted = counted;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _scanOrType(String code) async {
    final strings = context.s;
    final id = widget.stocktake.id;
    if (id == null) return;
    if (_barcodeController.text.trim().isEmpty) _barcodeController.text = code;
    final item = await _repo.findByBarcode(id, code);
    if (!mounted) return;
    if (item == null) {
      showAppSnackBar(context, saasText(strings, 'barcode_not_found'), type: AppSnackType.warning);
      return;
    }
    await _repo.incrementCount(id, item.productId, 1);
    _barcodeController.clear();
    await _load();
  }

  Future<void> _scanWithCamera() async {
    final code = await showModalBottomSheet<String>(
      context: context,
      builder: (_) => const BarcodeScannerSheet(),
    );
    if (code != null && code.isNotEmpty) await _scanOrType(code);
  }

  Future<void> _setCount(StocktakeItem item) async {
    final strings = context.s;
    final id = widget.stocktake.id;
    if (id == null) return;
    final controller = TextEditingController(text: item.countedQty.toStringAsFixed(0));
    final value = await showDialog<double>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(item.productName),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: v5Text(strings, 'x5_counted_qty')),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(strings.t('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(
              dialogContext,
              double.tryParse(controller.text.trim().replaceAll(',', '.')),
            ),
            child: Text(strings.t('save')),
          ),
        ],
      ),
    );
    if (value == null) return;
    await _repo.setCount(id, item.productId, value);
    await _load();
  }

  Future<void> _complete() async {
    final strings = context.s;
    final id = widget.stocktake.id;
    if (id == null) return;
    final confirmed = await showConfirmDialog(
      context,
      title: v5Text(strings, 'x5_complete_stocktake'),
      message: v5Text(strings, 'x5_complete_stocktake_confirm'),
      confirmLabel: strings.t('confirm'),
      cancelLabel: strings.t('cancel'),
    );
    if (!confirmed || !mounted) return;
    try {
      await _repo.complete(id);
      if (!mounted) return;
      showAppSnackBar(context, strings.t('saved_success'), type: AppSnackType.success);
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final isOpen = widget.stocktake.isOpen;
    return AppPage(
      title: widget.stocktake.name,
      actions: <Widget>[
        if (isOpen)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: TextButton.icon(
              onPressed: _complete,
              icon: const Icon(Icons.done_all),
              label: Text(v5Text(strings, 'x5_complete_stocktake')),
            ),
          ),
      ],
      body: _loading
          ? const LoadingState()
          : Column(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text(
                        v5Fmt(strings, 'x5_items_counted', <String, String>{
                          'count': '$_counted',
                          'total': '${_items.length}',
                        }),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      if (isOpen)
                        BarcodeInputField(
                          controller: _barcodeController,
                          hint: v5Text(strings, 'x5_stocktake_scan_hint'),
                          onSubmitted: _scanOrType,
                          onCameraTap: _scanWithCamera,
                          cameraTooltip: strings.t('search'),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                    itemCount: _items.length,
                    itemBuilder: (context, index) {
                      final item = _items[index];
                      final diff = item.difference;
                      final diffColor = diff < 0
                          ? colors.danger
                          : diff > 0
                              ? colors.success
                              : colors.muted;
                      return AppCard(
                        margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                        onTap: isOpen ? () => _setCount(item) : null,
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(item.productName, style: const TextStyle(fontWeight: FontWeight.w700)),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${v5Text(strings, 'x5_expected_qty')}: ${item.expectedQty.toStringAsFixed(0)} • ${v5Text(strings, 'x5_counted_qty')}: ${item.countedQty.toStringAsFixed(0)}',
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            if (isOpen)
                              IconButton(
                                icon: const Icon(Icons.remove_circle_outline),
                                onPressed: () async {
                                  if (widget.stocktake.id == null) return;
                                  await _repo.incrementCount(widget.stocktake.id!, item.productId, -1);
                                  await _load();
                                },
                              ),
                            IconButton(
                              icon: const Icon(Icons.add_circle_outline),
                              onPressed: isOpen
                                  ? () async {
                                      if (widget.stocktake.id == null) return;
                                      await _repo.incrementCount(widget.stocktake.id!, item.productId, 1);
                                      await _load();
                                    }
                                  : null,
                            ),
                            SizedBox(
                              width: 64,
                              child: Text(
                                '${diff > 0 ? '+' : ''}${Formatters.number(diff)}',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: diffColor, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }
}
