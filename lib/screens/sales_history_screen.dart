import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../data/repositories/sales_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/erp_strings.dart';
import '../l10n/user_activity_strings.dart';
import '../models/models.dart';
import '../services/analytics/fuzzy_search.dart';
import '../services/export/pdf_receipt.dart';
import '../services/export/receipt_share_service.dart';
import '../state/branch_state.dart';
import '../state/live_refresh.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import '../widgets/app_card.dart';
import '../widgets/app_search_field.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/empty_state.dart';
import '../widgets/loading_state.dart';
import '../widgets/qr_view.dart';
import '../widgets/status_badge.dart';

/// سجل المبيعات مع عرض الإيصال ومشاركته PDF.
class SalesHistoryScreen extends StatefulWidget {
  const SalesHistoryScreen({super.key});

  @override
  State<SalesHistoryScreen> createState() => _SalesHistoryScreenState();
}

class _SalesHistoryScreenState extends State<SalesHistoryScreen>
    with LiveRefresh<SalesHistoryScreen> {
  final TextEditingController _searchController = TextEditingController();
  bool _loading = true;
  String _query = '';
  List<Sale> _sales = <Sale>[];

  @override
  void initState() {
    super.initState();
    startLiveRefresh();
    _load();
  }

  @override
  void dispose() {
    stopLiveRefresh();
    _searchController.dispose();
    super.dispose();
  }

  @override
  void onLiveDataChanged() => _load(silent: true);

  Future<void> _load({bool silent = false}) async {
    if (!mounted) return;
    if (!silent) setState(() => _loading = true);
    try {
      final branchId = context.read<BranchState>().currentBranchId;
      final sales = await context.read<SalesRepository>().listSales(branchId: branchId, limit: 200);
      if (!mounted) return;
      setState(() {
        _sales = sales;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Sale> get _filtered {
    if (_query.trim().isEmpty) return _sales;
    return filterByFuzzy<Sale>(
      _sales,
      _query,
      (s) => '${s.invoiceNumber} ${s.customerName ?? ''}',
      threshold: 45,
    );
  }

  Future<void> _printReceiptPdf(AppStrings strings, Sale sale, List<SaleItem> items) async {
    try {
      final storeName = await context.read<SettingsRepository>().getString('app_name', fallback: strings.t('app_name'));
      final bytes = await buildReceiptPdf(strings: strings, storeName: storeName, sale: sale, items: items);
      await Printing.layoutPdf(onLayout: (format) async => bytes);
      if (!mounted) return;
      showAppSnackBar(context, strings.t('pdf_print_done'), type: AppSnackType.success);
    } catch (_) {
      if (mounted) showAppSnackBar(context, strings.t('printer_system_failed'), type: AppSnackType.warning);
    }
  }

  Future<void> _shareReceiptPdf(AppStrings strings, Sale sale, List<SaleItem> items) async {
    try {
      final storeName = await context.read<SettingsRepository>().getString('app_name', fallback: strings.t('app_name'));
      final bytes = await buildReceiptPdf(strings: strings, storeName: storeName, sale: sale, items: items);
      final ok = await const ReceiptShareService().sharePdf(
        bytes: bytes,
        fileName: 'receipt_${sale.invoiceNumber}.pdf',
        subject: '${strings.t('receipt')} ${sale.invoiceNumber}',
      );
      if (!mounted) return;
      showAppSnackBar(
        context,
        erpText(strings, ok ? 'share_done' : 'share_failed'),
        type: ok ? AppSnackType.success : AppSnackType.warning,
      );
    } catch (_) {
      if (mounted) showAppSnackBar(context, erpText(strings, 'share_failed'), type: AppSnackType.warning);
    }
  }

  Future<void> _showReceipt(Sale sale) async {
    final strings = context.s;
    final items = await context.read<SalesRepository>().itemsForSale(sale.id!);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.t('receipt')),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Center(child: QrCodeView(data: 'INV:${sale.invoiceNumber}', size: 110)),
                const SizedBox(height: AppSpacing.sm),
                Text('${strings.t('invoice_number')}: ${sale.invoiceNumber}', textAlign: TextAlign.center),
                Text(Formatters.dateTime(sale.saleDate), textAlign: TextAlign.center),
                if ((sale.userName ?? '').trim().isNotEmpty)
                  Text(
                    '${userActivityText(strings, 'by_label')}: ${sale.userName!.trim()}',
                    textAlign: TextAlign.center,
                  ),
                const Divider(height: 24),
                for (final item in items)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: <Widget>[
                        Expanded(child: Text('${item.productName} × ${item.quantity.toStringAsFixed(1)}')),
                        Text(Formatters.money(item.total)),
                      ],
                    ),
                  ),
                const Divider(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text(strings.t('grand_total'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(Formatters.money(sale.totalAmount), style: const TextStyle(fontWeight: FontWeight.w700)),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text(strings.t('pos_paid')),
                    Text(Formatters.money(sale.paidAmount)),
                  ],
                ),
              ],
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(strings.t('close'))),
          TextButton.icon(
            icon: const Icon(Icons.share_outlined),
            label: Text(erpText(strings, 'share_receipt_pdf')),
            onPressed: () => _shareReceiptPdf(strings, sale, items),
          ),
          ElevatedButton.icon(
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: Text(strings.t('print_pdf')),
            onPressed: () => _printReceiptPdf(strings, sale, items),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    return Column(
      children: <Widget>[
        Padding(
          padding: AppSpacing.pagePadding,
          child: AppSearchField(
            controller: _searchController,
            hint: strings.t('sales_search'),
            onChanged: (value) => setState(() => _query = value),
          ),
        ),
        Expanded(
          child: _loading
              ? LoadingState(message: strings.t('loading'))
              : _filtered.isEmpty
                  ? EmptyState(icon: Icons.receipt_long_outlined, title: strings.t('sales_empty'))
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      itemCount: _filtered.length,
                      itemBuilder: (context, index) {
                        final sale = _filtered[index];
                        return AppCard(
                          margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                          padding: const EdgeInsets.all(AppSpacing.md),
                          onTap: () => _showReceipt(sale),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(sale.invoiceNumber, style: const TextStyle(fontWeight: FontWeight.w700)),
                                    Text(
                                      <String>[
                                        if ((sale.customerName ?? '').isNotEmpty) sale.customerName!,
                                        Formatters.dateTime(sale.saleDate),
                                        if ((sale.userName ?? '').trim().isNotEmpty)
                                          '${userActivityText(strings, 'by_label')}: ${sale.userName!.trim()}',
                                      ].join(' • '),
                                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.muted),
                                    ),
                                  ],
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: <Widget>[
                                  Text(Formatters.money(sale.totalAmount), style: const TextStyle(fontWeight: FontWeight.w700)),
                                  if (sale.remainingAmount > 0)
                                    StatusBadge(label: Formatters.money(sale.remainingAmount), color: colors.danger),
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
