import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/data_exception.dart';
import '../../data/database/app_database.dart';
import '../../data/repositories/order_repository.dart';
import '../../data/repositories/product_repository.dart';
import '../../data/repositories/recipe_stock.dart';
import '../../l10n/activity_ui_strings.dart';
import '../../l10n/app_strings.dart';
import '../../models/models.dart';
import '../../services/security/permissions.dart';
import '../../state/app_events.dart';
import '../../state/auth_state.dart';
import '../../state/branch_state.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_page.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/surface_card.dart';

double? _num(String text) => double.tryParse(text.trim().replaceAll(',', '.'));

String _a(BuildContext context, String key, [Map<String, Object> args = const <String, Object>{}]) =>
    activityUiFormat(context.s, key, args);

Widget _hintCard(BuildContext context, String text) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: SurfaceCard(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Icon(Icons.info_outline, size: 20),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: Text(text, style: Theme.of(context).textTheme.bodySmall)),
          ],
        ),
      ),
    );

mixin _LiveScreen<T extends StatefulWidget> on State<T> {
  Future<void> reload();

  @override
  void initState() {
    super.initState();
    AppEvents.instance.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) reload();
    });
  }

  @override
  void dispose() {
    AppEvents.instance.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) reload();
  }
}

// ---------------- التوصيل ----------------

/// طلبات التوصيل: العنوان والتليفون والمندوب وحالة الطلب، من المطبخ لحد العميل.
class RestaurantDeliveryScreen extends StatefulWidget {
  const RestaurantDeliveryScreen({super.key});

  @override
  State<RestaurantDeliveryScreen> createState() => _RestaurantDeliveryScreenState();
}

class _RestaurantDeliveryScreenState extends State<RestaurantDeliveryScreen> with _LiveScreen<RestaurantDeliveryScreen> {
  List<Sale> _orders = const <Sale>[];

  @override
  Future<void> reload() async {
    final list = await context.read<OrderRepository>().deliveryOrders(branchId: context.read<BranchState>().currentBranchId);
    if (mounted) setState(() => _orders = list);
  }

  Future<void> _send(Sale o) async {
    final driver = TextEditingController(text: o.deliveryDriver ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_a(context, 'dl_send_title', <String, Object>{'n': o.invoiceNumber})),
        content: TextField(controller: driver, autofocus: true, decoration: InputDecoration(labelText: _a(context, 'pos_delivery_driver'))),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(MaterialLocalizations.of(context).cancelButtonLabel)),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(_a(context, 'dl_out'))),
        ],
      ),
    );
    if (ok == true && mounted) {
      await context.read<OrderRepository>().setDelivery(o.id!, driver: driver.text, outForDelivery: true);
    }
    driver.dispose();
  }

  Future<void> _delivered(Sale o) async {
    await context.read<OrderRepository>().updateOrderStatus(o.id!, 'served');
    if (mounted) showAppSnackBar(context, _a(context, 'dl_done_toast'), type: AppSnackType.success);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    final active = _orders.where((o) => const <String>{'new', 'preparing', 'ready', 'out'}.contains(o.orderStatus)).toList();
    final done = _orders.where((o) => !active.contains(o)).toList();
    Widget card(Sale o) {
      final statusColor = switch (o.orderStatus) {
        'ready' => colors.success,
        'out' => colors.accent,
        'served' || 'completed' => colors.muted,
        'cancelled' => colors.danger,
        _ => colors.warning,
      };
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
        child: SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(child: Text('#${o.invoiceNumber} · ${o.customerName ?? ''}', style: theme.textTheme.titleSmall)),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: statusColor.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(8)),
                    child: Text(_a(context, 'dl_status_${o.orderStatus}'), style: TextStyle(color: statusColor, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                <String>[
                  if ((o.deliveryPhone ?? '').isNotEmpty) o.deliveryPhone!,
                  if ((o.deliveryAddress ?? '').isNotEmpty) o.deliveryAddress!,
                  if ((o.deliveryDriver ?? '').isNotEmpty) _a(context, 'dl_driver_n', <String, Object>{'name': o.deliveryDriver!}),
                  Formatters.money(o.totalAmount),
                  if (o.remainingAmount > 0) _a(context, 'dl_collect', <String, Object>{'amount': Formatters.money(o.remainingAmount)}),
                  Formatters.dateTime(o.saleDate),
                ].join(' · '),
                style: theme.textTheme.bodySmall,
              ),
              if (const <String>{'ready', 'out', 'new', 'preparing'}.contains(o.orderStatus)) ...<Widget>[
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  children: <Widget>[
                    if (o.orderStatus != 'out')
                      OutlinedButton.icon(onPressed: () => _send(o), icon: const Icon(Icons.delivery_dining), label: Text(_a(context, 'dl_out'))),
                    if (o.orderStatus == 'out' || o.orderStatus == 'ready')
                      FilledButton.icon(onPressed: () => _delivered(o), icon: const Icon(Icons.check), label: Text(_a(context, 'dl_delivered'))),
                  ],
                ),
              ],
            ],
          ),
        ),
      );
    }

    return AppPage(
      title: _a(context, 'dl_title'),
      body: RefreshIndicator(
        onRefresh: reload,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: <Widget>[
            _hintCard(context, _a(context, 'dl_hint')),
            if (_orders.isEmpty) Padding(padding: const EdgeInsets.all(AppSpacing.xxl), child: Center(child: Text(_a(context, 'dl_empty')))),
            if (active.isNotEmpty) Text(_a(context, 'dl_active'), style: theme.textTheme.titleMedium),
            for (final o in active) card(o),
            if (done.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.md),
              Text(_a(context, 'dl_today_done'), style: theme.textTheme.titleMedium),
              for (final o in done) card(o),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------- الوصفات ومحطات المطبخ ----------------

/// لكل وجبة: محطة التحضير في المطبخ، ومكوناتها اللي بتتخصم من المخزون مع كل بيع.
class RestaurantRecipesScreen extends StatefulWidget {
  const RestaurantRecipesScreen({super.key});

  @override
  State<RestaurantRecipesScreen> createState() => _RestaurantRecipesScreenState();
}

class _RestaurantRecipesScreenState extends State<RestaurantRecipesScreen> with _LiveScreen<RestaurantRecipesScreen> {
  List<Product> _products = const <Product>[];
  Map<int, List<RecipeLine>> _recipes = const <int, List<RecipeLine>>{};
  String _search = '';

  @override
  Future<void> reload() async {
    final db = context.read<AppDatabase>().db;
    final list = await context.read<ProductRepository>().list(branchId: context.read<BranchState>().currentBranchId);
    final recipes = <int, List<RecipeLine>>{};
    for (final p in list) {
      if (p.id == null) continue;
      final lines = await RecipeStock.lines(db, p.id!);
      if (lines.isNotEmpty) recipes[p.id!] = lines;
    }
    if (mounted) {
      setState(() {
        _products = list;
        _recipes = recipes;
      });
    }
  }

  Future<void> _edit(Product dish) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _RecipeDialog(dish: dish, products: _products, lines: _recipes[dish.id] ?? const <RecipeLine>[]),
    );
    if (saved == true && mounted) showAppSnackBar(context, _a(context, 'rc_saved'), type: AppSnackType.success);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = context.watch<AuthState>().currentUser;
    final canEdit = can(user, AppPermission.manageProducts);
    final t = _search.trim().toLowerCase();
    final dishes = _products.where((p) => t.isEmpty || p.name.toLowerCase().contains(t)).toList()
      ..sort((a, b) {
        final ra = _recipes.containsKey(a.id) ? 0 : 1;
        final rb = _recipes.containsKey(b.id) ? 0 : 1;
        return ra != rb ? ra - rb : a.name.compareTo(b.name);
      });
    return AppPage(
      title: _a(context, 'rc_title'),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: <Widget>[
          _hintCard(context, _a(context, 'rc_hint')),
          TextField(
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), labelText: _a(context, 'rc_search')),
            onChanged: (v) => setState(() => _search = v),
          ),
          const SizedBox(height: AppSpacing.md),
          for (final p in dishes)
            ListTile(
              leading: Icon(_recipes.containsKey(p.id) ? Icons.restaurant : Icons.fastfood_outlined),
              title: Text(p.name),
              subtitle: Text(
                <String>[
                  if ((p.kitchenStation ?? '').isNotEmpty) _a(context, 'rc_station_n', <String, Object>{'name': p.kitchenStation!}),
                  if (_recipes.containsKey(p.id))
                    _recipes[p.id]!.map((l) => '${l.ingredientName} ${Formatters.number(l.quantity)} ${l.unit}'.trim()).join('، ')
                  else
                    _a(context, 'rc_no_recipe'),
                ].join(' · '),
                style: theme.textTheme.bodySmall,
              ),
              trailing: canEdit ? const Icon(Icons.edit_outlined) : null,
              onTap: canEdit ? () => _edit(p) : null,
            ),
        ],
      ),
    );
  }
}

class _RecipeDialog extends StatefulWidget {
  const _RecipeDialog({required this.dish, required this.products, required this.lines});

  final Product dish;
  final List<Product> products;
  final List<RecipeLine> lines;

  @override
  State<_RecipeDialog> createState() => _RecipeDialogState();
}

class _RecipeDialogState extends State<_RecipeDialog> {
  late final TextEditingController _station = TextEditingController(text: widget.dish.kitchenStation ?? '');
  late bool _madeToOrder = widget.dish.serviceKind == kMadeToOrder || (widget.dish.serviceKind == null && widget.dish.stock <= 0 && widget.dish.minStock <= 0 && !widget.dish.isService);
  late final List<({int? id, TextEditingController qty})> _rows = <({int? id, TextEditingController qty})>[
    for (final l in widget.lines) (id: l.ingredientId, qty: TextEditingController(text: Formatters.number(l.quantity))),
  ];
  String? _error;

  @override
  void dispose() {
    _station.dispose();
    for (final r in _rows) {
      r.qty.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    try {
      final repo = context.read<ProductRepository>();
      final db = context.read<AppDatabase>().db;
      final station = _station.text.trim();
      final kind = _madeToOrder ? kMadeToOrder : (widget.dish.serviceKind == kMadeToOrder ? null : widget.dish.serviceKind);
      if ((widget.dish.kitchenStation ?? '') != station || kind != widget.dish.serviceKind) {
        await repo.update(Product(
          id: widget.dish.id,
          name: widget.dish.name,
          barcode: widget.dish.barcode,
          category: widget.dish.category,
          buyPrice: widget.dish.buyPrice,
          sellPrice: widget.dish.sellPrice,
          stock: widget.dish.stock,
          minStock: widget.dish.minStock,
          unit: widget.dish.unit,
          description: widget.dish.description,
          imageUrl: widget.dish.imageUrl,
          branchId: widget.dish.branchId,
          taxExempt: widget.dish.taxExempt,
          shelfCode: widget.dish.shelfCode,
          genericName: widget.dish.genericName,
          dosageForm: widget.dish.dosageForm,
          strength: widget.dish.strength,
          kitchenStation: station.isEmpty ? null : station,
          serviceKind: kind,
          onlineVisible: widget.dish.onlineVisible,
          requiresPrescription: widget.dish.requiresPrescription,
          createdAt: widget.dish.createdAt,
          updatedAt: DateTime.now(),
        ));
      }
      await RecipeStock.save(db, widget.dish.id!, <RecipeLine>[
        for (final r in _rows)
          if (r.id != null) RecipeLine(ingredientId: r.id!, quantity: _num(r.qty.text) ?? 0),
      ]);
      AppEvents.instance.notifyDataChanged('products');
      if (mounted) Navigator.of(context).pop(true);
    } on DataException catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ingredients = widget.products.where((p) => p.id != widget.dish.id && !p.isService).toList()..sort((a, b) => a.name.compareTo(b.name));
    final stations = <String>{
      for (final p in widget.products)
        if ((p.kitchenStation ?? '').isNotEmpty) p.kitchenStation!,
    }.toList();
    return AlertDialog(
      title: Text(widget.dish.name),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextField(
                controller: _station,
                decoration: InputDecoration(labelText: _a(context, 'rc_station'), helperText: _a(context, 'rc_station_hint')),
              ),
              if (stations.isNotEmpty)
                Wrap(
                  spacing: AppSpacing.xs,
                  children: <Widget>[for (final st in stations) ActionChip(label: Text(st), onPressed: () => _station.text = st)],
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _madeToOrder,
                title: Text(_a(context, 'rc_made_to_order')),
                subtitle: Text(_a(context, 'rc_made_to_order_hint')),
                onChanged: (v) => setState(() => _madeToOrder = v),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(_a(context, 'rc_ingredients'), style: Theme.of(context).textTheme.titleSmall),
              Text(_a(context, 'rc_ingredients_hint'), style: Theme.of(context).textTheme.bodySmall),
              for (var i = 0; i < _rows.length; i++)
                Row(
                  children: <Widget>[
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        value: ingredients.any((p) => p.id == _rows[i].id) ? _rows[i].id : null,
                        isExpanded: true,
                        decoration: InputDecoration(labelText: _a(context, 'rc_ingredient')),
                        items: <DropdownMenuItem<int>>[
                          for (final p in ingredients) DropdownMenuItem<int>(value: p.id, child: Text('${p.name} (${p.unit})', overflow: TextOverflow.ellipsis)),
                        ],
                        onChanged: (v) => setState(() => _rows[i] = (id: v, qty: _rows[i].qty)),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    SizedBox(
                      width: 90,
                      child: TextField(
                        controller: _rows[i].qty,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(labelText: _a(context, 'rc_qty')),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() {
                        _rows[i].qty.dispose();
                        _rows.removeAt(i);
                      }),
                    ),
                  ],
                ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () => setState(() => _rows.add((id: null, qty: TextEditingController(text: '1')))),
                  icon: const Icon(Icons.add),
                  label: Text(_a(context, 'rc_add_ingredient')),
                ),
              ),
              if (_error != null) Text(_error!, style: TextStyle(color: AppColors.of(context).danger)),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(MaterialLocalizations.of(context).cancelButtonLabel)),
        FilledButton(onPressed: _save, child: Text(MaterialLocalizations.of(context).saveButtonLabel)),
      ],
    );
  }
}

// ---------------- خدمات مكتبة المذاكرة ----------------

/// خدمات المكتبة بأسعارها: الواي فاي والمشروبات والفطار وغيرها. المشروبات
/// والفطار بتروح للمطبخ لما تتضاف على حساب الطالب.
class StudyServicesScreen extends StatefulWidget {
  const StudyServicesScreen({super.key});

  @override
  State<StudyServicesScreen> createState() => _StudyServicesScreenState();
}

const List<String> kStudyServiceKinds = <String>['wifi', 'drinks', 'breakfast', 'printing', 'other'];

class _StudyServicesScreenState extends State<StudyServicesScreen> with _LiveScreen<StudyServicesScreen> {
  List<Product> _items = const <Product>[];
  String? _kind;

  @override
  Future<void> reload() async {
    final list = await context.read<ProductRepository>().list(branchId: context.read<BranchState>().currentBranchId);
    if (mounted) setState(() => _items = list.where((p) => (p.serviceKind ?? '').isNotEmpty).toList());
  }

  Future<void> _edit([Product? p]) async {
    final name = TextEditingController(text: p?.name ?? '');
    final price = TextEditingController(text: p == null || p.sellPrice == 0 ? '' : Formatters.number(p.sellPrice));
    var kind = p?.serviceKind ?? _kind ?? 'drinks';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: Text(p == null ? _a(context, 'ss_add') : _a(context, 'ss_edit')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              DropdownButtonFormField<String>(
                value: kind,
                decoration: InputDecoration(labelText: _a(context, 'ss_kind')),
                items: <DropdownMenuItem<String>>[
                  for (final k in kStudyServiceKinds) DropdownMenuItem<String>(value: k, child: Text(_a(context, 'ss_kind_$k'))),
                ],
                onChanged: (v) => setDialog(() => kind = v ?? kind),
              ),
              TextField(controller: name, decoration: InputDecoration(labelText: _a(context, 'ss_name'), hintText: _a(context, 'ss_name_hint_$kind'))),
              TextField(
                controller: price,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: _a(context, 'ss_price')),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(_a(context, 'ss_kind_hint_$kind'), style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(MaterialLocalizations.of(context).cancelButtonLabel)),
            FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(MaterialLocalizations.of(context).saveButtonLabel)),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      try {
        final repo = context.read<ProductRepository>();
        // الواي فاي والطباعة خدمات من غير مخزون، والمشروبات والفطار أصناف للمطبخ.
        final isService = kind == 'wifi' || kind == 'printing' || kind == 'other';
        if (p == null) {
          await repo.create(
            name: name.text,
            category: _a(context, 'ss_kind_$kind'),
            sellPrice: _num(price.text) ?? 0,
            branchId: context.read<BranchState>().currentBranchId,
            serviceKind: kind,
            unit: isService ? SaleItemDraft.serviceUnit : SaleItemDraft.pieceUnit,
            kitchenStation: isService ? null : _a(context, 'ss_kind_$kind'),
          );
        } else {
          await repo.update(p.copyWith(
            name: name.text.trim().isEmpty ? p.name : name.text.trim(),
            sellPrice: _num(price.text) ?? p.sellPrice,
            serviceKind: kind,
          ));
        }
        AppEvents.instance.notifyDataChanged('products');
      } on DataException catch (e) {
        if (mounted) showAppSnackBar(context, e.message, type: AppSnackType.error);
      }
    }
    name.dispose();
    price.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = context.watch<AuthState>().currentUser;
    final canEdit = can(user, AppPermission.manageProducts);
    final list = _items.where((p) => _kind == null || p.serviceKind == _kind).toList();
    return AppPage(
      title: _a(context, 'ss_title'),
      floatingActionButton: canEdit ? FloatingActionButton.extended(onPressed: () => _edit(), icon: const Icon(Icons.add), label: Text(_a(context, 'ss_add'))) : null,
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: <Widget>[
          _hintCard(context, _a(context, 'ss_hint')),
          Wrap(
            spacing: AppSpacing.xs,
            children: <Widget>[
              ChoiceChip(label: Text(_a(context, 'ss_all')), selected: _kind == null, onSelected: (_) => setState(() => _kind = null)),
              for (final k in kStudyServiceKinds)
                ChoiceChip(label: Text(_a(context, 'ss_kind_$k')), selected: _kind == k, onSelected: (_) => setState(() => _kind = k)),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (list.isEmpty) Padding(padding: const EdgeInsets.all(AppSpacing.xxl), child: Center(child: Text(_a(context, 'ss_empty')))),
          for (final p in list)
            ListTile(
              leading: Icon(switch (p.serviceKind) {
                'wifi' => Icons.wifi,
                'drinks' => Icons.local_cafe_outlined,
                'breakfast' => Icons.breakfast_dining_outlined,
                'printing' => Icons.print_outlined,
                _ => Icons.room_service_outlined,
              }),
              title: Text(p.name),
              subtitle: Text(
                <String>[
                  _a(context, 'ss_kind_${p.serviceKind}'),
                  if (StudyKitchen.kinds.contains(p.serviceKind)) _a(context, 'ss_goes_to_kitchen'),
                ].join(' · '),
                style: theme.textTheme.bodySmall,
              ),
              trailing: Text(Formatters.money(p.sellPrice)),
              onTap: canEdit ? () => _edit(p) : null,
            ),
          const SizedBox(height: 72),
        ],
      ),
    );
  }
}

/// أنواع خدمات المكتبة اللي بتتحضر في المطبخ.
class StudyKitchen {
  StudyKitchen._();
  static const Set<String> kinds = <String>{'drinks', 'breakfast'};
}
