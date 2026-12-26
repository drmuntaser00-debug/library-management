import '../utils/type_parsers.dart';

/// حالات أمر الشغل في الورشة.
class WorkOrderStatus {
  WorkOrderStatus._();

  static const String open = 'open';
  static const String inProgress = 'in_progress';
  static const String waitingParts = 'waiting_parts';
  static const String ready = 'ready';
  static const String delivered = 'delivered';
  static const String cancelled = 'cancelled';

  static const List<String> active = <String>[open, inProgress, waitingParts, ready];
  static const List<String> all = <String>[open, inProgress, waitingParts, ready, delivered, cancelled];
}

/// نوع بند أمر الشغل.
class WorkItemKind {
  WorkItemKind._();

  static const String labor = 'labor';
  static const String part = 'part';
}

class WorkOrder {
  const WorkOrder({
    this.id,
    this.branchId,
    required this.orderNo,
    this.subscriberId,
    required this.customerName,
    this.customerPhone,
    this.vehiclePlate,
    this.vehicleModel,
    this.odometer,
    this.complaint,
    this.technicianId,
    this.technicianName,
    this.status = WorkOrderStatus.open,
    this.laborRate = 0,
    required this.openedAt,
    this.deliveredAt,
    this.saleId,
    this.comebackOf,
    this.notes,
  });

  final int? id;
  final int? branchId;
  final String orderNo;
  final int? subscriberId;
  final String customerName;
  final String? customerPhone;
  final String? vehiclePlate;
  final String? vehicleModel;
  final int? odometer;
  final String? complaint;
  final int? technicianId;
  final String? technicianName;
  final String status;

  /// سعر ساعة العمالة المعلن وقت فتح الأمر.
  final double laborRate;
  final DateTime openedAt;
  final DateTime? deliveredAt;
  final int? saleId;

  /// لو العربية رجعت خلال 30 يوم من أمر سابق: رقم الأمر السابق.
  final int? comebackOf;
  final String? notes;

  bool get isActive => WorkOrderStatus.active.contains(status);

  factory WorkOrder.fromMap(Map<String, dynamic> map) => WorkOrder(
        id: parseIntOrNull(map['id']),
        branchId: parseIntOrNull(map['branch_id']),
        orderNo: (map['order_no'] as String?) ?? '',
        subscriberId: parseIntOrNull(map['subscriber_id']),
        customerName: (map['customer_name'] as String?) ?? '',
        customerPhone: map['customer_phone'] as String?,
        vehiclePlate: map['vehicle_plate'] as String?,
        vehicleModel: map['vehicle_model'] as String?,
        odometer: parseIntOrNull(map['odometer']),
        complaint: map['complaint'] as String?,
        technicianId: parseIntOrNull(map['technician_id']),
        technicianName: map['technician_name'] as String?,
        status: (map['status'] as String?) ?? WorkOrderStatus.open,
        laborRate: ((map['labor_rate'] as num?) ?? 0).toDouble(),
        openedAt: parseDate(map['opened_at']) ?? DateTime.now(),
        deliveredAt: parseDate(map['delivered_at']),
        saleId: parseIntOrNull(map['sale_id']),
        comebackOf: parseIntOrNull(map['comeback_of']),
        notes: map['notes'] as String?,
      );
}

class WorkOrderItem {
  const WorkOrderItem({
    this.id,
    required this.workOrderId,
    required this.kind,
    this.productId,
    required this.description,
    this.quantity = 1,
    this.unitPrice = 0,
    this.unitCost = 0,
  });

  final int? id;
  final int workOrderId;
  final String kind;
  final int? productId;
  final String description;

  /// للعمالة: عدد الساعات المحسوبة على العميل. للقطع: الكمية.
  final double quantity;
  final double unitPrice;
  final double unitCost;

  bool get isLabor => kind == WorkItemKind.labor;
  double get total => quantity * unitPrice;

  factory WorkOrderItem.fromMap(Map<String, dynamic> map) => WorkOrderItem(
        id: parseIntOrNull(map['id']),
        workOrderId: parseIntOrNull(map['work_order_id']) ?? 0,
        kind: (map['kind'] as String?) ?? WorkItemKind.part,
        productId: parseIntOrNull(map['product_id']),
        description: (map['description'] as String?) ?? '',
        quantity: ((map['quantity'] as num?) ?? 0).toDouble(),
        unitPrice: ((map['unit_price'] as num?) ?? 0).toDouble(),
        unitCost: ((map['unit_cost'] as num?) ?? 0).toDouble(),
      );
}
