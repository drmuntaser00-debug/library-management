import 'package:sqflite/sqflite.dart';

import '../../models/sale.dart';
import '../../models/work_order.dart';
import '../../services/security/branch_scope.dart';
import '../../services/security/current_actor.dart';
import '../../state/app_events.dart';
import '../data_exception.dart';
import '../database/app_database.dart';
import '../database/id_ranges.dart';
import 'sales_repository.dart';

/// أوامر شغل الورشة: فتح أمر للعربية، بنود عمالة بالساعات وقطع من المخزون،
/// وتسليم بفاتورة واحدة تخصم القطع من المخزون وتدخل المبيعات.
class WorkOrderRepository {
  WorkOrderRepository(this._appDatabase, this._sales);

  final AppDatabase _appDatabase;
  final SalesRepository _sales;

  Database get _db => _appDatabase.db;

  /// مفتاح إعداد سعر ساعة العمالة المعلن، وساعات الفني اليومية.
  static const String laborRateSetting = 'ws_labor_rate';
  static const String techHoursSetting = 'ws_tech_hours';

  /// الرجوع خلال المدة دي من تسليم سابق لنفس العربية بيتحسب «رجوع».
  static const int comebackDays = 30;

  Future<List<WorkOrder>> list({List<String>? statuses, String? search, int? branchId, int limit = 200}) async {
    final where = <String>['deleted_at IS NULL'];
    final args = <Object?>[];
    if (statuses != null && statuses.isNotEmpty) {
      where.add('status IN (${List<String>.filled(statuses.length, '?').join(',')})');
      args.addAll(statuses);
    }
    final term = search?.trim() ?? '';
    if (term.isNotEmpty) {
      where.add('(vehicle_plate LIKE ? OR customer_name LIKE ? OR customer_phone LIKE ? OR order_no LIKE ?)');
      args.addAll(List<Object?>.filled(4, '%$term%'));
    }
    final branch = BranchScope.effectiveBranchId(branchId);
    if (branch != null) {
      where.add('(branch_id IS NULL OR branch_id = ?)');
      args.add(branch);
    }
    final rows = await _db.query(
      'work_orders',
      where: where.join(' AND '),
      whereArgs: args,
      orderBy: 'opened_at DESC, id DESC',
      limit: limit,
    );
    return rows.map(WorkOrder.fromMap).toList();
  }

  Future<WorkOrder?> getById(int id) async {
    final rows = await _db.query('work_orders', where: 'id = ? AND deleted_at IS NULL', whereArgs: <Object?>[id], limit: 1);
    return rows.isEmpty ? null : WorkOrder.fromMap(rows.first);
  }

  Future<List<WorkOrderItem>> items(int workOrderId) async {
    final rows = await _db.query(
      'work_order_items',
      where: 'work_order_id = ?',
      whereArgs: <Object?>[workOrderId],
      orderBy: 'id ASC',
    );
    return rows.map(WorkOrderItem.fromMap).toList();
  }

  static String _normPlate(String? plate) => (plate ?? '').replaceAll(RegExp(r'\s+'), '').toUpperCase();

  Future<WorkOrder> create({
    required String customerName,
    String? customerPhone,
    int? subscriberId,
    String? vehiclePlate,
    String? vehicleModel,
    int? odometer,
    String? complaint,
    int? technicianId,
    String? technicianName,
    double laborRate = 0,
    String? notes,
    int? branchId,
    DateTime? openedAt,
  }) async {
    if (customerName.trim().isEmpty) throw const DataException('err_appt_customer_required');
    if (laborRate < 0) throw const DataException('err_price_negative');
    final opened = openedAt ?? DateTime.now();
    final now = DateTime.now().toIso8601String();
    final branch = BranchScope.resolveWritableBranch(branchId);
    final plate = _normPlate(vehiclePlate);
    final id = await _db.transaction<int>((txn) async {
      int? comebackOf;
      if (plate.isNotEmpty) {
        final since = opened.subtract(const Duration(days: comebackDays)).toIso8601String();
        final prev = await txn.query(
          'work_orders',
          columns: <String>['id'],
          where: "deleted_at IS NULL AND status = 'delivered' AND vehicle_plate = ? AND delivered_at >= ?",
          whereArgs: <Object?>[plate, since],
          orderBy: 'delivered_at DESC',
          limit: 1,
        );
        if (prev.isNotEmpty) comebackOf = (prev.first['id'] as num).toInt();
      }
      final slot = await IdRanges.currentSlot(txn);
      final next = (await IdRanges.localMax(txn, 'work_orders', slot)) + 1;
      final serial = next.toString().padLeft(4, '0');
      final orderNo = slot == 0 ? 'WO-$serial' : 'WO-D$slot-$serial';
      return txn.insert('work_orders', <String, Object?>{
        ...CurrentActor.columns,
        'branch_id': branch,
        'order_no': orderNo,
        'subscriber_id': subscriberId,
        'customer_name': customerName.trim(),
        'customer_phone': _clean(customerPhone),
        'vehicle_plate': plate.isEmpty ? null : plate,
        'vehicle_model': _clean(vehicleModel),
        'odometer': odometer,
        'complaint': _clean(complaint),
        'technician_id': technicianId,
        'technician_name': _clean(technicianName),
        'status': WorkOrderStatus.open,
        'labor_rate': laborRate,
        'opened_at': opened.toIso8601String(),
        'comeback_of': comebackOf,
        'notes': _clean(notes),
        'created_at': now,
        'updated_at': now,
      });
    });
    AppEvents.instance.notifyDataChanged('work_orders');
    return (await getById(id))!;
  }

  Future<WorkOrder> _requireActive(int id) async {
    final order = await getById(id);
    if (order == null) throw const DataException('err_wo_not_found');
    if (!order.isActive) throw const DataException('err_wo_closed');
    return order;
  }

  /// بند عمالة: [hours] ساعات محسوبة على العميل بسعر [rate] للساعة.
  Future<void> addLabor(int workOrderId, {required String description, required double hours, required double rate}) async {
    await _requireActive(workOrderId);
    if (description.trim().isEmpty) throw const DataException('err_wo_desc_required');
    if (hours <= 0) throw const DataException('err_qty_positive');
    if (rate < 0) throw const DataException('err_price_negative');
    await _insertItem(workOrderId, WorkItemKind.labor, null, description.trim(), hours, rate, 0);
  }

  /// بند قطعة: من المخزون ([productId]) أو قطعة من بره بدون مخزون.
  Future<void> addPart(
    int workOrderId, {
    int? productId,
    required String description,
    required double quantity,
    required double price,
    double cost = 0,
  }) async {
    await _requireActive(workOrderId);
    if (description.trim().isEmpty) throw const DataException('err_wo_desc_required');
    if (quantity <= 0) throw const DataException('err_qty_positive');
    if (price < 0 || cost < 0) throw const DataException('err_price_negative');
    var unitCost = cost;
    if (productId != null && unitCost == 0) {
      final rows = await _db.query('products', columns: <String>['buy_price'], where: 'id = ?', whereArgs: <Object?>[productId], limit: 1);
      if (rows.isNotEmpty) unitCost = ((rows.first['buy_price'] as num?) ?? 0).toDouble();
    }
    await _insertItem(workOrderId, WorkItemKind.part, productId, description.trim(), quantity, price, unitCost);
  }

  Future<void> _insertItem(int orderId, String kind, int? productId, String desc, double qty, double price, double cost) async {
    final now = DateTime.now().toIso8601String();
    await _db.insert('work_order_items', <String, Object?>{
      'work_order_id': orderId,
      'kind': kind,
      'product_id': productId,
      'description': desc,
      'quantity': qty,
      'unit_price': price,
      'unit_cost': cost,
      'created_at': now,
      'updated_at': now,
    });
    await _touch(orderId);
  }

  Future<void> removeItem(int itemId) async {
    final rows = await _db.query('work_order_items', where: 'id = ?', whereArgs: <Object?>[itemId], limit: 1);
    if (rows.isEmpty) return;
    final orderId = (rows.first['work_order_id'] as num).toInt();
    await _requireActive(orderId);
    await _db.delete('work_order_items', where: 'id = ?', whereArgs: <Object?>[itemId]);
    await _touch(orderId);
  }

  Future<void> _touch(int orderId) async {
    await _db.update('work_orders', <String, Object?>{'updated_at': DateTime.now().toIso8601String()},
        where: 'id = ?', whereArgs: <Object?>[orderId]);
    AppEvents.instance.notifyDataChanged('work_orders');
  }

  /// تغيير حالة أمر شغل مفتوح (شغال، مستني قطع، جاهز، ملغي). التسليم من [deliver].
  Future<WorkOrder> setStatus(int id, String status) async {
    if (status == WorkOrderStatus.delivered || !WorkOrderStatus.all.contains(status)) {
      throw const DataException('err_wo_bad_status');
    }
    await _requireActive(id);
    await _db.update('work_orders', <String, Object?>{'status': status, 'updated_at': DateTime.now().toIso8601String()},
        where: 'id = ?', whereArgs: <Object?>[id]);
    AppEvents.instance.notifyDataChanged('work_orders');
    return (await getById(id))!;
  }

  /// تسليم العربية: فاتورة بكل البنود (القطع من المخزون بتتخصم)، وقفل الأمر.
  Future<WorkOrder> deliver(int id, {String paymentMethod = 'cash', double? paidAmount, DateTime? at}) async {
    final order = await _requireActive(id);
    final lines = await items(id);
    if (lines.isEmpty) throw const DataException('err_cart_empty');
    final drafts = <SaleItemDraft>[
      for (final l in lines)
        if (!l.isLabor && l.productId != null)
          SaleItemDraft(productId: l.productId!, productName: l.description, quantity: l.quantity, unitPrice: l.unitPrice)
        else
          SaleItemDraft.service(productName: l.description, quantity: l.quantity, unitPrice: l.unitPrice),
    ];
    final total = lines.fold<double>(0, (t, l) => t + l.total);
    final sale = await _sales.createSale(
      subscriberId: order.subscriberId,
      customerName: order.customerName,
      items: drafts,
      paymentMethod: paymentMethod,
      paidAmount: paidAmount ?? total,
      branchId: order.branchId,
      orderType: 'work_order',
      notes: order.orderNo,
      saleDate: at,
      idempotencyKey: 'work-order-$id',
    );
    final when = (at ?? DateTime.now()).toIso8601String();
    await _db.update(
      'work_orders',
      <String, Object?>{
        'status': WorkOrderStatus.delivered,
        'delivered_at': when,
        'sale_id': sale.id,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    AppEvents.instance.notifyDataChanged('work_orders');
    return (await getById(id))!;
  }

  static String? _clean(String? v) => (v == null || v.trim().isEmpty) ? null : v.trim();
}
