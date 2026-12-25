import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../l10n/pos_v2_strings.dart';
import '../l10n/saas_strings.dart';
import '../l10n/user_activity_strings.dart';
import '../models/models.dart';
import '../services/printing/printer_messages.dart';
import '../services/printing/printer_service.dart';
import '../services/printing/receipt_lines_builder.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import 'app_snackbar.dart';
import 'code39_barcode.dart';
import 'qr_view.dart';

/// حوار معاينة إيصال البيع: QR + باركود Code 39 برقم الفاتورة + البنود
/// والإجماليات (مع الفكة) وزر الطباعة الحرارية.
/// يُستخدم بعد إتمام البيع وفي «إعادة طباعة» من ملخص اليوم.
Future<void> showSaleReceiptDialog(
  BuildContext context, {
  required Sale sale,
  required List<SaleItem> items,
  required String storeName,
  int pointsRedeemed = 0,
  double pointsValue = 0,
  int pointsEarned = 0,
  bool justCompleted = false,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => SaleReceiptDialog(
      sale: sale,
      items: items,
      storeName: storeName,
      pointsRedeemed: pointsRedeemed,
      pointsValue: pointsValue,
      pointsEarned: pointsEarned,
      justCompleted: justCompleted,
    ),
  );
}

class SaleReceiptDialog extends StatefulWidget {
  const SaleReceiptDialog({
    super.key,
    required this.sale,
    required this.items,
    required this.storeName,
    this.pointsRedeemed = 0,
    this.pointsValue = 0,
    this.pointsEarned = 0,
    this.justCompleted = false,
  });

  final Sale sale;
  final List<SaleItem> items;
  final String storeName;
  final int pointsRedeemed;
  final double pointsValue;
  final int pointsEarned;
  final bool justCompleted;

  @override
  State<SaleReceiptDialog> createState() => _SaleReceiptDialogState();
}

class _SaleReceiptDialogState extends State<SaleReceiptDialog> {
  bool _printing = false;

  Future<void> _print() async {
    final strings = context.s;
    setState(() => _printing = true);
    try {
      final printer = context.read<PrinterService>();
      final config = await printer.loadConfig();
      final lines = buildSaleReceiptLines(
        sale: widget.sale,
        items: widget.items,
        storeName: widget.storeName,
        paperWidthMm: config.paperWidthMm,
      );
      final error = await printer.printLines(lines);
      if (!mounted) return;
      showAppSnackBar(
        context,
        error == null
            ? strings.t('pos_receipt_done')
            : (printerMessage(strings, error) ?? strings.t('printer_connection_failed')),
        type: error == null ? AppSnackType.success : AppSnackType.warning,
      );
    } catch (_) {
      if (mounted) {
        showAppSnackBar(
          context,
          strings.t('printer_connection_failed'),
          type: AppSnackType.warning,
        );
      }
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  Widget _row(String label, String value, {bool bold = false}) {
    final weight = bold ? FontWeight.w700 : FontWeight.w400;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Text(label, style: TextStyle(fontWeight: weight)),
          Text(value, style: TextStyle(fontWeight: weight)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final theme = Theme.of(context);
    final sale = widget.sale;
    final tendered = sale.tenderedAmount > sale.paidAmount ? sale.tenderedAmount : sale.paidAmount;
    return AlertDialog(
      title: Text(strings.t('pos_receipt_title')),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (widget.justCompleted) ...<Widget>[
                Text(
                  strings.t('pos_receipt_done'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  QrCodeView(data: 'INV:${sale.invoiceNumber}', size: 96),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Code39Barcode(data: sale.invoiceNumber, height: 52),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                posV2Text(strings, 'receipt_barcode_hint'),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                '${strings.t('invoice_number')}: ${sale.invoiceNumber}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Text(Formatters.dateTime(sale.saleDate)),
              if ((sale.userName ?? '').trim().isNotEmpty)
                Text(
                  '${userActivityText(strings, 'by_label')}: ${sale.userName!.trim()}',
                  style: theme.textTheme.bodySmall,
                ),
              const Divider(height: 24),
              for (final item in widget.items) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          '${item.productName} × ${item.quantity.toStringAsFixed(item.quantity == item.quantity.roundToDouble() ? 0 : 2)}',
                        ),
                      ),
                      Text(Formatters.money(item.total)),
                    ],
                  ),
                ),
                if (item.discount > 0)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 12, bottom: 2),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Text(
                          '${posV2Text(strings, 'line_discount')}${item.discountPercent > 0 ? ' (${item.discountPercent.toStringAsFixed(0)}%)' : ''}',
                          style: theme.textTheme.bodySmall,
                        ),
                        Text('- ${Formatters.money(item.discount)}', style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
              ],
              const Divider(height: 24),
              _row(strings.t('pos_subtotal'), Formatters.money(sale.subtotal)),
              if (sale.discount > 0)
                _row(strings.t('pos_discount'), '- ${Formatters.money(sale.discount)}'),
              if (widget.pointsRedeemed > 0)
                _row(
                  saasText(strings, 'loyalty_redeemed'),
                  '- ${Formatters.money(widget.pointsValue)}',
                ),
              if (sale.taxAmount > 0) _row(strings.t('pos_tax'), Formatters.money(sale.taxAmount)),
              _row(strings.t('grand_total'), Formatters.money(sale.totalAmount), bold: true),
              _row(strings.t('pos_paid'), Formatters.money(tendered)),
              if (sale.changeAmount > 0)
                _row(posV2Text(strings, 'cash_change'), Formatters.money(sale.changeAmount)),
              if (sale.remainingAmount > 0)
                _row(strings.t('pos_remaining'), Formatters.money(sale.remainingAmount), bold: true),
              if (widget.pointsEarned > 0)
                _row(saasText(strings, 'loyalty_earned'), '${widget.pointsEarned}'),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.pop(context), child: Text(strings.t('close'))),
        ElevatedButton.icon(
          icon: _printing
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.print_outlined),
          label: Text(strings.t('print')),
          onPressed: _printing ? null : _print,
        ),
      ],
    );
  }
}
