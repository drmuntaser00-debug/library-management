import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/product_repository.dart';
import '../data/repositories/sales_repository.dart';
import '../data/repositories/subscriber_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/extra_strings.dart';
import '../l10n/saas_strings.dart';
import '../models/models.dart';
import '../services/analytics/fuzzy_search.dart';
import '../state/branch_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import '../widgets/app_card.dart';
import '../widgets/app_search_field.dart';
import '../widgets/empty_state.dart';
import '../widgets/loading_state.dart';
import '../widgets/section_header.dart';
import 'add_subscriber_screen.dart';

/// البحث الشامل: منتجات وعملاء وفواتير ومديونيات في شاشة واحدة بنتائج مجمعة.
class GlobalSearchScreen extends StatefulWidget {
  const GlobalSearchScreen({super.key});

  @override
  State<GlobalSearchScreen> createState() => _GlobalSearchScreenState();
}

class _GlobalSearchScreenState extends State<GlobalSearchScreen> {
  final TextEditingController _controller = TextEditingController();
  bool _loading = true;
  String _query = '';
  List<Product> _products = <Product>[];
  List<Subscriber> _subscribers = <Subscriber>[];
  List<Sale> _sales = <Sale>[];
  Map<int, String> _saleItemNames = <int, String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final branchId = context.read<BranchState>().currentBranchId;
      final products = await context.read<ProductRepository>().list(branchId: branchId);
      final subscribers = await context.read<SubscriberRepository>().list(branchId: branchId);
      final salesRepo = context.read<SalesRepository>();
      final sales = await salesRepo.listSales(branchId: branchId, limit: 500);
      final items = await salesRepo.listAllItems();
      final names = <int, String>{};
      for (final item in items) {
        final existing = names[item.saleId];
        names[item.saleId] = existing == null ? item.productName : '$existing ${item.productName}';
      }
      if (!mounted) return;
      setState(() {
        _products = products;
        _subscribers = subscribers;
        _sales = sales;
        _saleItemNames = names;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Product> get _matchedProducts {
    if (_query.trim().isEmpty) return <Product>[];
    return filterByFuzzy<Product>(
      _products,
      _query,
      (p) => '${p.name} ${p.barcode ?? ''} ${p.category ?? ''}',
      threshold: 40,
    );
  }

  List<Subscriber> get _matchedSubscribers {
    if (_query.trim().isEmpty) return <Subscriber>[];
    return filterByFuzzy<Subscriber>(
      _subscribers,
      _query,
      (s) => '${s.name} ${s.phone ?? ''}',
      threshold: 45,
    );
  }

  List<Subscriber> get _matchedDebtors {
    if (_query.trim().isEmpty) return <Subscriber>[];
    final debtors = _subscribers.where((s) => s.debts > 0).toList();
    return filterByFuzzy<Subscriber>(
      debtors,
      _query,
      (s) => '${s.name} ${s.phone ?? ''}',
      threshold: 45,
    );
  }

  List<Sale> get _matchedSales {
    if (_query.trim().isEmpty) return <Sale>[];
    return filterByFuzzy<Sale>(
      _sales,
      _query,
      (s) =>
          '${s.invoiceNumber} ${s.customerName ?? ''} ${Formatters.date(s.saleDate)} ${_saleItemNames[s.id] ?? ''}',
      threshold: 50,
    ).take(30).toList();
  }

  Future<void> _openProduct(Product product) async {
    final strings = context.s;
    final colors = AppColors.of(context);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(product.name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('${strings.t('sell_price')}: ${Formatters.money(product.sellPrice)}'),
            if ((product.barcode ?? '').isNotEmpty)
              Text('${strings.t('barcode')}: ${product.barcode}'),
            if ((product.category ?? '').isNotEmpty)
              Text('${strings.t('category')}: ${product.category}'),
            Text(
              strings.f('available_qty', <String, Object>{'qty': product.stock.toStringAsFixed(0)}),
              style: TextStyle(color: colors.muted),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(strings.t('close')),
          ),
        ],
      ),
    );
  }

  Future<void> _openSubscriber(Subscriber subscriber) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => AddSubscriberScreen(client: subscriber)),
    );
    if (saved == true) await _load();
  }

  Future<void> _openSale(Sale sale) async {
    final strings = context.s;
    final id = sale.id;
    final items = id == null
        ? <SaleItem>[]
        : await context.read<SalesRepository>().itemsForSale(id);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('#${sale.invoiceNumber}'),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(Formatters.dateTime(sale.saleDate)),
                if ((sale.customerName ?? '').isNotEmpty) Text(sale.customerName!),
                const Divider(height: 20),
                for (final item in items)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: <Widget>[
                        Expanded(child: Text(item.productName)),
                        Text('× ${item.quantity.toStringAsFixed(0)}'),
                        const SizedBox(width: AppSpacing.sm),
                        Text(Formatters.money(item.total)),
                      ],
                    ),
                  ),
                const Divider(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text(strings.t('total'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(
                      Formatters.money(sale.totalAmount),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(strings.t('close')),
          ),
        ],
      ),
    );
  }

  Widget _resultCard({
    required IconData icon,
    required Color color,
    required String title,
    String? subtitle,
    String? trailing,
    VoidCallback? onTap,
  }) {
    final colors = AppColors.of(context);
    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.md),
      onTap: onTap,
      child: Row(
        children: <Widget>[
          Icon(icon, color: color, size: 20),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                if (subtitle != null && subtitle.isNotEmpty)
                  Text(subtitle, style: TextStyle(color: colors.muted, fontSize: 12)),
              ],
            ),
          ),
          if (trailing != null)
            Text(trailing, style: TextStyle(fontWeight: FontWeight.w700, color: color)),
        ],
      ),
    );
  }

  Widget _results(AppStrings strings, AppColors colors) {
    if (_query.trim().isEmpty) {
      return Center(
        child: Padding(
          padding: AppSpacing.pagePadding,
          child: Text(
            extraText(strings, 'global_search_hint'),
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.muted),
          ),
        ),
      );
    }
    final products = _matchedProducts;
    final clients = _matchedSubscribers;
    final debtors = _matchedDebtors;
    final sales = _matchedSales;
    if (products.isEmpty && clients.isEmpty && debtors.isEmpty && sales.isEmpty) {
      return EmptyState(
        icon: Icons.search_off,
        title: extraText(strings, 'global_search_no_results'),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: AppSpacing.pagePadding,
        children: <Widget>[
          if (products.isNotEmpty) ...<Widget>[
            SectionHeader(
              title: extraText(strings, 'global_search_products'),
              icon: Icons.inventory_2_outlined,
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final product in products.take(20))
              _resultCard(
                icon: Icons.inventory_2_outlined,
                color: product.stock <= 0 ? colors.danger : colors.success,
                title: product.name,
                subtitle: (product.barcode ?? '').isNotEmpty ? product.barcode : product.category,
                trailing: Formatters.money(product.sellPrice),
                onTap: () => _openProduct(product),
              ),
            const SizedBox(height: AppSpacing.md),
          ],
          if (clients.isNotEmpty) ...<Widget>[
            SectionHeader(
              title: extraText(strings, 'global_search_clients'),
              icon: Icons.people_alt_outlined,
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final client in clients.take(20))
              _resultCard(
                icon: Icons.person_outline,
                color: colors.info,
                title: client.name,
                subtitle: client.phone,
                trailing: client.loyaltyPoints > 0
                    ? saasFormat(
                        strings,
                        'loyalty_points_short',
                        <String, Object>{'points': client.loyaltyPoints.toStringAsFixed(0)},
                      )
                    : null,
                onTap: () => _openSubscriber(client),
              ),
            const SizedBox(height: AppSpacing.md),
          ],
          if (debtors.isNotEmpty) ...<Widget>[
            SectionHeader(
              title: saasText(strings, 'global_search_debts'),
              icon: Icons.account_balance_wallet_outlined,
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final debtor in debtors.take(20))
              _resultCard(
                icon: Icons.account_balance_wallet_outlined,
                color: colors.danger,
                title: debtor.name,
                subtitle: debtor.phone,
                trailing: Formatters.money(debtor.debts),
                onTap: () => _openSubscriber(debtor),
              ),
            const SizedBox(height: AppSpacing.md),
          ],
          if (sales.isNotEmpty) ...<Widget>[
            SectionHeader(
              title: extraText(strings, 'global_search_sales'),
              icon: Icons.receipt_long_outlined,
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final sale in sales)
              _resultCard(
                icon: Icons.receipt_long_outlined,
                color: colors.info,
                title: '#${sale.invoiceNumber}',
                subtitle: <String>[
                  Formatters.date(sale.saleDate),
                  if ((sale.customerName ?? '').isNotEmpty) sale.customerName!,
                ].join(' • '),
                trailing: Formatters.money(sale.totalAmount),
                onTap: () => _openSale(sale),
              ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(extraText(strings, 'global_search_title'))),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: AppSearchField(
              controller: _controller,
              hint: extraText(strings, 'global_search_hint'),
              onChanged: (value) => setState(() => _query = value),
              onClear: () {
                _controller.clear();
                setState(() => _query = '');
              },
            ),
          ),
          Expanded(
            child: _loading
                ? LoadingState(message: strings.t('loading'))
                : _results(strings, colors),
          ),
        ],
      ),
    );
  }
}
