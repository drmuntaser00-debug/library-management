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
import '../l10n/pos_v2_strings.dart';
import '../l10n/saas_strings.dart';
import '../models/models.dart';
import '../services/analytics/cart_pricing.dart';
import '../services/analytics/fuzzy_search.dart';
import '../services/loyalty/loyalty_rules.dart';
import '../services/scale/weight_scale.dart';
import '../state/app_settings_state.dart';
import '../state/branch_state.dart';
import '../state/financial_state_manager.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/barcode_input_field.dart';
import '../widgets/cash_payment_sheet.dart';
import '../widgets/monogram_tile.dart';
import '../widgets/sale_receipt_dialog.dart';
import '../widgets/surface_card.dart';
import '../widgets/weight_entry_dialog.dart';
import 'daily_summary_screen.dart';
import '../domain/verticals/activity_layout.dart';
import '../l10n/activity_ui_strings.dart';
import '../l10n/ui_strings.dart';

/// بند في سلة البيع مع خصمه الخاص (نسبة و/أو مبلغ).
class _CartLine {
  _CartLine({
    required this.product,
    required this.quantity,
    this.percentDiscount = 0,
    this.amountDiscount = 0,
  });

  Product product;
  double quantity;
  double percentDiscount;
  double amountDiscount;

  /// ملاحظة للمطبخ (بدون بصل...).
  String? note;

  double get gross => lineGrossOf(quantity, product.sellPrice);

  double get discountAmount => lineDiscountAmount(
        quantity: quantity,
        unitPrice: product.sellPrice,
        percent: percentDiscount,
        amount: amountDiscount,
      );

  double get net => lineNetTotal(
        quantity: quantity,
        unitPrice: product.sellPrice,
        percent: percentDiscount,
        amount: amountDiscount,
      );

  CartLineInput get input => CartLineInput(
        quantity: quantity,
        unitPrice: product.sellPrice,
        percentDiscount: percentDiscount,
        amountDiscount: amountDiscount,
        taxExempt: product.taxExempt,
      );
}

double lineGrossOf(double quantity, double unitPrice) =>
    quantity <= 0 || unitPrice <= 0 ? 0 : quantity * unitPrice;

class PosScreen extends StatefulWidget {
  const PosScreen({super.key});

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  /// نص بمصطلحات النشاط (الطلب بدل البيع في المطعم، والعميل بدل المشترك...).
  String _pt(String key) => context.read<AppSettingsState>().term(context.s, key);

  List<Product> _products = <Product>[];
  List<Subscriber> _subscribers = <Subscriber>[];
  List<RestaurantTable> _tables = <RestaurantTable>[];
  final List<_CartLine> _cart = <_CartLine>[];
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _barcodeController = TextEditingController();
  final TextEditingController _discountController = TextEditingController(text: '0');
  final TextEditingController _paidController = TextEditingController();
  final TextEditingController _deliveryAddress = TextEditingController();
  final TextEditingController _deliveryPhone = TextEditingController();
  final TextEditingController _deliveryDriver = TextEditingController();

  /// النشاط فيه مطبخ: الفاتورة بتروح للمطبخ كطلب.
  bool _sendsToKitchen = false;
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

  /// مفتاح منع تكرار البيع للمسودة الحالية: يتبدل بعد إتمام كل فاتورة،
  /// فلو فشل الإرسال وأُعيد المحاولة لا تتكرر الفاتورة.
  late String _draftKey;
  int _draftCounter = 0;

  String _newDraftKey() {
    _draftCounter++;
    return 'pos-${DateTime.now().microsecondsSinceEpoch}-$_draftCounter';
  }

  @override
  void initState() {
    super.initState();
    _draftKey = _newDraftKey();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _barcodeController.dispose();
    _discountController.dispose();
    _paidController.dispose();
    _deliveryAddress.dispose();
    _deliveryPhone.dispose();
    _deliveryDriver.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final branchId = context.read<BranchState>().currentBranchId;
      final tracksTables = context.read<AppSettingsState>().business.tracksTables;
      _sendsToKitchen = sendsToKitchen(context.read<AppSettingsState>().business);
      final productRepo = context.read<ProductRepository>();
      final allProducts = await productRepo.list(branchId: branchId);
      // مكونات الوصفات اللي من غير سعر بيع (لحمة، عيش...) مش أصناف في المنيو.
      final ingredients = await productRepo.recipeIngredientIds();
      final products = <Product>[
        for (final p in allProducts)
          if (!(p.sellPrice <= 0 && ingredients.contains(p.id))) p,
      ];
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
        _syncCartWithProducts(products);
        _isLoading = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() => _isLoading = false);
        showAppSnackBar(context, '$error', type: AppSnackType.error);
      }
    }
  }

  /// إعادة ربط بنود السلة بأحدث نسخة من المنتجات وضبط الكميات على المتاح.
  void _syncCartWithProducts(List<Product> products) {
    final byId = <int, Product>{
      for (final product in products)
        if (product.id != null) product.id!: product,
    };
    for (final line in _cart) {
      final fresh = byId[line.product.id];
      if (fresh == null) continue;
      line.product = fresh;
      if (line.quantity > fresh.stock) {
        line.quantity = fresh.stock;
      }
    }
    _cart.removeWhere((line) => line.quantity <= 0);
  }

  double get _subtotal => _cart.fold<double>(0, (sum, line) => sum + line.net);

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

  /// تسعير السلة كاملة: خصم كل بند، الإعفاء الضريبي لكل بند، خصم الفاتورة
  /// والنقاط والضريبة — نفس قواعد الخادم المحلي (computeSaleTotals).
  CartQuote get _quote => computeCartQuote(
        lines: _cart.map((line) => line.input),
        invoiceDiscount: _discount,
        pointsDiscount: _pointsDiscount,
        taxRate: _taxRate,
        includeTax: _includeTax,
      );

  double get _taxAmount => _quote.totals.taxAmount;

  double get _grandTotal => _quote.totals.total;

  double get _lineDiscountTotal => _quote.lineDiscountTotal;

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
    if (!product.tracksStock) {
      for (final line in _cart) {
        if (line.product.id == product.id) {
          setState(() => line.quantity += quantity);
          return;
        }
      }
      setState(() => _cart.add(_CartLine(product: product, quantity: quantity)));
      return;
    }
    for (final line in _cart) {
      if (line.product.id == product.id) {
        final allowed = maxAddableQuantity(available: product.stock, inCart: line.quantity);
        if (quantity <= allowed + 0.000001) {
          setState(() => line.quantity += quantity);
        } else {
          showAppSnackBar(context, _pt('pos_insufficient_stock'), type: AppSnackType.warning);
        }
        return;
      }
    }
    if (product.stock <= 0) {
      showAppSnackBar(context, _pt('pos_out_of_stock'), type: AppSnackType.warning);
      return;
    }
    if (clampCartQuantity(requested: quantity, available: product.stock) == null) {
      showAppSnackBar(context, _pt('pos_insufficient_stock'), type: AppSnackType.warning);
      return;
    }
    setState(() => _cart.add(_CartLine(product: product, quantity: quantity)));
  }

  void _updateQuantity(int index, double quantity) {
    final strings = context.s;
    final line = _cart[index];
    if (quantity <= 0) {
      setState(() => _cart.removeAt(index));
    } else if (!line.product.tracksStock || canSetCartQuantity(quantity, line.product.stock)) {
      setState(() => line.quantity = quantity);
    } else {
      showAppSnackBar(context, _pt('pos_insufficient_stock'), type: AppSnackType.warning);
    }
  }

  /// تعديل خصم بند واحد: نسبة % و/أو مبلغ ثابت.
  Future<void> _editLineNote(int index) async {
    if (index < 0 || index >= _cart.length) return;
    final strings = context.s;
    final ctl = TextEditingController(text: _cart[index].note ?? '');
    final quick = activityUiText(strings, 'pos_note_quick').split('|');
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(activityUiText(strings, 'pos_item_note')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TextField(controller: ctl, autofocus: true, decoration: InputDecoration(hintText: activityUiText(strings, 'pos_item_note_hint'))),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.xs,
              children: <Widget>[
                for (final q in quick)
                  ActionChip(
                    label: Text(q),
                    onPressed: () => ctl.text = ctl.text.trim().isEmpty ? q : '${ctl.text.trim()} + $q',
                  ),
              ],
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(MaterialLocalizations.of(context).cancelButtonLabel)),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(MaterialLocalizations.of(context).okButtonLabel)),
        ],
      ),
    );
    if (ok == true && mounted) setState(() => _cart[index].note = ctl.text.trim().isEmpty ? null : ctl.text.trim());
    ctl.dispose();
  }

  Future<void> _editLineDiscount(int index) async {
    if (index < 0 || index >= _cart.length) return;
    final strings = context.s;
    final line = _cart[index];
    final percentController = TextEditingController(
      text: line.percentDiscount > 0 ? _compactNumber(line.percentDiscount) : '',
    );
    final amountController = TextEditingController(
      text: line.amountDiscount > 0 ? _compactNumber(line.amountDiscount) : '',
    );
    final applied = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('${posV2Text(strings, 'line_discount')} - ${line.product.name}'),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                posV2Text(strings, 'line_discount_hint'),
                style: Theme.of(dialogContext).textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: percentController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: posV2Text(strings, 'line_discount_percent'),
                  suffixText: '%',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: amountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: posV2Text(strings, 'line_discount_amount'),
                ),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () {
              percentController.text = '';
              amountController.text = '';
              Navigator.pop(dialogContext, true);
            },
            child: Text(posV2Text(strings, 'line_discount_clear')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(strings.t('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(posV2Text(strings, 'line_discount_apply')),
          ),
        ],
      ),
    );
    if (applied != true || !mounted) return;
    final percent = double.tryParse(percentController.text.trim()) ?? 0;
    final amount = double.tryParse(amountController.text.trim()) ?? 0;
    setState(() {
      line.percentDiscount = (percent.isFinite && percent > 0)
          ? percent.clamp(0.0, 100.0).toDouble()
          : 0;
      line.amountDiscount = (amount.isFinite && amount > 0) ? amount : 0;
    });
  }

  String _compactNumber(double value) {
    if (value == value.roundToDouble()) return value.toStringAsFixed(0);
    return value.toStringAsFixed(2);
  }

  String _qtyLabel(double quantity, String unit) =>
      isWeightedUnit(unit) ? quantity.toStringAsFixed(3) : quantity.toStringAsFixed(0);

  double _qtyStep(Product product) => isWeightedUnit(product.unit) ? 0.5 : 1;

  Future<void> _completeSale() async {
    final strings = context.s;
    if (_cart.isEmpty) {
      showAppSnackBar(context, _pt('pos_cart_empty'), type: AppSnackType.warning);
      return;
    }
    if (_paymentMethod == 'credit' && _selectedSubscriberId == null) {
      showAppSnackBar(context, _pt('pos_select_subscriber_credit'), type: AppSnackType.warning);
      return;
    }
    final totals = _quote.totals;
    double paid;
    if (_paymentMethod == 'cash') {
      // لوحة الدفع النقدي: فئات سريعة + لوحة أرقام + حساب الفكة.
      final tendered = await CashPaymentSheet.show(context, total: totals.total);
      if (tendered == null || !mounted) return;
      paid = tendered;
    } else if (_paymentMethod == 'credit') {
      paid = double.tryParse(_paidController.text.trim()) ?? 0.0;
    } else {
      final typed = double.tryParse(_paidController.text.trim());
      paid = (typed != null && typed > 0) ? typed : totals.total;
    }
    final drafts = _cart
        .map(
          (line) => SaleItemDraft(
            productId: line.product.id!,
            productName: line.product.name,
            quantity: line.quantity,
            unitPrice: line.product.sellPrice,
            percentDiscount: line.percentDiscount,
            amountDiscount: line.amountDiscount,
            taxExempt: line.product.taxExempt,
            note: line.note,
          ),
        )
        .toList();
    final salesRepo = context.read<SalesRepository>();
    final loyaltyRepo = context.read<LoyaltyRepository>();
    final financial = context.read<FinancialStateManager>();
    final branchId = context.read<BranchState>().currentBranchId;
    final redeemedPoints = _redeemPointsCount;
    final customerId = _selectedSubscriberId;
    final loyaltyEnabled = _loyalty.enabled;
    final tableId = _tracksTables && _orderType == 'dine_in' ? _tableId : null;
    final idempotencyKey = _draftKey;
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
        idempotencyKey: idempotencyKey,
        sendToKitchen: _sendsToKitchen && drafts.any((d) => !d.isService),
        deliveryAddress: _orderType == 'delivery' ? _deliveryAddress.text : null,
        deliveryPhone: _orderType == 'delivery' ? _deliveryPhone.text : null,
        deliveryDriver: _orderType == 'delivery' ? _deliveryDriver.text : null,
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
              notes: tr('note_invoice', <String, Object>{'n': sale.invoiceNumber}),
            );
          }
          earnedPoints = _loyalty.earnPoints(sale.totalAmount);
          if (earnedPoints > 0) {
            await loyaltyRepo.addPoints(
              subscriberId: customerId,
              points: earnedPoints.toDouble(),
              saleId: sale.id,
              notes: tr('note_invoice', <String, Object>{'n': sale.invoiceNumber}),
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
      // مسودة جديدة: مفتاح منع تكرار جديد للفاتورة القادمة.
      _draftKey = _newDraftKey();
      setState(() {
        _cart.clear();
        _selectedSubscriberId = null;
        _tableId = null;
        _paidController.clear();
        _discountController.text = '0';
        _paymentMethod = 'cash';
        _orderType = 'dine_in';
        _deliveryAddress.clear();
        _deliveryPhone.clear();
        _deliveryDriver.clear();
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
    final storeName = await context
        .read<SettingsRepository>()
        .getString('app_name', fallback: strings.t('app_name'));
    final items = drafts
        .map(
          (d) => SaleItem(
            saleId: sale.id ?? 0,
            productId: d.productId,
            productName: d.productName,
            quantity: d.quantity,
            unitPrice: d.unitPrice,
            total: d.total,
            discount: d.discount,
            discountPercent: d.percentDiscount,
            createdAt: sale.saleDate,
          ),
        )
        .toList();
    if (!mounted) return;
    await showSaleReceiptDialog(
      context,
      sale: sale,
      items: items,
      storeName: storeName,
      pointsRedeemed: pointsRedeemed,
      pointsValue: _loyalty.pointsValue(pointsRedeemed),
      pointsEarned: pointsEarned,
      justCompleted: true,
    );
  }

  Future<void> _openDailySummary() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const DailySummaryScreen()),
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
    final theme = Theme.of(context);
    final Widget grid;
    if (_products.isEmpty) {
      grid = Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.inventory_2_outlined, size: 48),
            const SizedBox(height: 8),
            Text(_pt('pos_no_products'), textAlign: TextAlign.center),
            Text(_pt('pos_no_products_desc'), textAlign: TextAlign.center),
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
          maxCrossAxisExtent: 176,
          childAspectRatio: 0.9,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
        ),
        itemCount: products.length,
        itemBuilder: (context, index) {
          final product = products[index];
          final out = product.isOutOfStock;
          final low = !out && product.tracksStock && product.minStock > 0 && product.stock <= product.minStock;
          final stockColor = out ? colors.danger : (low ? colors.warning : colors.success);
          return SurfaceCard(
            padding: const EdgeInsets.all(AppSpacing.sm),
            onTap: () => _addToCart(product),
            borderColor: out ? colors.danger.withOpacity(0.35) : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    MonogramTile(
                      label: product.name,
                      seed: product.category ?? product.name,
                      size: 40,
                    ),
                    const Spacer(),
                    if (product.taxExempt)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: colors.accentSurface,
                          borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                        ),
                        child: Text(
                          posV2Text(strings, 'tax_exempt_badge'),
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: colors.accent,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  product.name,
                  textAlign: TextAlign.start,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                ),
                const SizedBox(height: 2),
                Text(
                  '${posV2Text(strings, 'shelf_code_short')} ${shelfCodeFor(shelfCode: product.shelfCode, category: product.category, productId: product.id)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10, color: colors.muted),
                ),
                const Spacer(),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        Formatters.money(product.sellPrice),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                    if (product.tracksStock)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: stockColor.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                      ),
                      child: Text(
                        product.stock.toStringAsFixed(0),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: stockColor,
                        ),
                      ),
                    ),
                  ],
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
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      onChanged: (value) => setState(() => _query = value),
                      decoration: InputDecoration(
                        hintText: _pt('pos_search'),
                        prefixIcon: const Icon(Icons.search),
                        filled: true,
                        fillColor: colors.card,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                          borderSide: BorderSide(color: colors.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                          borderSide: BorderSide(color: colors.border),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Tooltip(
                    message: posV2Text(strings, 'daily_summary_open'),
                    child: Material(
                      color: colors.accentSurface,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                        onTap: _openDailySummary,
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Icon(Icons.insights_outlined, color: colors.accent),
                        ),
                      ),
                    ),
                  ),
                ],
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
        Text(_pt('pos_order_type'), style: TextStyle(color: colors.muted, fontSize: 12)),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            ChoiceChip(
              label: Text(_pt('pos_order_dine_in')),
              selected: _orderType == 'dine_in',
              onSelected: (_) => setState(() => _orderType = 'dine_in'),
            ),
            ChoiceChip(
              label: Text(_pt('pos_order_takeaway')),
              selected: _orderType == 'takeaway',
              onSelected: (_) => setState(() {
                _orderType = 'takeaway';
                _tableId = null;
              }),
            ),
            ChoiceChip(
              label: Text(_pt('pos_order_delivery')),
              selected: _orderType == 'delivery',
              onSelected: (_) => setState(() {
                _orderType = 'delivery';
                _tableId = null;
              }),
            ),
          ],
        ),
        if (_orderType == 'delivery') ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          TextField(controller: _deliveryPhone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: activityUiText(strings, 'pos_delivery_phone'))),
          TextField(controller: _deliveryAddress, maxLines: null, decoration: InputDecoration(labelText: activityUiText(strings, 'pos_delivery_address'))),
          TextField(controller: _deliveryDriver, decoration: InputDecoration(labelText: activityUiText(strings, 'pos_delivery_driver'))),
          Text(activityUiText(strings, 'pos_delivery_fee_hint'), style: TextStyle(color: colors.muted, fontSize: 12)),
        ],
        if (dineIn) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          if (_tables.isEmpty)
            Text(_pt('pos_no_tables'), style: TextStyle(color: colors.warning, fontSize: 12))
          else
            DropdownButtonFormField<int?>(
              value: _tables.any((t) => t.id == _tableId) ? _tableId : null,
              isExpanded: true,
              items: <DropdownMenuItem<int?>>[
                DropdownMenuItem<int?>(value: null, child: Text(_pt('pos_no_table'))),
                for (final table in _tables)
                  DropdownMenuItem<int?>(
                    value: table.id,
                    child: Text('${table.displayName} (${table.capacity})'),
                  ),
              ],
              onChanged: (value) => setState(() => _tableId = value),
              decoration: InputDecoration(labelText: _pt('pos_table')),
            ),
        ],
        const SizedBox(height: AppSpacing.md),
      ],
    );
  }

  Widget _cartLineCard(AppStrings strings, int index) {
    final colors = AppColors.of(context);
    final theme = Theme.of(context);
    final line = _cart[index];
    final product = line.product;
    final hasDiscount = line.discountAmount > 0;
    return SurfaceCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              MonogramTile(
                label: product.name,
                seed: product.category ?? product.name,
                size: 36,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      product.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${Formatters.money(product.sellPrice)} × ${_qtyLabel(line.quantity, product.unit)} ${product.unit}',
                      style: TextStyle(fontSize: 12, color: colors.muted),
                    ),
                    if ((line.note ?? '').isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text('📝 ${line.note}', style: TextStyle(fontSize: 12, color: colors.muted)),
                      ),
                    if (hasDiscount)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          '- ${Formatters.money(line.discountAmount)}${line.percentDiscount > 0 ? ' (${_compactNumber(line.percentDiscount)}%)' : ''} → ${Formatters.money(line.net)}',
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.accent,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (_sendsToKitchen)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: activityUiText(strings, 'pos_item_note'),
                  icon: Icon(Icons.sticky_note_2_outlined, size: 18, color: (line.note ?? '').isNotEmpty ? colors.accent : colors.muted),
                  onPressed: () => _editLineNote(index),
                ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: posV2Text(strings, 'line_discount'),
                icon: Icon(
                  Icons.percent,
                  size: 18,
                  color: hasDiscount ? colors.accent : colors.muted,
                ),
                onPressed: () => _editLineDiscount(index),
              ),
            ],
          ),
          Row(
            children: <Widget>[
              IconButton(
                icon: const Icon(Icons.remove_circle_outline),
                onPressed: () => _updateQuantity(index, line.quantity - _qtyStep(product)),
              ),
              Container(
                constraints: const BoxConstraints(minWidth: 36),
                alignment: Alignment.center,
                child: Text(
                  _qtyLabel(line.quantity, product.unit),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.add_circle_outline),
                onPressed: () => _updateQuantity(index, line.quantity + _qtyStep(product)),
              ),
              const Spacer(),
              Text(
                Formatters.money(line.net),
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCartSection(AppStrings strings) {
    final colors = AppColors.of(context);
    final theme = Theme.of(context);
    final totals = _quote.totals;
    final pointsValue = _loyalty.pointsValue(_redeemPointsCount);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (_tracksTables) _buildOrderTypeSection(strings),
          DropdownButtonFormField<int?>(
            value: _subscribers.any((s) => s.id == _selectedSubscriberId) ? _selectedSubscriberId : null,
            isExpanded: true,
            items: <DropdownMenuItem<int?>>[
              DropdownMenuItem<int?>(value: null, child: Text(_pt('pos_walk_in'))),
              for (final subscriber in _subscribers)
                DropdownMenuItem<int?>(value: subscriber.id, child: Text(subscriber.name)),
            ],
            onChanged: _selectSubscriber,
            decoration: InputDecoration(labelText: _pt('pos_customer')),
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
            SurfaceCard(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl, horizontal: AppSpacing.md),
              child: Column(
                children: <Widget>[
                  Icon(Icons.shopping_cart_outlined, size: 48, color: colors.muted),
                  const SizedBox(height: 8),
                  Text(_pt('pos_cart_empty')),
                  Text(
                    _pt('pos_cart_empty_hint'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.muted, fontSize: 12),
                  ),
                ],
              ),
            )
          else
            for (var i = 0; i < _cart.length; i++) _cartLineCard(strings, i),
          const SizedBox(height: AppSpacing.sm),
          SurfaceCard(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                TextField(
                  controller: _discountController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: _pt('pos_discount'),
                    prefixIcon: const Icon(Icons.local_offer_outlined, size: 18),
                    isDense: true,
                  ),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: _includeTax,
                  onChanged: (value) => setState(() => _includeTax = value ?? true),
                  title: Text('${_pt('pos_include_tax')} (${_taxRate.toStringAsFixed(0)}%)'),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    ChoiceChip(
                      label: Text(_pt('pos_pay_cash')),
                      selected: _paymentMethod == 'cash',
                      onSelected: (_) => setState(() => _paymentMethod = 'cash'),
                    ),
                    ChoiceChip(
                      label: Text(_pt('pos_pay_card')),
                      selected: _paymentMethod == 'card',
                      onSelected: (_) => setState(() => _paymentMethod = 'card'),
                    ),
                    ChoiceChip(
                      label: Text(_pt('pos_pay_credit')),
                      selected: _paymentMethod == 'credit',
                      onSelected: (_) => setState(() => _paymentMethod = 'credit'),
                    ),
                  ],
                ),
                if (_paymentMethod != 'cash') ...<Widget>[
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: _paidController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: _pt('pos_paid'),
                      isDense: true,
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                _receiptRow(_pt('pos_subtotal'), Formatters.money(totals.subtotal)),
                if (_lineDiscountTotal > 0)
                  _receiptRow(
                    posV2Text(strings, 'total_discounts'),
                    '- ${Formatters.money(_lineDiscountTotal)}',
                  ),
                _receiptRow(_pt('pos_discount'), '- ${Formatters.money(totals.discount)}'),
                if (_pointsDiscount > 0)
                  _receiptRow(
                    saasText(strings, 'loyalty_points_discount'),
                    '- ${Formatters.money(_pointsDiscount)}',
                  ),
                _receiptRow(_pt('pos_tax'), Formatters.money(_taxAmount)),
                const Divider(height: 20),
                _receiptRow(
                  strings.t('grand_total'),
                  Formatters.money(_grandTotal),
                  bold: true,
                ),
                const SizedBox(height: AppSpacing.md),
                ElevatedButton.icon(
                  onPressed: _isSaving ? null : _completeSale,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.accent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                    ),
                    textStyle: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  icon: _isSaving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.point_of_sale),
                  label: Text(_pt('pos_complete_sale')),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
