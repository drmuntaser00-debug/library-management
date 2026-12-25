import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/repositories/product_repository.dart';
import '../data/repositories/sales_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/repositories/subscriber_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/lan_strings.dart';
import '../l10n/relay_strings.dart';
import '../models/models.dart';
import '../services/analytics/debt_risk.dart';
import '../services/analytics/report_summary.dart';
import '../services/backup/backup_service.dart';
import '../services/export/csv_builder.dart';
import '../services/export/excel_products_export.dart';
import '../services/export/excel_sales_export.dart';
import '../services/export/excel_subscribers_export.dart';
import '../services/export/export_file_service.dart';
import '../services/export/pdf_debts_report.dart';
import '../services/export/pdf_financial_report.dart';
import '../services/export/pdf_subscribers_report.dart';
import '../services/platform/desktop_platform.dart';
import '../services/printing/printer_messages.dart';
import '../services/printing/printer_service.dart';
import '../state/app_settings_state.dart';
import '../state/branch_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import '../widgets/app_card.dart';
import '../widgets/app_dropdown.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/lan_settings_card.dart';
import '../widgets/relay_settings_card.dart';
import '../widgets/server_app_notice_card.dart';
import '../widgets/primary_button.dart';
import '../widgets/printer_settings_card.dart';
import '../widgets/qr_view.dart';
import '../widgets/secondary_button.dart';
import '../widgets/section_header.dart';

class ToolsScreen extends StatefulWidget {
  const ToolsScreen({super.key});

  @override
  State<ToolsScreen> createState() => _ToolsScreenState();
}

class _ToolsScreenState extends State<ToolsScreen> {
  final TextEditingController _restoreController = TextEditingController();
  List<Product> _products = <Product>[];
  int? _selectedProductId;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  @override
  void dispose() {
    _restoreController.dispose();
    super.dispose();
  }

  Future<void> _loadProducts() async {
    try {
      final branchId = context.read<BranchState>().currentBranchId;
      final products = await context.read<ProductRepository>().list(branchId: branchId);
      if (!mounted) return;
      setState(() {
        _products = products;
        _selectedProductId = products.isNotEmpty ? products.first.id : null;
      });
    } catch (_) {}
  }

  Future<void> _createBackup() async {
    final strings = context.s;
    setState(() => _busy = true);
    try {
      final service = context.read<BackupService>();
      final json = await service.exportToJson();
      final path = await service.writeBackupFile(json);
      if (!mounted) return;
      showAppSnackBar(
        context,
        strings.f('tools_backup_done', <String, Object>{'path': path}),
        type: AppSnackType.success,
      );
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    final strings = context.s;
    final text = _restoreController.text.trim();
    if (text.isEmpty) return;
    final confirmed = await showConfirmDialog(
      context,
      title: strings.t('tools_restore_title'),
      message: strings.t('tools_restore_confirm'),
      confirmLabel: strings.t('tools_restore_action'),
      cancelLabel: strings.t('cancel'),
      danger: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      await context.read<BackupService>().importFromJson(text);
      if (!mounted) return;
      showAppSnackBar(context, strings.t('tools_restore_done'), type: AppSnackType.success);
      await context.read<BranchState>().load();
      await _loadProducts();
    } catch (_) {
      if (mounted) {
        showAppSnackBar(context, strings.t('tools_restore_invalid'), type: AppSnackType.error);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showCsv(String title, String csv) async {
    final strings = context.s;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(child: SelectableText(csv)),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(strings.t('close'))),
          ElevatedButton.icon(
            icon: const Icon(Icons.copy),
            label: Text(strings.t('copy')),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: csv));
              if (!mounted) return;
              showAppSnackBar(context, strings.t('copied'), type: AppSnackType.success);
            },
          ),
        ],
      ),
    );
  }

  Future<void> _exportProductsCsv() async {
    final branchId = context.read<BranchState>().currentBranchId;
    final products = await context.read<ProductRepository>().list(branchId: branchId);
    final csv = buildCsv(
      <String>['id', 'name', 'barcode', 'category', 'buy_price', 'sell_price', 'stock', 'min_stock', 'unit'],
      products
          .map((p) => <String>[
                '${p.id ?? ''}',
                p.name,
                p.barcode ?? '',
                p.category ?? '',
                p.buyPrice.toStringAsFixed(2),
                p.sellPrice.toStringAsFixed(2),
                p.stock.toStringAsFixed(2),
                p.minStock.toStringAsFixed(2),
                p.unit,
              ])
          .toList(),
    );
    if (!mounted) return;
    await _showCsv(context.s.t('tools_csv_products'), csv);
  }

  Future<void> _exportSubscribersCsv() async {
    final branchId = context.read<BranchState>().currentBranchId;
    final subs = await context.read<SubscriberRepository>().list(branchId: branchId);
    final csv = buildCsv(
      <String>['id', 'name', 'phone', 'status', 'subscription_amount', 'end_date', 'debts'],
      subs
          .map((s) => <String>[
                '${s.id ?? ''}',
                s.name,
                s.phone ?? '',
                s.status,
                s.subscriptionAmount.toStringAsFixed(2),
                Formatters.date(s.endDate),
                s.debts.toStringAsFixed(2),
              ])
          .toList(),
    );
    if (!mounted) return;
    await _showCsv(context.s.t('tools_csv_subscribers'), csv);
  }

  Future<void> _exportSalesCsv() async {
    final sales = await context.read<SalesRepository>().listSales(limit: 1000);
    final csv = buildCsv(
      <String>['invoice', 'customer', 'sale_date', 'subtotal', 'discount', 'tax', 'total', 'paid', 'remaining', 'payment_method'],
      sales
          .map((s) => <String>[
                s.invoiceNumber,
                s.customerName ?? '',
                Formatters.dateTime(s.saleDate),
                s.subtotal.toStringAsFixed(2),
                s.discount.toStringAsFixed(2),
                s.taxAmount.toStringAsFixed(2),
                s.totalAmount.toStringAsFixed(2),
                s.paidAmount.toStringAsFixed(2),
                s.remainingAmount.toStringAsFixed(2),
                s.paymentMethod,
              ])
          .toList(),
    );
    if (!mounted) return;
    await _showCsv(context.s.t('tools_csv_sales'), csv);
  }

  Future<String> _storeName(AppStrings strings) async {
    return context.read<SettingsRepository>().getString('app_name', fallback: strings.t('app_name'));
  }

  Future<void> _saveExport(String fileName, List<int> bytes) async {
    final strings = context.s;
    try {
      final path = await context.read<ExportFileService>().saveBytes(fileName: fileName, bytes: bytes);
      if (!mounted) return;
      showAppSnackBar(
        context,
        strings.f('export_saved_at', <String, Object>{'path': path}),
        type: AppSnackType.success,
      );
    } catch (_) {
      if (mounted) showAppSnackBar(context, strings.t('export_failed'), type: AppSnackType.error);
    }
  }

  Future<void> _runExport(Future<void> Function() action) async {
    if (_busy) return;
    final strings = context.s;
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted) showAppSnackBar(context, strings.t('export_failed'), type: AppSnackType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportProductsExcel() => _runExport(() async {
        final strings = context.s;
        final branchId = context.read<BranchState>().currentBranchId;
        final productRepo = context.read<ProductRepository>();
        final files = context.read<ExportFileService>();
        final products = await productRepo.list(branchId: branchId);
        final stamp = files.timestamp();
        await _saveExport('products_$stamp.xlsx', buildProductsExcel(products, strings));
      });

  Future<void> _exportSubscribersExcel() => _runExport(() async {
        final strings = context.s;
        final branchId = context.read<BranchState>().currentBranchId;
        final subscriberRepo = context.read<SubscriberRepository>();
        final files = context.read<ExportFileService>();
        final subs = await subscriberRepo.list(branchId: branchId);
        final stamp = files.timestamp();
        await _saveExport('subscribers_$stamp.xlsx', buildSubscribersExcel(subs, strings));
      });

  Future<void> _exportSalesExcel() => _runExport(() async {
        final strings = context.s;
        final salesRepo = context.read<SalesRepository>();
        final files = context.read<ExportFileService>();
        final sales = await salesRepo.listSales(limit: 5000);
        final stamp = files.timestamp();
        await _saveExport('sales_$stamp.xlsx', buildSalesExcel(sales, strings));
      });

  Future<void> _exportFinancialPdf() => _runExport(() async {
        final strings = context.s;
        final salesRepo = context.read<SalesRepository>();
        final branchId = context.read<BranchState>().currentBranchId;
        final sales = await salesRepo.listSales(branchId: branchId, limit: 2000);
        final items = await salesRepo.listAllItems();
        final purchases = await salesRepo.totalPurchasesCost();
        final storeName = await _storeName(strings);
        final files = context.read<ExportFileService>();
        final bytes = await buildFinancialReportPdf(
          strings: strings,
          storeName: storeName,
          periodLabel: strings.t('all_time'),
          summary: buildReportSummary(sales),
          purchases: purchases,
          sales: sales,
          items: items,
        );
        final stamp = files.timestamp();
        await _saveExport('financial_report_$stamp.pdf', bytes);
      });

  Future<void> _exportDebtsPdf() => _runExport(() async {
        final strings = context.s;
        final branchId = context.read<BranchState>().currentBranchId;
        final subscriberRepo = context.read<SubscriberRepository>();
        final files = context.read<ExportFileService>();
        final storeName = await _storeName(strings);
        final subscribers = await subscriberRepo.list(branchId: branchId);
        final risks = rankDebtRisk(subscribers);
        var total = 0.0;
        for (final subscriber in subscribers) {
          total += subscriber.debts;
        }
        final bytes = await buildDebtsReportPdf(
          strings: strings,
          storeName: storeName,
          debts: risks,
          totalDebts: total,
        );
        final stamp = files.timestamp();
        await _saveExport('debts_$stamp.pdf', bytes);
      });

  Future<void> _exportSubscribersPdf() => _runExport(() async {
        final strings = context.s;
        final branchId = context.read<BranchState>().currentBranchId;
        final subscriberRepo = context.read<SubscriberRepository>();
        final files = context.read<ExportFileService>();
        final storeName = await _storeName(strings);
        final subscribers = await subscriberRepo.list(branchId: branchId);
        final bytes = await buildSubscribersReportPdf(
          strings: strings,
          storeName: storeName,
          subscribers: subscribers,
        );
        final stamp = files.timestamp();
        await _saveExport('subscribers_$stamp.pdf', bytes);
      });

  Future<void> _printLabel(Product product) async {
    final strings = context.s;
    final error = await context.read<PrinterService>().printQrLabel(
          title: product.name,
          subtitle: Formatters.money(product.sellPrice),
          qrData: product.barcode?.isNotEmpty == true ? product.barcode! : 'PRD:${product.id}',
        );
    if (!mounted) return;
    showAppSnackBar(
      context,
      error == null
          ? strings.t('pos_receipt_done')
          : (printerMessage(strings, error) ?? strings.t('printer_connection_failed')),
      type: error == null ? AppSnackType.success : AppSnackType.warning,
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final settings = context.watch<AppSettingsState>();
    Product? selectedProduct;
    for (final p in _products) {
      if (p.id == _selectedProductId) selectedProduct = p;
    }
    return ListView(
      padding: AppSpacing.pagePadding,
      children: <Widget>[
        SectionHeader(
          title: relayText(strings, 'relay_title'),
          icon: Icons.cell_tower_outlined,
        ),
        const SizedBox(height: AppSpacing.sm),
        const RelaySettingsCard(),
        const SizedBox(height: AppSpacing.xl),
        if (isDesktopPlatform) ...<Widget>[
          SectionHeader(title: lanText(strings, 'lan_title'), icon: Icons.wifi_tethering),
          const SizedBox(height: AppSpacing.sm),
          const LanSettingsCard(),
          const SizedBox(height: AppSpacing.xl),
        ] else ...<Widget>[
          const ServerAppNoticeCard(),
          const SizedBox(height: AppSpacing.xl),
        ],
        SectionHeader(title: strings.t('tools_backup_title'), icon: Icons.backup_outlined),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(strings.t('tools_backup_desc'), style: TextStyle(color: colors.muted)),
              const SizedBox(height: AppSpacing.md),
              AppPrimaryButton(
                label: strings.t('tools_backup_create'),
                icon: Icons.download_outlined,
                loading: _busy,
                onPressed: _createBackup,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        SectionHeader(title: strings.t('tools_restore_title'), icon: Icons.restore),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(strings.t('tools_restore_desc'), style: TextStyle(color: colors.muted)),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _restoreController,
                maxLines: 4,
                decoration: InputDecoration(hintText: strings.t('tools_restore_hint')),
              ),
              const SizedBox(height: AppSpacing.md),
              AppSecondaryButton(
                label: strings.t('tools_restore_action'),
                icon: Icons.upload_outlined,
                onPressed: _busy ? null : _restore,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        SectionHeader(title: strings.t('tools_export_title'), icon: Icons.table_chart_outlined),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(strings.t('tools_export_desc'), style: TextStyle(color: colors.muted)),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: <Widget>[
                  AppSecondaryButton(label: strings.t('tools_csv_products'), icon: Icons.inventory_2_outlined, onPressed: _exportProductsCsv),
                  AppSecondaryButton(label: strings.t('tools_csv_subscribers'), icon: Icons.people_outline, onPressed: _exportSubscribersCsv),
                  AppSecondaryButton(label: strings.t('tools_csv_sales'), icon: Icons.receipt_long_outlined, onPressed: _exportSalesCsv),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        SectionHeader(title: strings.t('tools_files_title'), icon: Icons.folder_copy_outlined),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(strings.t('tools_files_desc'), style: TextStyle(color: colors.muted)),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: <Widget>[
                  AppSecondaryButton(label: strings.t('export_pdf_financial'), icon: Icons.picture_as_pdf_outlined, onPressed: _busy ? null : _exportFinancialPdf),
                  AppSecondaryButton(label: strings.t('export_pdf_debts'), icon: Icons.picture_as_pdf_outlined, onPressed: _busy ? null : _exportDebtsPdf),
                  AppSecondaryButton(label: strings.t('export_pdf_subscribers'), icon: Icons.picture_as_pdf_outlined, onPressed: _busy ? null : _exportSubscribersPdf),
                  AppSecondaryButton(label: strings.t('export_excel_products'), icon: Icons.grid_on_outlined, onPressed: _busy ? null : _exportProductsExcel),
                  AppSecondaryButton(label: strings.t('export_excel_subscribers'), icon: Icons.grid_on_outlined, onPressed: _busy ? null : _exportSubscribersExcel),
                  AppSecondaryButton(label: strings.t('export_excel_sales'), icon: Icons.grid_on_outlined, onPressed: _busy ? null : _exportSalesExcel),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        SectionHeader(title: strings.t('printer_title'), icon: Icons.print_outlined),
        const SizedBox(height: AppSpacing.sm),
        const PrinterSettingsCard(),
        const SizedBox(height: AppSpacing.xl),
        SectionHeader(title: strings.t('tools_barcode_title'), icon: Icons.qr_code_2),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(strings.t('tools_barcode_desc'), style: TextStyle(color: colors.muted)),
              const SizedBox(height: AppSpacing.md),
              if (_products.isEmpty)
                Text(strings.t('no_products'))
              else ...<Widget>[
                AppDropdownField<int>(
                  value: _selectedProductId,
                  label: settings.term(strings, 'product_name'),
                  icon: Icons.inventory_2_outlined,
                  items: <DropdownMenuItem<int>>[
                    for (final p in _products.where((p) => p.id != null))
                      DropdownMenuItem<int>(value: p.id, child: Text(p.name)),
                  ],
                  onChanged: (value) => setState(() => _selectedProductId = value),
                ),
                const SizedBox(height: AppSpacing.md),
                if (selectedProduct != null) ...<Widget>[
                  Center(
                    child: QrCodeView(
                      data: selectedProduct.barcode?.isNotEmpty == true
                          ? selectedProduct.barcode!
                          : 'PRD:${selectedProduct.id}',
                      size: 150,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Center(
                    child: Text(
                      '${selectedProduct.name} • ${Formatters.money(selectedProduct.sellPrice)}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppPrimaryButton(
                    label: strings.t('print'),
                    icon: Icons.print_outlined,
                    onPressed: () => _printLabel(selectedProduct!),
                  ),
                ],
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),
      ],
    );
  }
}
