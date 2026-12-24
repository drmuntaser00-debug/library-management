import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/product_repository.dart';
import '../data/repositories/sales_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/announcements/order_announcer.dart';
import '../services/export/export_file_service.dart';
import '../services/integrations/accounting_export.dart';
import '../services/integrations/delivery_hooks.dart';
import '../services/integrations/integration_hooks.dart';
import '../services/lan/lan_discovery.dart';
import '../services/printing/label_printer.dart';
import '../services/printing/printer_service.dart';
import '../state/branch_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/section_header.dart';
import 'accounting/accounting_screen.dart';
import 'attendance_screen.dart';
import 'customer_display_screen.dart';
import 'kiosk_screen.dart';
import 'waiter_mode_screen.dart';

/// مركز الإضافات: كل التشغيل الحديث في مكان واحد.
class ErpSettingsScreen extends StatefulWidget {
  const ErpSettingsScreen({super.key});

  @override
  State<ErpSettingsScreen> createState() => _ErpSettingsScreenState();
}

class _ErpSettingsScreenState extends State<ErpSettingsScreen> {
  final LanDiscoveryService _discovery = LanDiscoveryService.instance;
  bool _busy = false;
  bool _whatsapp = false;
  bool _eInvoice = false;
  bool _instapay = false;
  bool _meeza = false;
  String? _myIp;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final all = await context.read<SettingsRepository>().getAll();
      final flags = IntegrationFlags.fromSettings(all);
      final ip = await _discovery.localIp();
      if (!mounted) return;
      setState(() {
        _whatsapp = flags.whatsapp;
        _eInvoice = flags.eInvoice;
        _instapay = flags.instapay;
        _meeza = flags.meeza;
        _myIp = ip;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveFlags() async {
    final strings = context.s;
    try {
      await context.read<SettingsRepository>().setValues(<String, String>{
        integrationSettingKeys['whatsapp']!: _whatsapp ? '1' : '0',
        integrationSettingKeys['einvoice']!: _eInvoice ? '1' : '0',
        integrationSettingKeys['instapay']!: _instapay ? '1' : '0',
        integrationSettingKeys['meeza']!: _meeza ? '1' : '0',
      });
      if (!mounted) return;
      showAppSnackBar(context, strings.t('settings_saved'), type: AppSnackType.success);
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  Future<void> _toggleDiscovery() async {
    final strings = context.s;
    setState(() => _busy = true);
    try {
      if (_discovery.isRunning) {
        await _discovery.stop();
      } else {
        final name = await context
            .read<SettingsRepository>()
            .getString('app_name', fallback: strings.t('app_name'));
        final ok = await _discovery.start(name: name, port: 8080, role: 'server');
        if (!ok && mounted) {
          showAppSnackBar(
            context,
            'تعذر بدء البث المحلي. تأكد من صلاحية الشبكة المحلية.',
            type: AppSnackType.warning,
          );
        }
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        await _load();
      }
    }
  }

  Future<void> _printTags() async {
    final strings = context.s;
    final branchId = context.read<BranchState>().currentBranchId;
    final products = await context.read<ProductRepository>().list(branchId: branchId);
    if (!mounted) return;
    if (products.isEmpty) {
      showAppSnackBar(context, 'لا توجد أصناف لطباعة ملصقاتها', type: AppSnackType.warning);
      return;
    }
    Product selected = products.first;
    var copies = 1;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('طباعة ملصق سعر'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              DropdownButtonFormField<Product>(
                value: selected,
                isExpanded: true,
                items: <DropdownMenuItem<Product>>[
                  for (final product in products)
                    DropdownMenuItem<Product>(value: product, child: Text(product.name)),
                ],
                onChanged: (value) => setDialogState(() => selected = value ?? selected),
                decoration: const InputDecoration(labelText: 'الصنف'),
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                initialValue: '1',
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'عدد النسخ'),
                onChanged: (value) => copies = int.tryParse(value.trim()) ?? 1,
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(strings.t('cancel'))),
            ElevatedButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(strings.t('print'))),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final storeName = await context
        .read<SettingsRepository>()
        .getString('app_name', fallback: strings.t('app_name'));
    final error = await LabelPrinter(context.read<PrinterService>()).printPriceTags(
      product: selected,
      storeName: storeName,
      copies: copies,
    );
    if (!mounted) return;
    showAppSnackBar(
      context,
      error == null ? 'تم إرسال الملصقات للطابعة' : 'تعذر الطباعة: $error',
      type: error == null ? AppSnackType.success : AppSnackType.warning,
    );
  }

  Future<void> _exportAccounting() async {
    final strings = context.s;
    setState(() => _busy = true);
    try {
      final branchId = context.read<BranchState>().currentBranchId;
      final repo = context.read<SalesRepository>();
      final sales = await repo.listSales(branchId: branchId, limit: 5000, completedOnly: true);
      final items = await repo.listAllItems(branchId: branchId, completedOnly: true);
      final csv = AccountingExport.salesCsv(sales, items);
      final files = context.read<ExportFileService>();
      final path = await files.saveBytes(
        fileName: 'accounting_${files.timestamp()}.csv',
        bytes: csv.codeUnits,
      );
      if (!mounted) return;
      showAppSnackBar(context, 'تم التصدير: $path', type: AppSnackType.success);
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _entry({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final colors = AppColors.of(context);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: colors.info),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
      trailing: const Icon(Icons.chevron_left),
      onTap: onTap,
    );
  }

  Widget _flagTile({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) =>
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
        value: value,
        onChanged: onChanged,
      );

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final peers = _discovery.peers;
    return Scaffold(
      appBar: AppBar(
        title: const Text('إضافات التشغيل'),
        actions: <Widget>[
          IconButton(
            tooltip: strings.t('close'),
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: AppSpacing.pagePadding,
              children: <Widget>[
                SectionHeader(title: 'أوضاع تشغيل', icon: Icons.tune),
                const SizedBox(height: AppSpacing.sm),
                AppCard(
                  child: Column(
                    children: <Widget>[
                      _entry(
                        icon: Icons.account_balance_wallet_outlined,
                        title: 'الحسابات',
                        subtitle: 'مصروفات، مرتبات باعتماد المالية، رأس مال، قائمة الدخل، والكاش',
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(builder: (_) => const AccountingScreen()),
                        ),
                      ),
                      _entry(
                        icon: Icons.storefront_outlined,
                        title: 'وضع الكشك (خدمة ذاتية)',
                        subtitle: 'شاشة يطلب منها الزبون بنفسه وتذهب للمطبخ/الكاشير',
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(builder: (_) => const KioskScreen()),
                        ),
                      ),
                      _entry(
                        icon: Icons.room_service_outlined,
                        title: 'وضع الويتر',
                        subtitle: 'طاولات وطلبية سريعة من موبايل الويتر',
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(builder: (_) => const WaiterModeScreen()),
                        ),
                      ),
                      _entry(
                        icon: Icons.monitor_outlined,
                        title: 'شاشة الزبون على الكاشير',
                        subtitle: 'الفاتورة تظهر لحظياً على تابلت/شاشة أمام الزبون',
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(builder: (_) => const CustomerDisplayScreen()),
                        ),
                      ),
                      _entry(
                        icon: Icons.fingerprint,
                        title: 'الحضور والانصراف',
                        subtitle: 'بصمة/وجه الموظفين وساعات العمل اليومية',
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(builder: (_) => const AttendanceScreen()),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                SectionHeader(title: 'الطباعة والملصقات', icon: Icons.print_outlined),
                const SizedBox(height: AppSpacing.sm),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text(
                        'طباعة ملصق سعر/باركود على طابعة ESC/POS، وفتح درج النقود عند البيع النقدي.',
                        style: TextStyle(color: colors.muted, fontSize: 12),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: <Widget>[
                          ElevatedButton.icon(
                            onPressed: _printTags,
                            icon: const Icon(Icons.local_offer_outlined),
                            label: const Text('ملصق سعر'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () async {
                              final error = await LabelPrinter(context.read<PrinterService>()).openCashDrawer();
                              if (!mounted) return;
                              showAppSnackBar(
                                context,
                                error == null ? 'تم إرسال أمر فتح الدرج' : 'تعذر: $error',
                                type: error == null ? AppSnackType.success : AppSnackType.warning,
                              );
                            },
                            icon: const Icon(Icons.point_of_sale_outlined),
                            label: const Text('فتح درج النقود'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => OrderAnnouncer.instance.announce('تجربة إعلان رقم الطلب'),
                            icon: const Icon(Icons.record_voice_over_outlined),
                            label: const Text('تجربة الصوت'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                SectionHeader(title: 'اكتشاف الأجهزة تلقائياً', icon: Icons.wifi_tethering),
                const SizedBox(height: AppSpacing.sm),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text(
                        'بث محلي (UDP) يعرّف موبايلات الويتر والطابعة على الخادم بدون كتابة IP.',
                        style: TextStyle(color: colors.muted),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text('عنوان الجهاز: ${_myIp ?? '-'}'),
                      Text(
                        _discovery.isRunning
                            ? 'البث يعمل — أجهزة مكتشفة: ${peers.length}'
                            : 'البث متوقف',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: <Widget>[
                          ElevatedButton.icon(
                            onPressed: _busy ? null : _toggleDiscovery,
                            icon: Icon(_discovery.isRunning ? Icons.stop : Icons.play_arrow),
                            label: Text(_discovery.isRunning ? 'إيقاف البث' : 'بدء البث'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _load,
                            icon: const Icon(Icons.refresh),
                            label: Text(strings.t('refresh')),
                          ),
                        ],
                      ),
                      if (peers.isNotEmpty) ...<Widget>[
                        const Divider(height: AppSpacing.lg),
                        for (final peer in peers)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              peer.role == 'server' ? Icons.dns_outlined : Icons.devices_other,
                              color: colors.info,
                            ),
                            title: Text(peer.name),
                            subtitle: Text('${peer.host}:${peer.port} • ${peer.role}'),
                          ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                SectionHeader(title: 'الميزان ومنتجات الوزن', icon: Icons.scale_outlined),
                const SizedBox(height: AppSpacing.sm),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text(
                        'الأصناف بوحدة كجم/جرام/لتر تُباع بالوزن: الكاشير يدخل الوزن أو يقرأ باركود الميزان (PLU + الوزن).',
                        style: TextStyle(color: colors.muted),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'واجهة ميزان بلوتوث/تسلسلي جاهزة (WeightScale) وتُفعّل عند إضافة نمط الاتصال.',
                        style: TextStyle(color: colors.muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                SectionHeader(title: 'تصدير محاسبي', icon: Icons.table_view_outlined),
                const SizedBox(height: AppSpacing.sm),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text(
                        'تصدير المبيعات CSV لبرنامج المحاسبة، وقيود يومية جاهزة (مدين/دائن) وحمولة JSON لربط API.',
                        style: TextStyle(color: colors.muted, fontSize: 12),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      ElevatedButton.icon(
                        onPressed: _busy ? null : _exportAccounting,
                        icon: const Icon(Icons.download_outlined),
                        label: const Text('تصدير CSV'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                SectionHeader(title: 'تكاملات تحتاج إنترنت', icon: Icons.cloud_outlined),
                const SizedBox(height: AppSpacing.sm),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      _flagTile(
                        title: 'واتساب بزنس (رسالة فاتورة)',
                        subtitle: integrationPlaceholderAr[IntegrationChannel.whatsapp]!,
                        value: _whatsapp,
                        onChanged: (value) => setState(() => _whatsapp = value),
                      ),
                      _flagTile(
                        title: 'الفاتورة الإلكترونية المصرية',
                        subtitle: integrationPlaceholderAr[IntegrationChannel.eInvoice]!,
                        value: _eInvoice,
                        onChanged: (value) => setState(() => _eInvoice = value),
                      ),
                      _flagTile(
                        title: 'إنستا باي (رابط دفع)',
                        subtitle: integrationPlaceholderAr[IntegrationChannel.instapay]!,
                        value: _instapay,
                        onChanged: (value) => setState(() => _instapay = value),
                      ),
                      _flagTile(
                        title: 'ميزة (طلب دفع)',
                        subtitle: integrationPlaceholderAr[IntegrationChannel.meeza]!,
                        value: _meeza,
                        onChanged: (value) => setState(() => _meeza = value),
                      ),
                      const Divider(height: AppSpacing.lg),
                      for (final platform in DeliveryPlatform.values)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.delivery_dining_outlined, size: 20),
                          title: Text(deliveryPlatformKeys[platform]!),
                          subtitle: Text(
                            deliveryPlaceholderAr[platform]!,
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ),
                      const SizedBox(height: AppSpacing.sm),
                      ElevatedButton.icon(
                        onPressed: _saveFlags,
                        icon: const Icon(Icons.save_outlined),
                        label: Text(strings.t('save')),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xxl),
              ],
            ),
    );
  }
}
