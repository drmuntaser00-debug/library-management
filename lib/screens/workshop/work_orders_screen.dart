import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/data_exception.dart';
import '../../data/database/app_database.dart';
import '../../data/repositories/employee_repository.dart';
import '../../data/repositories/product_repository.dart';
import '../../data/repositories/sales_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../data/repositories/work_order_repository.dart';
import '../../l10n/workshop_strings.dart';
import '../../models/employee.dart';
import '../../models/product.dart';
import '../../models/work_order.dart';
import '../../state/app_events.dart';
import '../../state/branch_state.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_page.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/payment_method_dialog.dart';
import '../../widgets/surface_card.dart';

WorkOrderRepository _repoOf(BuildContext context) =>
    WorkOrderRepository(context.read<AppDatabase>(), context.read<SalesRepository>());

Color _statusColor(BuildContext context, String status) {
  final colors = AppColors.of(context);
  return switch (status) {
    WorkOrderStatus.delivered => colors.success,
    WorkOrderStatus.ready => colors.info,
    WorkOrderStatus.waitingParts => colors.warning,
    WorkOrderStatus.cancelled => colors.muted,
    _ => Theme.of(context).colorScheme.primary,
  };
}

Widget _statusChip(BuildContext context, String status) {
  final tint = _statusColor(context, status);
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 2),
    decoration: BoxDecoration(color: tint.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(AppSpacing.radiusSm)),
    child: Text(wot('wo_status_$status'), style: Theme.of(context).textTheme.labelSmall?.copyWith(color: tint)),
  );
}

/// قائمة أوامر الشغل في الورشة.
class WorkOrdersScreen extends StatefulWidget {
  const WorkOrdersScreen({super.key});

  @override
  State<WorkOrdersScreen> createState() => _WorkOrdersScreenState();
}

class _WorkOrdersScreenState extends State<WorkOrdersScreen> {
  String _filter = 'active';
  String _search = '';
  List<WorkOrder> _orders = const <WorkOrder>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    AppEvents.instance.addListener(_onData);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  @override
  void dispose() {
    AppEvents.instance.removeListener(_onData);
    super.dispose();
  }

  void _onData() {
    if (mounted && !_loading) _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final statuses = switch (_filter) {
        'active' => WorkOrderStatus.active,
        'delivered' => <String>[WorkOrderStatus.delivered],
        _ => null,
      };
      final orders = await _repoOf(context).list(
        statuses: statuses,
        search: _search,
        branchId: context.read<BranchState>().currentBranchId,
      );
      if (mounted) setState(() => _orders = orders);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _new() async {
    final staff = (await context.read<EmployeeRepository>().list()).where((e) => e.isActive).toList();
    if (!mounted) return;
    final rate = await context.read<SettingsRepository>().getDouble(WorkOrderRepository.laborRateSetting, fallback: 0);
    if (!mounted) return;
    final draft = await showModalBottomSheet<_NewOrder>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _NewOrderSheet(staff: staff, defaultRate: rate),
    );
    if (draft == null || !mounted) return;
    try {
      final order = await _repoOf(context).create(
        customerName: draft.customer,
        customerPhone: draft.phone,
        vehiclePlate: draft.plate,
        vehicleModel: draft.model,
        odometer: draft.odometer,
        complaint: draft.complaint,
        technicianId: draft.technician?.id,
        technicianName: draft.technician?.name,
        laborRate: draft.rate,
        branchId: context.read<BranchState>().currentBranchId,
      );
      if (!mounted) return;
      showAppSnackBar(context, wot('wo_saved'), type: AppSnackType.success);
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => WorkOrderDetailScreen(orderId: order.id!)));
      _load();
    } on DataException catch (e) {
      if (mounted) showAppSnackBar(context, e.message, type: AppSnackType.error);
    }
  }

  Future<void> _settings() async {
    final settings = context.read<SettingsRepository>();
    final rate = await settings.getDouble(WorkOrderRepository.laborRateSetting, fallback: 0);
    final hours = await settings.getDouble(WorkOrderRepository.techHoursSetting, fallback: 8);
    if (!mounted) return;
    final rateCtl = TextEditingController(text: rate == 0 ? '' : Formatters.number(rate));
    final hoursCtl = TextEditingController(text: Formatters.number(hours));
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(wot('wo_settings')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              controller: rateCtl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: wot('wo_default_rate')),
            ),
            TextField(
              controller: hoursCtl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: wot('wo_tech_hours')),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(wot('wo_settings_hint'), style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(wot('wo_back'))),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(wot('wo_confirm'))),
        ],
      ),
    );
    final newRate = double.tryParse(rateCtl.text.trim().replaceAll(',', '.'));
    final newHours = double.tryParse(hoursCtl.text.trim().replaceAll(',', '.'));
    rateCtl.dispose();
    hoursCtl.dispose();
    if (ok != true) return;
    if (newRate != null && newRate >= 0) await settings.setValue(WorkOrderRepository.laborRateSetting, '$newRate');
    if (newHours != null && newHours > 0 && newHours <= 24) {
      await settings.setValue(WorkOrderRepository.techHoursSetting, '$newHours');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppPage(
      title: wot('wo_title'),
      actions: <Widget>[IconButton(tooltip: wot('wo_settings'), icon: const Icon(Icons.tune), onPressed: _settings)],
      floatingActionButton: FloatingActionButton.extended(onPressed: _new, icon: const Icon(Icons.add), label: Text(wot('wo_new'))),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, 96),
          children: <Widget>[
            TextField(
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: wot('wo_search')),
              onChanged: (v) {
                _search = v;
                _load();
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.xs,
              children: <Widget>[
                for (final f in <String>['active', 'delivered', 'all'])
                  ChoiceChip(
                    label: Text(wot('wo_filter_$f')),
                    selected: _filter == f,
                    onSelected: (_) {
                      setState(() => _filter = f);
                      _load();
                    },
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            if (_orders.isEmpty && !_loading)
              Padding(padding: const EdgeInsets.all(AppSpacing.xxl), child: Center(child: Text(wot('wo_empty'))))
            else
              for (final o in _orders)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: SurfaceCard(
                    onTap: () async {
                      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => WorkOrderDetailScreen(orderId: o.id!)));
                      _load();
                    },
                    child: Row(
                      children: <Widget>[
                        const Icon(Icons.directions_car_outlined),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                <String>[o.orderNo, if (o.vehiclePlate != null) o.vehiclePlate!].join(' · '),
                                style: theme.textTheme.titleSmall,
                              ),
                              Text(
                                <String>[o.customerName, if (o.vehicleModel != null) o.vehicleModel!, Formatters.date(o.openedAt)].join(' · '),
                                style: theme.textTheme.bodySmall,
                              ),
                              if (o.comebackOf != null)
                                Text(
                                  wot('wo_comeback', <String, Object>{'no': '#${o.comebackOf}'}),
                                  style: theme.textTheme.bodySmall?.copyWith(color: AppColors.of(context).warning),
                                ),
                            ],
                          ),
                        ),
                        _statusChip(context, o.status),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _NewOrder {
  const _NewOrder({
    required this.customer,
    this.phone,
    this.plate,
    this.model,
    this.odometer,
    this.complaint,
    this.technician,
    required this.rate,
  });
  final String customer;
  final String? phone;
  final String? plate;
  final String? model;
  final int? odometer;
  final String? complaint;
  final Employee? technician;
  final double rate;
}

class _NewOrderSheet extends StatefulWidget {
  const _NewOrderSheet({required this.staff, required this.defaultRate});
  final List<Employee> staff;
  final double defaultRate;

  @override
  State<_NewOrderSheet> createState() => _NewOrderSheetState();
}

class _NewOrderSheetState extends State<_NewOrderSheet> {
  final _customer = TextEditingController();
  final _phone = TextEditingController();
  final _plate = TextEditingController();
  final _model = TextEditingController();
  final _odo = TextEditingController();
  final _complaint = TextEditingController();
  late final TextEditingController _rate =
      TextEditingController(text: widget.defaultRate > 0 ? Formatters.number(widget.defaultRate) : '');
  Employee? _tech;

  @override
  void dispose() {
    for (final c in <TextEditingController>[_customer, _phone, _plate, _model, _odo, _complaint, _rate]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.lg,
        right: AppSpacing.lg,
        top: AppSpacing.lg,
        bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.lg,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(wot('wo_new'), style: Theme.of(context).textTheme.titleMedium),
            TextField(controller: _customer, decoration: InputDecoration(labelText: wot('wo_customer'))),
            TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: wot('wo_phone'))),
            Row(
              children: <Widget>[
                Expanded(child: TextField(controller: _plate, decoration: InputDecoration(labelText: wot('wo_plate')))),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: TextField(
                    controller: _odo,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: wot('wo_odometer')),
                  ),
                ),
              ],
            ),
            TextField(controller: _model, decoration: InputDecoration(labelText: wot('wo_model'))),
            TextField(controller: _complaint, maxLines: 2, decoration: InputDecoration(labelText: wot('wo_complaint'))),
            DropdownButtonFormField<int?>(
              initialValue: null,
              decoration: InputDecoration(labelText: wot('wo_technician')),
              items: <DropdownMenuItem<int?>>[
                DropdownMenuItem<int?>(value: null, child: Text(wot('wo_no_technician'))),
                for (final e in widget.staff) DropdownMenuItem<int?>(value: e.id, child: Text(e.name)),
              ],
              onChanged: (id) => _tech = widget.staff.where((e) => e.id == id).firstOrNull,
            ),
            TextField(
              controller: _rate,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: wot('wo_labor_rate')),
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton(
              onPressed: () {
                if (_customer.text.trim().isEmpty) return;
                Navigator.of(context).pop(_NewOrder(
                  customer: _customer.text.trim(),
                  phone: _phone.text.trim(),
                  plate: _plate.text.trim(),
                  model: _model.text.trim(),
                  odometer: int.tryParse(_odo.text.trim()),
                  complaint: _complaint.text.trim(),
                  technician: _tech,
                  rate: double.tryParse(_rate.text.trim().replaceAll(',', '.')) ?? 0,
                ));
              },
              child: Text(wot('wo_save')),
            ),
          ],
        ),
      ),
    );
  }
}

/// تفاصيل أمر شغل: البنود، الحالة، والتسليم بفاتورة.
class WorkOrderDetailScreen extends StatefulWidget {
  const WorkOrderDetailScreen({super.key, required this.orderId});
  final int orderId;

  @override
  State<WorkOrderDetailScreen> createState() => _WorkOrderDetailScreenState();
}

class _WorkOrderDetailScreenState extends State<WorkOrderDetailScreen> {
  WorkOrder? _order;
  List<WorkOrderItem> _items = const <WorkOrderItem>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  Future<void> _load() async {
    final repo = _repoOf(context);
    final order = await repo.getById(widget.orderId);
    final items = await repo.items(widget.orderId);
    if (mounted) {
      setState(() {
        _order = order;
        _items = items;
      });
    }
  }

  Future<void> _run(Future<void> Function() action, {String? done}) async {
    try {
      await action();
      if (!mounted) return;
      if (done != null) showAppSnackBar(context, done, type: AppSnackType.success);
      await _load();
    } on DataException catch (e) {
      if (mounted) showAppSnackBar(context, e.message, type: AppSnackType.error);
    }
  }

  Future<void> _addLabor() async {
    final order = _order!;
    final desc = TextEditingController();
    final hours = TextEditingController(text: '1');
    final rate = TextEditingController(text: order.laborRate > 0 ? Formatters.number(order.laborRate) : '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(wot('wo_add_labor')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(controller: desc, decoration: InputDecoration(labelText: wot('wo_labor_desc'))),
            TextField(controller: hours, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: wot('wo_hours'))),
            TextField(controller: rate, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: wot('wo_rate'))),
          ],
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(wot('wo_back'))),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(wot('wo_add'))),
        ],
      ),
    );
    final d = desc.text, h = double.tryParse(hours.text.replaceAll(',', '.')) ?? 0, r = double.tryParse(rate.text.replaceAll(',', '.')) ?? 0;
    desc.dispose();
    hours.dispose();
    rate.dispose();
    if (ok == true && mounted) {
      await _run(() => _repoOf(context).addLabor(order.id!, description: d, hours: h, rate: r));
    }
  }

  Future<void> _addPart() async {
    final order = _order!;
    final products = await context.read<ProductRepository>().list(branchId: context.read<BranchState>().currentBranchId);
    if (!mounted) return;
    final draft = await showModalBottomSheet<_PartDraft>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _PartSheet(products: products.where((p) => !p.isService).toList()),
    );
    if (draft == null || !mounted) return;
    await _run(() => _repoOf(context).addPart(
          order.id!,
          productId: draft.product?.id,
          description: draft.description,
          quantity: draft.quantity,
          price: draft.price,
          cost: draft.cost,
        ));
  }

  Future<void> _deliver() async {
    final order = _order!;
    final method = await showPaymentMethodDialog(context, hasCustomer: order.subscriberId != null);
    if (method == null || !mounted) return;
    final total = _items.fold<double>(0, (t, l) => t + l.total);
    await _run(
      () => _repoOf(context).deliver(order.id!, paymentMethod: method, paidAmount: method == 'credit' ? 0 : total),
      done: wot('wo_delivered_ok'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final order = _order;
    if (order == null) {
      return AppPage(title: wot('wo_title'), body: const Center(child: CircularProgressIndicator()));
    }
    final labor = _items.where((l) => l.isLabor).fold<double>(0, (t, l) => t + l.total);
    final parts = _items.where((l) => !l.isLabor).fold<double>(0, (t, l) => t + l.total);
    return AppPage(
      title: order.orderNo,
      actions: <Widget>[
        if (order.isActive)
          PopupMenuButton<String>(
            tooltip: wot('wo_change_status'),
            icon: const Icon(Icons.flag_outlined),
            onSelected: (s) => _run(() => _repoOf(context).setStatus(order.id!, s)),
            itemBuilder: (_) => <PopupMenuEntry<String>>[
              for (final s in <String>[
                WorkOrderStatus.open,
                WorkOrderStatus.inProgress,
                WorkOrderStatus.waitingParts,
                WorkOrderStatus.ready,
                WorkOrderStatus.cancelled,
              ])
                if (s != order.status) PopupMenuItem<String>(value: s, child: Text(wot('wo_status_$s'))),
            ],
          ),
      ],
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: <Widget>[
          SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        <String>[if (order.vehiclePlate != null) order.vehiclePlate!, if (order.vehicleModel != null) order.vehicleModel!].join(' · '),
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    _statusChip(context, order.status),
                  ],
                ),
                Text(<String>[order.customerName, if (order.customerPhone != null) order.customerPhone!].join(' · ')),
                if (order.odometer != null) Text('${wot('wo_odometer')}: ${Formatters.number(order.odometer!)}'),
                if (order.technicianName != null) Text('${wot('wo_technician')}: ${order.technicianName}'),
                if (order.complaint != null) ...<Widget>[
                  const SizedBox(height: AppSpacing.xs),
                  Text(order.complaint!, style: theme.textTheme.bodySmall),
                ],
                if (order.comebackOf != null)
                  Text(
                    wot('wo_comeback', <String, Object>{'no': '#${order.comebackOf}'}),
                    style: theme.textTheme.bodySmall?.copyWith(color: AppColors.of(context).warning),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(wot('wo_lines'), style: theme.textTheme.titleSmall),
          for (final l in _items)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(l.isLabor ? Icons.build_outlined : Icons.settings_outlined),
              title: Text(l.description),
              subtitle: Text(l.isLabor
                  ? '${wot('wo_hours_unit', <String, Object>{'h': Formatters.number(l.quantity)})} × ${Formatters.money(l.unitPrice)}'
                  : '${Formatters.number(l.quantity)} × ${Formatters.money(l.unitPrice)}'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(Formatters.money(l.total)),
                  if (order.isActive)
                    IconButton(
                      tooltip: wot('wo_remove_line'),
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => _run(() => _repoOf(context).removeItem(l.id!)),
                    ),
                ],
              ),
            ),
          if (order.isActive)
            Wrap(
              spacing: AppSpacing.sm,
              children: <Widget>[
                OutlinedButton.icon(onPressed: _addLabor, icon: const Icon(Icons.build_outlined), label: Text(wot('wo_add_labor'))),
                OutlinedButton.icon(onPressed: _addPart, icon: const Icon(Icons.settings_outlined), label: Text(wot('wo_add_part'))),
              ],
            ),
          const Divider(height: AppSpacing.xl),
          _total(context, wot('wo_labor_total'), labor),
          _total(context, wot('wo_parts_total'), parts),
          _total(context, wot('wo_total'), labor + parts, bold: true),
          const SizedBox(height: AppSpacing.md),
          if (order.isActive && _items.isNotEmpty)
            FilledButton.icon(onPressed: _deliver, icon: const Icon(Icons.receipt_long_outlined), label: Text(wot('wo_deliver'))),
        ],
      ),
    );
  }

  Widget _total(BuildContext context, String label, double value, {bool bold = false}) {
    final style = bold ? Theme.of(context).textTheme.titleMedium : Theme.of(context).textTheme.bodyMedium;
    return Row(
      children: <Widget>[
        Expanded(child: Text(label, style: style)),
        Text(Formatters.money(value), style: style),
      ],
    );
  }
}

class _PartDraft {
  const _PartDraft({this.product, required this.description, required this.quantity, required this.price, required this.cost});
  final Product? product;
  final String description;
  final double quantity;
  final double price;
  final double cost;
}

class _PartSheet extends StatefulWidget {
  const _PartSheet({required this.products});
  final List<Product> products;

  @override
  State<_PartSheet> createState() => _PartSheetState();
}

class _PartSheetState extends State<_PartSheet> {
  bool _fromStock = true;
  Product? _product;
  final _desc = TextEditingController();
  final _qty = TextEditingController(text: '1');
  final _price = TextEditingController();
  final _cost = TextEditingController();

  @override
  void dispose() {
    for (final c in <TextEditingController>[_desc, _qty, _price, _cost]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.lg,
        right: AppSpacing.lg,
        top: AppSpacing.lg,
        bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.lg,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(wot('wo_add_part'), style: Theme.of(context).textTheme.titleMedium),
            Wrap(
              spacing: AppSpacing.xs,
              children: <Widget>[
                ChoiceChip(label: Text(wot('wo_part_from_stock')), selected: _fromStock, onSelected: (_) => setState(() => _fromStock = true)),
                ChoiceChip(label: Text(wot('wo_part_outside')), selected: !_fromStock, onSelected: (_) => setState(() => _fromStock = false)),
              ],
            ),
            if (_fromStock)
              Autocomplete<Product>(
                displayStringForOption: (p) => p.name,
                optionsBuilder: (v) {
                  final q = v.text.trim().toLowerCase();
                  if (q.isEmpty) return widget.products.take(20);
                  return widget.products
                      .where((p) => p.name.toLowerCase().contains(q) || (p.barcode ?? '').contains(q))
                      .take(20);
                },
                onSelected: (p) => setState(() {
                  _product = p;
                  _desc.text = p.name;
                  _price.text = Formatters.number(p.sellPrice);
                }),
                fieldViewBuilder: (context, controller, focus, _) => TextField(
                  controller: controller,
                  focusNode: focus,
                  decoration: InputDecoration(labelText: wot('wo_pick_product')),
                ),
              )
            else ...<Widget>[
              TextField(controller: _desc, decoration: InputDecoration(labelText: wot('wo_part_desc'))),
              TextField(controller: _cost, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: wot('wo_cost'))),
            ],
            Row(
              children: <Widget>[
                Expanded(child: TextField(controller: _qty, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: wot('wo_qty')))),
                const SizedBox(width: AppSpacing.md),
                Expanded(child: TextField(controller: _price, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: wot('wo_price')))),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton(
              onPressed: () {
                if (_fromStock && _product == null) return;
                final desc = _desc.text.trim();
                if (desc.isEmpty) return;
                Navigator.of(context).pop(_PartDraft(
                  product: _fromStock ? _product : null,
                  description: desc,
                  quantity: double.tryParse(_qty.text.replaceAll(',', '.')) ?? 0,
                  price: double.tryParse(_price.text.replaceAll(',', '.')) ?? 0,
                  cost: _fromStock ? 0 : (double.tryParse(_cost.text.replaceAll(',', '.')) ?? 0),
                ));
              },
              child: Text(wot('wo_add')),
            ),
          ],
        ),
      ),
    );
  }
}
