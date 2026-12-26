import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/data_exception.dart';
import '../../data/repositories/product_repository.dart';
import '../../data/repositories/sales_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../l10n/store_strings.dart';
import '../../models/product.dart';
import '../../services/cloud/cloud_account_service.dart';
import '../../services/store/store_config.dart';
import '../../services/store/store_service.dart';
import '../../state/branch_state.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/payment_method_dialog.dart';
import '../../widgets/qr_view.dart';
import '../../widgets/surface_card.dart';
import '../cloud_account_screen.dart';

/// المتجر الأونلاين: نشر الأصناف برابط للعملاء، واستلام طلباتهم وتسليمها بفاتورة.
class OnlineStoreScreen extends StatefulWidget {
  const OnlineStoreScreen({super.key});

  @override
  State<OnlineStoreScreen> createState() => _OnlineStoreScreenState();
}

class _OnlineStoreScreenState extends State<OnlineStoreScreen> {
  StoreService? _service;
  StoreProfile _profile = const StoreProfile();
  List<OnlineOrder> _orders = const <OnlineOrder>[];
  String _filter = 'new';
  bool _busy = false;

  final _slug = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _currency = TextEditingController();
  bool _enabled = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _init());
  }

  @override
  void dispose() {
    for (final c in <TextEditingController>[_slug, _name, _phone, _currency]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _init() async {
    final cloud = context.read<CloudAccountService>();
    if (!cloud.isSignedIn || kStorefrontUrl.isEmpty) {
      setState(() {});
      return;
    }
    final service = StoreService(
      api: AppwriteStoreApi(cloud.client),
      shop: cloud.teamId,
      settings: context.read<SettingsRepository>(),
      products: context.read<ProductRepository>(),
      sales: context.read<SalesRepository>(),
    );
    final profile = await service.loadProfile();
    if (!mounted) return;
    setState(() {
      _service = service;
      _profile = profile;
      _slug.text = profile.slug;
      _name.text = profile.name.isEmpty ? cloud.teamName : profile.name;
      _phone.text = profile.phone;
      _currency.text = profile.currency;
      _enabled = profile.enabled;
    });
    if (profile.isPublished) await _loadOrders();
  }

  Future<void> _guard(Future<void> Function() body) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await body();
    } on StoreException catch (e) {
      if (mounted) showAppSnackBar(context, storeError(e.code), type: AppSnackType.error);
    } on DataException catch (e) {
      if (mounted) showAppSnackBar(context, e.message, type: AppSnackType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadOrders() async {
    final service = _service;
    if (service == null) return;
    final all = await service.orders();
    if (mounted) setState(() => _orders = all);
    try {
      await service.refreshViews(DateTime.now());
    } catch (_) {}
  }

  String get _link => '$kStorefrontUrl/?s=${_profile.slug}';

  Future<void> _publish() => _guard(() async {
        final next = StoreProfile(
          slug: _slug.text.trim().toLowerCase(),
          name: _name.text.trim(),
          phone: _phone.text.trim(),
          currency: _currency.text.trim(),
          enabled: _enabled,
        );
        final n = await _service!.publish(next, branchId: context.read<BranchState>().currentBranchId);
        final saved = await _service!.loadProfile();
        if (!mounted) return;
        setState(() => _profile = saved);
        showAppSnackBar(context, stt('st_published', <String, Object>{'n': n}), type: AppSnackType.success);
      });

  Future<void> _orderAction(OnlineOrder o, String action) async {
    final service = _service!;
    if (action == 'reject') {
      final ok = await showConfirmDialog(
        context,
        title: stt('st_reject'),
        message: stt('st_reject_confirm'),
        confirmLabel: stt('st_reject'),
        cancelLabel: stt('st_back'),
      );
      if (!ok) return;
    }
    String? method;
    if (action == 'deliver') {
      method = await showPaymentMethodDialog(context, hasCustomer: false);
      if (method == null) return;
    }
    if (!mounted) return;
    final branchId = context.read<BranchState>().currentBranchId;
    await _guard(() async {
      switch (action) {
        case 'accept':
          await service.accept(o);
        case 'reject':
          await service.reject(o);
        case 'deliver':
          final sale = await service.deliver(o, paymentMethod: method!, branchId: branchId);
          if (mounted) {
            showAppSnackBar(context, stt('st_delivered_ok', <String, Object>{'no': sale.invoiceNumber}), type: AppSnackType.success);
          }
      }
      await _loadOrders();
    });
  }

  @override
  Widget build(BuildContext context) {
    final cloud = context.watch<CloudAccountService>();
    if (!cloud.isSignedIn) {
      return _message(stt('st_needs_account'), action: FilledButton(
        onPressed: () async {
          await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CloudAccountScreen()));
          if (mounted) _init();
        },
        child: Text(stt('st_open_account')),
      ));
    }
    if (kStorefrontUrl.isEmpty) return _message(stt('st_not_ready'));
    if (_service == null) return Scaffold(appBar: AppBar(title: Text(stt('st_title'))), body: const Center(child: CircularProgressIndicator()));
    return DefaultTabController(
      length: 2,
      initialIndex: _profile.isPublished ? 0 : 1,
      child: Scaffold(
        appBar: AppBar(
          title: Text(stt('st_title')),
          actions: <Widget>[
            IconButton(tooltip: stt('st_refresh'), icon: const Icon(Icons.refresh), onPressed: _busy ? null : () => _guard(_loadOrders)),
          ],
          bottom: TabBar(tabs: <Widget>[Tab(text: stt('st_tab_orders')), Tab(text: stt('st_tab_settings'))]),
        ),
        body: Column(
          children: <Widget>[
            if (_busy) const LinearProgressIndicator(),
            Expanded(child: TabBarView(children: <Widget>[_ordersTab(context), _settingsTab(context)])),
          ],
        ),
      ),
    );
  }

  Widget _message(String text, {Widget? action}) => Scaffold(
        appBar: AppBar(title: Text(stt('st_title'))),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
              Text(text, textAlign: TextAlign.center),
              if (action != null) ...<Widget>[const SizedBox(height: AppSpacing.md), action],
            ]),
          ),
        ),
      );

  Widget _ordersTab(BuildContext context) {
    final theme = Theme.of(context);
    final shown = _orders.where((o) => switch (_filter) {
          'new' => o.status == 'new',
          'accepted' => o.status == 'accepted',
          _ => !o.isOpen,
        });
    return RefreshIndicator(
      onRefresh: () => _guard(_loadOrders),
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: <Widget>[
          Wrap(
            spacing: AppSpacing.xs,
            children: <Widget>[
              for (final f in <String>['new', 'accepted', 'done'])
                ChoiceChip(label: Text(stt('st_filter_$f')), selected: _filter == f, onSelected: (_) => setState(() => _filter = f)),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (shown.isEmpty)
            Padding(padding: const EdgeInsets.all(AppSpacing.xxl), child: Center(child: Text(stt('st_no_orders'))))
          else
            for (final o in shown)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(child: Text('${o.orderNo} · ${o.customer}', style: theme.textTheme.titleSmall)),
                          Text(stt('st_status_${o.status}'), style: theme.textTheme.labelMedium),
                        ],
                      ),
                      Text('${o.phone} · ${Formatters.dateTime(o.createdAt)}', style: theme.textTheme.bodySmall),
                      if (o.address.isNotEmpty) Text(stt('st_address', <String, Object>{'a': o.address}), style: theme.textTheme.bodySmall),
                      if (o.note.isNotEmpty) Text(stt('st_note', <String, Object>{'n': o.note}), style: theme.textTheme.bodySmall),
                      const SizedBox(height: AppSpacing.xs),
                      for (final l in o.lines)
                        Text('${Formatters.number(l.qty)} × ${l.name} · ${Formatters.money(l.total)}', style: theme.textTheme.bodyMedium),
                      const SizedBox(height: AppSpacing.xs),
                      Text(Formatters.money(o.total), style: theme.textTheme.titleMedium?.copyWith(color: AppColors.of(context).success)),
                      if (o.isOpen)
                        Wrap(
                          spacing: AppSpacing.sm,
                          children: <Widget>[
                            if (o.status == 'new') OutlinedButton(onPressed: _busy ? null : () => _orderAction(o, 'accept'), child: Text(stt('st_accept'))),
                            FilledButton(onPressed: _busy ? null : () => _orderAction(o, 'deliver'), child: Text(stt('st_deliver'))),
                            TextButton(onPressed: _busy ? null : () => _orderAction(o, 'reject'), child: Text(stt('st_reject'))),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Widget _settingsTab(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: <Widget>[
        if (_profile.isPublished) ...<Widget>[
          SurfaceCard(
            child: Column(
              children: <Widget>[
                Text(stt('st_link'), style: theme.textTheme.titleSmall),
                const SizedBox(height: AppSpacing.sm),
                QrCodeView(data: _link, size: 180),
                const SizedBox(height: AppSpacing.sm),
                SelectableText(_link, textAlign: TextAlign.center),
                Wrap(
                  spacing: AppSpacing.sm,
                  alignment: WrapAlignment.center,
                  children: <Widget>[
                    TextButton.icon(
                      icon: const Icon(Icons.copy),
                      label: Text(stt('st_copy')),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: _link));
                        if (context.mounted) showAppSnackBar(context, stt('st_copied'), type: AppSnackType.success);
                      },
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.share),
                      label: Text(stt('st_share')),
                      onPressed: () => Share.share(_link),
                    ),
                  ],
                ),
                if (_profile.publishedAt != null)
                  Text(stt('st_published_at', <String, Object>{'date': Formatters.dateTime(_profile.publishedAt)}), style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        TextField(controller: _name, decoration: InputDecoration(labelText: stt('st_name'))),
        TextField(
          controller: _slug,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: InputDecoration(labelText: stt('st_slug')),
        ),
        TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: stt('st_phone'))),
        TextField(controller: _currency, decoration: InputDecoration(labelText: stt('st_currency'))),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(stt('st_enabled')),
          value: _enabled,
          onChanged: (v) => setState(() => _enabled = v),
        ),
        Text(stt('st_publish_hint'), style: theme.textTheme.bodySmall),
        const SizedBox(height: AppSpacing.sm),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const _StoreItemsPage())),
          icon: const Icon(Icons.checklist),
          label: Text(stt('st_pick_items')),
        ),
        const SizedBox(height: AppSpacing.md),
        FilledButton.icon(onPressed: _busy ? null : _publish, icon: const Icon(Icons.cloud_upload_outlined), label: Text(stt('st_publish'))),
      ],
    );
  }
}

/// اختيار الأصناف اللي تظهر في المتجر. الأدوية مخفية لحد ما المحل يختارها،
/// ودواء الروشتة ما بيظهرش للبيع أبدًا.
class _StoreItemsPage extends StatefulWidget {
  const _StoreItemsPage();

  @override
  State<_StoreItemsPage> createState() => _StoreItemsPageState();
}

class _StoreItemsPageState extends State<_StoreItemsPage> {
  List<Product> _items = const <Product>[];
  String _search = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await context.read<ProductRepository>().list(branchId: context.read<BranchState>().currentBranchId);
    if (mounted) setState(() => _items = list.where((p) => p.sellPrice > 0).toList());
  }

  @override
  Widget build(BuildContext context) {
    final t = _search.trim().toLowerCase();
    final list = _items.where((p) => t.isEmpty || p.name.toLowerCase().contains(t)).toList();
    return Scaffold(
      appBar: AppBar(title: Text(stt('st_pick_items'))),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: <Widget>[
          Text(stt('st_pick_items_hint'), style: Theme.of(context).textTheme.bodySmall),
          TextField(
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), labelText: stt('st_search_items')),
            onChanged: (v) => setState(() => _search = v),
          ),
          for (final p in list)
            SwitchListTile(
              value: p.publishOnline,
              title: Text(p.name),
              subtitle: Text(
                p.requiresPrescription
                    ? stt('st_item_rx')
                    : (p.isMedicine && p.onlineVisible == null ? stt('st_item_medicine_hidden') : Formatters.money(p.sellPrice)),
              ),
              onChanged: p.requiresPrescription
                  ? null
                  : (v) async {
                      await context.read<ProductRepository>().setOnlineVisible(p.id!, v);
                      await _load();
                    },
            ),
        ],
      ),
    );
  }
}
