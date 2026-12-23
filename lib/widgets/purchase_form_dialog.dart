import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../l10n/saas_strings.dart';
import '../models/models.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';

/// بيانات فاتورة مشتريات جاهزة للحفظ.
class PurchaseDraft {
  const PurchaseDraft({
    required this.supplierId,
    required this.invoiceNo,
    required this.paidAmount,
    required this.notes,
    required this.items,
  });

  final int? supplierId;
  final String? invoiceNo;
  final double paidAmount;
  final String? notes;
  final List<PurchaseItemDraft> items;
}

class _DraftLine {
  _DraftLine()
      : quantity = TextEditingController(text: '1'),
        cost = TextEditingController();

  int? productId;
  final TextEditingController quantity;
  final TextEditingController cost;

  void dispose() {
    quantity.dispose();
    cost.dispose();
  }
}

/// نموذج إنشاء فاتورة مشتريات: مورد + أصناف بكميات وتكلفة.
class PurchaseFormDialog extends StatefulWidget {
  const PurchaseFormDialog({
    super.key,
    required this.suppliers,
    required this.products,
  });

  final List<Supplier> suppliers;
  final List<Product> products;

  @override
  State<PurchaseFormDialog> createState() => _PurchaseFormDialogState();
}

class _PurchaseFormDialogState extends State<PurchaseFormDialog> {
  final TextEditingController _invoiceNo = TextEditingController();
  final TextEditingController _paid = TextEditingController(text: '0');
  final TextEditingController _notes = TextEditingController();
  final List<_DraftLine> _lines = <_DraftLine>[_DraftLine()];
  int? _supplierId;
  bool _showErrors = false;

  @override
  void dispose() {
    _invoiceNo.dispose();
    _paid.dispose();
    _notes.dispose();
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  double get _total {
    var sum = 0.0;
    for (final line in _lines) {
      final qty = double.tryParse(line.quantity.text.trim()) ?? 0;
      final cost = double.tryParse(line.cost.text.trim()) ?? 0;
      if (line.productId != null && qty > 0 && cost >= 0) sum += qty * cost;
    }
    return sum;
  }

  List<PurchaseItemDraft> get _draftItems {
    final items = <PurchaseItemDraft>[];
    for (final line in _lines) {
      final productId = line.productId;
      if (productId == null) continue;
      final qty = double.tryParse(line.quantity.text.trim()) ?? 0;
      final cost = double.tryParse(line.cost.text.trim()) ?? 0;
      if (qty <= 0 || cost < 0) continue;
      Product? product;
      for (final p in widget.products) {
        if (p.id == productId) {
          product = p;
          break;
        }
      }
      if (product == null) continue;
      items.add(
        PurchaseItemDraft(
          productId: productId,
          productName: product.name,
          quantity: qty,
          unitCost: cost,
        ),
      );
    }
    return items;
  }

  void _removeLine(_DraftLine line) {
    if (_lines.length <= 1) return;
    setState(() {
      _lines.remove(line);
    });
    line.dispose();
  }

  void _submit() {
    final items = _draftItems;
    if (items.isEmpty) {
      setState(() => _showErrors = true);
      return;
    }
    final paid = double.tryParse(_paid.text.trim()) ?? 0;
    Navigator.pop(
      context,
      PurchaseDraft(
        supplierId: _supplierId,
        invoiceNo: _invoiceNo.text.trim().isEmpty ? null : _invoiceNo.text.trim(),
        paidAmount: paid < 0 ? 0 : paid,
        notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
        items: items,
      ),
    );
  }

  String _productLabel(Product p) => '${p.name} (${Formatters.money(p.buyPrice)})';

  Widget _lineRow(int index) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final line = _lines[index];
    return Padding(
      key: ObjectKey(line),
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            flex: 4,
            child: DropdownButtonFormField<int?>(
              initialValue: line.productId,
              isExpanded: true,
              items: <DropdownMenuItem<int?>>[
                for (final p in widget.products.where((p) => p.id != null))
                  DropdownMenuItem<int?>(
                    value: p.id,
                    child: Text(_productLabel(p), overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (value) => setState(() => line.productId = value),
              decoration: InputDecoration(
                labelText: saasText(strings, 'purchases_item_product'),
                isDense: true,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            flex: 2,
            child: TextField(
              controller: line.quantity,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: saasText(strings, 'purchases_item_qty'),
                isDense: true,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            flex: 3,
            child: TextField(
              controller: line.cost,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: saasText(strings, 'purchases_item_cost'),
                isDense: true,
              ),
            ),
          ),
          IconButton(
            tooltip: strings.t('delete'),
            icon: Icon(Icons.remove_circle_outline, color: colors.danger),
            onPressed: _lines.length == 1 ? null : () => _removeLine(line),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    return AlertDialog(
      title: Text(saasText(strings, 'purchases_new')),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              DropdownButtonFormField<int?>(
                initialValue: _supplierId,
                isExpanded: true,
                items: <DropdownMenuItem<int?>>[
                  DropdownMenuItem<int?>(
                    value: null,
                    child: Text(saasText(strings, 'purchases_no_supplier')),
                  ),
                  for (final supplier in widget.suppliers)
                    DropdownMenuItem<int?>(
                      value: supplier.id,
                      child: Text(supplier.name),
                    ),
                ],
                onChanged: (value) => setState(() => _supplierId = value),
                decoration: InputDecoration(labelText: saasText(strings, 'purchases_supplier')),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _invoiceNo,
                decoration: InputDecoration(labelText: saasText(strings, 'purchases_invoice_no')),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                saasText(strings, 'purchases_add_item'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: AppSpacing.xs),
              for (var i = 0; i < _lines.length; i++) _lineRow(i),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () => setState(() => _lines.add(_DraftLine())),
                  icon: const Icon(Icons.add),
                  label: Text(saasText(strings, 'purchases_add_item')),
                ),
              ),
              if (_showErrors && _draftItems.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: Text(
                    saasText(strings, 'purchases_need_items'),
                    style: TextStyle(color: colors.danger, fontSize: 12),
                  ),
                ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _paid,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: saasText(strings, 'purchases_paid')),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _notes,
                maxLines: 2,
                decoration: InputDecoration(labelText: strings.t('notes')),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    saasText(strings, 'purchases_total'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    Formatters.money(_total),
                    style: TextStyle(fontWeight: FontWeight.w800, color: colors.info),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(strings.t('cancel')),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: Text(saasText(strings, 'purchases_save')),
        ),
      ],
    );
  }
}
