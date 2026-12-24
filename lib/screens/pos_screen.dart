import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/loyalty_repository.dart';
import '../data/repositories/product_repository.dart';
import '../data/repositories/restaurant_table_repository.dart';
import '../data/repositories/sales_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/repositories/subscriber_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/extra_strings.dart';
import '../l10n/saas_strings.dart';
import '../models/models.dart';
import '../services/analytics/fuzzy_search.dart';
import '../services/loyalty/loyalty_rules.dart';
import '../services/printing/printer_messages.dart';
import '../services/printing/printer_service.dart';
import '../services/printing/receipt_lines_builder.dart';
import '../services/scale/weight_scale.dart';
import '../state/app_settings_state.dart';
import '../state/branch_state.dart';
import '../state/financial_state_manager.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/barcode_input_field.dart';
import '../widgets/qr_view.dart';
import '../widgets/weight_entry_dialog.dart';

class _CartLine {
  _CartLine({required this.product, required this.quantity});
  final Product product;
  double quantity;
}

class PosScreen extends StatefulWidget {
  const PosScreen({super.key});

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  List<Product> _products = <Product>[];
  List<Subscriber> _subscribers = <Subscriber>[];
  List<RestaurantTable> _tables = <RestaurantTable>[];
  final List<_CartLine> _cart = <_CartLine>[];
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _barcodeController = TextEditingController();
  final TextEditingController _discountController = TextEditingController(text: '0');
  final TextEditingController _paidController = TextEditingController();
  int? _selectedSubscriberId;
  int? _tableId;
  String _orderType = 'dine_in';
  bool _tracksTables = false;
  bool _includeTax = true;
  bool _isLoading = true;
  bool _isSaving = false;
  double _taxRate = 15;
  String _paymentMethod = 'cash';
  String _category = 'all';
  String _query = '';
  LoyaltyRules _loyalty = LoyaltyRules.defaults;
  int _subscriberPoints = 0;
  bool _redeemPoints = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _barcodeController.dispose();
    _discountController.dispose();
    _paidController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final branchId = context.read<BranchState>().currentBranchId;
      final tracksTables = context.read<AppSettingsState>().business.tracksTables;
      final products = await context.read<ProductRepository>().list(branchId: branchId);
      var subscribers = <Subscriber>[];
      try {
        subscribers = await context.read<SubscriberRepository>().list(branchId: branchId);
      } catch (_) {
        subscribers = <Subscriber>[];
      }
      var tables = <RestaurantTable>[];
      if (tracksTables) {
        try {
          tables = await context.read<RestaurantTableRepository>().list(branchId: branchId);
        } catch (_) {
          tables = <RestaurantTable>[];
        }
      }
      final settingsRepo = context.read<SettingsRepository>();
      var taxRate = 15.0;
      try {
        taxRate = await settingsRepo.getDouble('tax_rate', fallback: 15);
      } catch (_) {
        taxRate = 15.0;
      }
      var loyalty = LoyaltyRules.defaults;
      try {
        loyalty = LoyaltyRules.fromSettings(await settingsRepo.getAll());
      } catch (_) {
        loyalty = LoyaltyRules.defaults;
      }
      var points = 0;
      final selectedId = _selectedSubscriberId;
      if (selectedId != null && loyalty.enabled) {
        try {
          points = (await context.read<LoyaltyRepository>().pointsFor(selectedId)).round();
        } catch (_) {
          points = 0;
        }
      }
      if (!mounted) return;
      setState(() {
        _products = products;
        _subscribers = subscribers;
        _tables = tables;
        _tracksTables = tracksTables;
        _taxRate = taxRate;
        _loyalty = loyalty;
        _subscriberPoints = points;
        if (_tableId != null && !tables.any((t) => t.id == _tableId)) {
          _tableId = null;
        }
        _isLoading = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() => _isLoading = false);
        showAppSnackBar(context, '$error', type: AppSnackType.error);
      }
    }
  }

  double get _subtotal => _cart.fold<double>(0, (sum, line) => sum + line.product.sellPrice * line.quantity);

  double get _discount {
    final parsed = double.tryParse(_discountController.text.trim()) ?? 0;
    if (parsed < 0) return 0;
    return parsed > _subtotal ? _subtotal : parsed;
  }

  /// عدد النقاط القابلة للاستبدال في الفاتورة الحالية.
  int get _redeemPointsCount {
    if (!_loyalty.enabled || !_redeemPoints || _selectedSubscriberId == null) return 0;
    final base = _subtotal - _discount;
    if (base <= 0) return 0;
    return _loyalty.maxRedeemPoints(amount: base, availablePoints: _subscriberPoints);
  }

  double get _pointsDiscount {
    final points = _redeemPointsCount;
    if (points <= 0) return 0;
    final base = _subtotal - _discount;
    return _loyalty.discountForPoints(points, amount: base);
  }

  double get _taxAmount =>
      _includeTax ? (_subtotal - _discount - _pointsDiscount) * (_taxRate / 100) : 0;

  double get _grandTotal => _subtotal - _discount - _pointsDiscount + _taxAmount;

  List<Product> get _filteredProducts {
    var list = _products;
    if (_category != 'all') {
      list = list.where((p) => p.category == _category).toList();
    }
    if (_query.trim().isEmpty) return list;
    return filterByFuzzy<Product>(list, _query, (p) => '${p.name} ${p.barcode ?? ''}', threshold: 40);
  }

  List<String> get _categories {
    final set = <String>{};
    for (final p in _products) {
      final c = p.category;
      if (c != null && c.trim().isNotEmpty) set.add(c.trim());
    }
    return set.toList()..sort();
  }

  Future<void> _handleBarcode(String code) async {
    final strings = context.s;
    final trimmed = code.trim();
    if (trimmed.isEmpty) return;
    final repo = context.read<ProductRepository>();
    final branchId = context.read<BranchState>().currentBranchId;
    Product? product;
    try {
      product = await repo.findByBarcode(trimmed, branchId: branchId);
    } catch (_) {
      product = null;
    }
    if (!mounted) return;
    if (product == null) {
      showAppSnackBar(context, saasText(strings, 'barcode_not_found'), type: AppSnackType.warning);
      return;
    }
    final local = _products.where((p) => p.id == product!.id).toList();
    await _addToCart(local.isNotEmpty ? local.first : product);
  }

  Future<void> _selectSubscriber(int? id) async {
    setState(() {
      _selectedSubscriberId = id;
      _redeemPoints = false;
      _subscriberPoints = 0;
    });
    if (id == null || !_loyalty.enabled) return;
    try {
      final points = await context.read<LoyaltyRepository>().pointsFor(id);
      if (!mounted || _selectedSubscriberId != id) return;
      setState(() => _subscriberPoints = points.round());
    } catch (_) {}
  }

  /// إضافة صنف للفاتورة: الأصناف الوزنية (كجم/لتر/متر) تطلب الوزن أولاً.
  Future<void> _addToCart(Product product) async {
    if (isWeightedUnit(product.unit)) {
      final weight = await showDialog<double>(
        context: context,
        builder: (_) => WeightEntryDialog(product: product),
      );
      if (weight == null || weight <= 0 || !mounted) return;
      _addQuantity(product, weight);
      return;
    }
    _addQuantity(product, 1);
  }

  void _addQuantity(Product product, double quantity) {
    final strings = context.s;
    for (final line in _cart) {
      if (line.product.id == product.id) {
        if (line.quantity + quantity <= product.stock) {
          setState(() => line.quantity += quantity);
        } else {
          showAppSnackBar(context, strings.t('pos_insufficient_stock'), type: AppSnackType.warning);
        }
        return;
      }
    }
    if (product.stock <= 0) {
      showAppSnackBar(context, strings.t('pos_out_of_stock'), type: AppSnackType.warning);
      return;
    }
    if (quantity > product.stock) {
      showAppSnackBar(context, strings.t('pos_insufficient_stock'), type: AppSnackType.warning);
      return;
    }
    setState(() => _cart.add(_CartLine(product: product, quantity: quantity)));
  }

  void _updateQuantity(int index, double quantity) {
    final strings = context.s;
    final line = _cart[index];
    if (quantity <= 0) {
      setState(() => _cart.removeAt(index));
    } else if (quantity <= line.product.stock) {
      setState(() => line.quantity = quantity);
    } else {
      showAppSnackBar(context, strings.t('pos_insufficient_stock'), type: AppSnackType.warning);
    }
  }

  String _qtyLabel(double quantity, String unit) =>
      isWeightedUnit(unit) ? quantity.toStringAsFixed(3) : quantity.toStringAsFixed(0);

  double _qtyStep(Product product) => isWeightedUnit(product.unit) ? 0.5 : 1;

  Future<void> _completeSale() async {
    final strings = context.s;
    if (_cart.isEmpty) {
      showAppSnackBar(context, strings.t('pos_cart_empty'), type: AppSnackType.warning);
      return;
    }
    if (_paymentMethod == 'credit' && _selectedSubscriberId == null) {
      showAppSnackBar(context, strings.t('pos_select_subscriber_credit'), type: AppSnackType.warning);
      return;
    }
    final drafts = _cart
        .map(
          (line) => SaleItemDraft(
            productId: line.product.id!,
            productName: line.product.name,
            quantity: line.quantity,
            unitPrice: line.product.sellPrice,
          ),
        )
        .toList();
    final paid = double.tryParse(_paidController.text.trim()) ||
        (_paymentMethod == 'credit' ? 0.0 : _grandTotal);
    final salesRepo = context.read<SalesRepository>();
    final loyaltyRepo = context.read<LoyaltyRepository>();
    final financial = context.read<FinancialStateManager>();
    final branchId = context.read<BranchState>().currentBranchId;
    final redeemedPoints = _redeemPointsCount;
    final customerId = _selectedSubscriberId;
    final loyaltyEnabled = _loyalty.enabled;
    final tableId = _tracksTables && _orderType == 'dine_in' ? _tableId : null;
    setState(() => _isSaving = true);
    try {
      final sale = await salesRepo.createSale(
        subscriberId: _selectedSubscriberId,
        items: drafts,
        discount: _discount,
        taxRate: _taxRate,
        includeTax: _includeTax,
        paymentMethod: _paymentMethod,
        paidAmount: paid,
        branchId: branchId,
        tableId: tableId,
        orderType: _tracksTables ? _orderType : 'dine_in',
      );
      if (tableId != null) {
        try {
          await context.read<RestaurantTableRepository>().setStatus(tableId, 'free');
        } catch (_) {}
      }
      // نقاط الولاء: استبدال ثم إضافة النقاط المكتسبة من إجمالي الفاتورة.
      var earnedPoints = 0;
      if (customerId != null && loyaltyEnabled) {
        try {
          if (redeemedPoints > 0) {
            await loyaltyRepo.redeemPoints(
              subscriberId: customerId,
              points: redeemedPoints,
              saleId: sale.id,
              notes: 'فاتورة ${sale.invoiceNumber}',
            );
          }
          earnedPoints = _loyalty.earnPoints(sale.totalAmount);
          if (earnedPoints > 0) {
            await loyaltyRepo.addPoints(
              subscriberId: customerId,
              points: earnedPoints.toDouble(),
              saleId: sale.id,
              notes: 'فاتورة ${sale.invoiceNumber}',
            );
          }
        } catch (_) {}
      }
      if (!mounted) return;
      await _showReceipt(
        sale,
        drafts,
        pointsRedeemed: redeemedPoints,
        pointsEarned: earnedPoints,
      );
      setState(() {
        _cart.clear();
        _selectedSubscriberId = null;
        _tableId = null;
        _paidController.clear();
        _discountController.text = '0';
        _paymentMethod = 'cash';
        _orderType = 'dine_in';
        _redeemPoints = false;
        _subscriberPoints = 0;
      });
      await financial.loadFinancialOverview();
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _showReceipt(
    Sale sale,
    List<SaleItemDraft> drafts, {
    int pointsRedeemed = 0,
    int pointsEarned = 0,
  }) async {
    final strings = context.s;
    final storeName = await context.read<SettingsRepository>().getString('app_name', fallback: strings.t('app_name'));
    final items = drafts
        .map(
          (d) => SaleItem(
            saleId: sale.id ?? 0,
            productId: d.productId,
            productName: d.productName,
            quantity: d.quantity,
            unitPrice: d.unitPrice,
            total: d.total,
            createdAt: sale.saleDate,
          ),
        )
        .toList();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.t('pos_receipt_title')),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Center(child: QrCodeView(data: 'INV:${sale.invoiceNumber}', size: 120)),
                const SizedBox(height: AppSpacing.md),
                Text(strings.t('pos_receipt_done'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: AppSpacing.sm),
                Text('${strings.t('invoice_number')}: ${sale.invoiceNumber}'),
                Text(Formatters.dateTime(sale.saleDate)),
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
                _receiptRow(strings.t('pos_subtotal'), Formatters.money(sale.subtotal)),
                if (sale.discount > 0) _receiptRow(strings.t('pos_discount'), '- ${Formatters.money(sale.discount)}'),
                if (pointsRedeemed > 0)
                  _receiptRow(
                    saasText(strings, 'loyalty_redeemed'),
                    '- ${Formatters.money(_loyalty.pointsValue(pointsRedeemed))}',
                  ),
                if (sale.taxAmount > 0) _receiptRow(strings.t('pos_tax'), Formatters.money(sale.taxAmount)),
                _receiptRow(strings.t('grand_total'), Formatters.money(sale.totalAmount), bold: true),
                _receiptRow(strings.t('pos_paid'), Formatters.money(sale.paidAmount)),
                if (sale.remainingAmount > 0)
                  _receiptRow(strings.t('pos_remaining'), Formatters.money(sale.remainingAmount), bold: true),
                if (pointsEarned > 0)
                  _receiptRow(saasText(strings, 'loyalty_earned'), '$pointsEarned'),
              ],
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(strings.t('close'))),
          ElevatedButton.icon(
            icon: const Icon(Icons.print_outlined),
            label: Text(strings.t('print')),
            onPressed: () async {
              final printer = context.read<PrinterService>();
              final lines = buildSaleReceiptLines(
                sale: sale,
                items: items,
                storeName: storeName,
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
            },
          ),
        ],
      ),
    );
  }

  Widget _receiptRow(String label, String value, {bool bold = false}) {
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
    if (_isLoading) {
      return Center(child: Text(strings.t('loading')));
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 820;
        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(flex: 3, child: _buildProductSection(strings, expanded: true)),
              const VerticalDivider(width: 1),
              Expanded(flex: 2, child: _buildCartSection(strings)),
            ],
          );
        }
        return ListView(
          padding: AppSpacing.pagePadding,
          children: <Widget>[
            _buildProductSection(strings, expanded: false),
            const SizedBox(height: AppSpacing.lg),
            _buildCartSection(strings),
            const SizedBox(height: AppSpacing.xxl),
          ],
        );
      },
    );
  }

  Widget _buildProductSection(AppStrings strings, {bool expanded = true}) {
    final products = _filteredProducts;
    final colors = AppColors.of(context);
    final Widget grid;
    if (_products.isEmpty) {
      grid = Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.inventory_2_outlined, size: 48),
            const SizedBox(height: 8),
            Text(strings.t('pos_no_products'), textAlign: TextAlign.center),
            Text(strings.t('pos_no_products_desc'), textAlign: TextAlign.center),
          ],
        ),
      );
    } else if (products.isEmpty) {
      grid = Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Center(child: Text(strings.t('search_no_results'))),
      );
    } else {
      grid = GridView.builder(
        shrinkWrap: !expanded,
        physics: expanded ? null : const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 170,
          childAspectRatio: 0.95,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
        ),
        itemCount: products.length,
        itemBuilder: (context, index) {
          final product = products[index];
          final out = product.stock <= 0;
          return AppCard(
            padding: const EdgeInsets.all(AppSpacing.sm),
            onTap: () => _addToCart(product),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(Icons.inventory_2_outlined, color: out ? colors.danger : colors.success),
                const SizedBox(height: 4),
                Text(
                  product.name,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                ),
                Text(Formatters.money(product.sellPrice),
                    style: TextStyle(fontSize: 11, color: colors.muted)),
                Text(
                  strings.f('available_qty', <String, Object>{'qty': product.stock.toStringAsFixed(0)}),
                  style: TextStyle(fontSize: 11, color: out ? colors.danger : colors.success),
                ),
              ],
            ),
          );
        },
      );
    }
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            children: <Widget>[
              BarcodeInputField(
                controller: _barcodeController,
                hint: extraText(strings, 'barcode_entry_hint'),
                onSubmitted: _handleBarcode,
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _searchController,
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  hintText: strings.t('pos_search'),
                  prefixIcon: const Icon(Icons.search),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: <Widget>[
                    for (final c in <String>['all', ..._categories])
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: ChoiceChip(
                          label: Text(c == 'all' ? strings.t('all_categories') : c),
                          selected: _category == c,
                          onSelected: (_) => setState(() => _category = c),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (expanded) Expanded(child: grid) else grid,
      ],
    );
  }

  Widget _buildOrderTypeSection(AppStrings strings) {
    final colors = AppColors.of(context);
    final dineIn = _orderType == 'dine_in';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(strings.t('pos_order_type'), style: TextStyle(color: colors.muted, fontSize: 12)),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            ChoiceChip(
              label: Text(strings.t('pos_order_dine_in')),
              selected: _orderType == 'dine_in',
              onSelected: (_) => setState(() => _orderType = 'dine_in'),
            ),
            ChoiceChip(
              label: Text(strings.t('pos_order_takeaway')),
              selected: _orderType == 'takeaway',
              onSelected: (_) => setState(() {
                _orderType = 'takeaway';
                _tableId = null;
              }),
            ),
            ChoiceChip(
              label: Text(strings.t('pos_order_delivery')),
              selected: _orderType == 'delivery',
              onSelected: (_) => setState(() {
                _orderType = 'delivery';
                _tableId = null;
              }),
            ),
          ],
        ),
        if (dineIn) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          if (_tables.isEmpty)
            Text(strings.t('pos_no_tables'), style: TextStyle(color: colors.warning, fontSize: 12))
          else
            DropdownButtonFormField<int?>(
              value: _tables.any((t) => t.id == _tableId) ? _tableId : null,
              isExpanded: true,
              items: <DropdownMenuItem<int?>>[
                DropdownMenuItem<int?>(value: null, child: Text(strings.t('pos_no_table'))),
                for (final table in _tables)
                  DropdownMenuItem<int?>(
                    value: table.id,
                    child: Text('${table.displayName} (${table.capacity})'),
                  ),
              ],
              onChanged: (value) => setState(() => _tableId = value),
              decoration: InputDecoration(labelText: strings.t('pos_table')),
            ),
        ],
        const SizedBox(height: AppSpacing.md),
      ],
    );
  }

  Widget _buildCartSection(AppStrings strings) {
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (_tracksTables) _buildOrderTypeSection(strings),
          DropdownButtonFormField<int?>(
            value: _subscribers.any((s) => s.id == _selectedSubscriberId) ? _selectedSubscriberId : null,
            isExpanded: true,
            items: <DropdownMenuItem<int?>>[
              DropdownMenuItem<int?>(value: null, child: Text(strings.t('pos_walk_in'))),
              for (final subscriber in _subscribers)
                DropdownMenuItem<int?>(value: subscriber.id, child: Text(subscriber.name)),
            ],
            onChanged: _selectSubscriber,
            decoration: InputDecoration(labelText: strings.t('pos_customer')),
          ),
          if (_loyalty.enabled && _selectedSubscriberId != null) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: <Widget>[
                Icon(Icons.card_giftcard_outlined, size: 16, color: colors.info),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    saasFormat(
                      strings,
                      'loyalty_points_available',
                      <String, Object>{
                        'points': '$_subscriberPoints',
                        'value': Formatters.money(_loyalty.pointsValue(_subscriberPoints)),
                      },
                    ),
                    style: TextStyle(fontSize: 12, color: colors.muted),
                  ),
                ),
              ],
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              value: _redeemPoints && _subscriberPoints > 0,
              onChanged: _subscriberPoints > 0
                  ? (value) => setState(() => _redeemPoints = value ?? false)
                  : null,
              title: Text(
                _redeemPointsCount > 0
                    ? '${saasText(strings, 'loyalty_redeem')} ($_redeemPointsCount)'
                    : saasText(strings, 'loyalty_redeem'),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          if (_cart.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
              child: Column(
                children: <Widget>[
                  Icon(Icons.shopping_cart_outlined, size: 48, color: colors.muted),
                  const SizedBox(height: 8),
                  Text(strings.t('pos_cart_empty')),
                  Text(strings.t('pos_cart_empty_hint'), style: TextStyle(color: colors.muted, fontSize: 12)),
                ],
              ),
            )
          else
            for (var i = 0; i < _cart.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(_cart[i].product.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                          Text(
                            '${Formatters.money(_cart[i].product.sellPrice)} × ${_qtyLabel(_cart[i].quantity, _cart[i].product.unit)} ${_cart[i].product.unit}',
                            style: TextStyle(fontSize: 12, color: colors.muted),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: () => _updateQuantity(i, _cart[i].quantity - _qtyStep(_cart[i].product)),
                    ),
                    Text(_qtyLabel(_cart[i].quantity, _cart[i].product.unit)),
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline),
                      onPressed: () => _updateQuantity(i, _cart[i].quantity + _qtyStep(_cart[i].product)),
                    ),
                  ],
                ),
              ),
          const Divider(height: AppSpacing.xl),
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: _discountController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(labelText: strings.t('pos_discount'), isDense: true),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: TextField(
                  controller: _paidController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: strings.t('pos_paid'), isDense: true),
                ),
              ),
            ],
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            value: _includeTax,
            onChanged: (value) => setState(() => _includeTax = value ?? true),
            title: Text('${strings.t('pos_include_tax')} (${_taxRate.toStringAsFixed(0)}%)'),
          ),
          Wrap(
            spacing: 8,
            children: <Widget>[
              ChoiceChip(
                label: Text(strings.t('pos_pay_cash')),
                selected: _paymentMethod == 'cash',
                onSelected: (_) => setState(() => _paymentMethod = 'cash'),
              ),
              ChoiceChip(
                label: Text(strings.t('pos_pay_card')),
                selected: _paymentMethod == 'card',
                onSelected: (_) => setState(() => _paymentMethod = 'card'),
              ),
              ChoiceChip(
                label: Text(strings.t('pos_pay_credit')),
                selected: _paymentMethod == 'credit',
                onSelected: (_) => setState(() => _paymentMethod = 'credit'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          _receiptRow(strings.t('pos_subtotal'), Formatters.money(_subtotal)),
          _receiptRow(strings.t('pos_discount'), '- ${Formatters.money(_discount)}'),
          if (_pointsDiscount > 0)
            _receiptRow(
              saasText(strings, 'loyalty_points_discount'),
              '- ${Formatters.money(_pointsDiscount)}',
            ),
          _receiptRow(strings.t('pos_tax'), Formatters.money(_taxAmount)),
          _receiptRow(strings.t('grand_total'), Formatters.money(_grandTotal), bold: true),
          const SizedBox(height: AppSpacing.md),
          ElevatedButton.icon(
            onPressed: _isSaving ? null : _completeSale,
            icon: _isSaving
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.point_of_sale),
            label: Text(strings.t('pos_complete_sale')),
          ),
        ],
      ),
    );
  }
}
