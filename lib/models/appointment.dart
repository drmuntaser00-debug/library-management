import '../utils/type_parsers.dart';

/// حالات الموعد: محجوز ← وصل ← تم (فاتورة)، أو ملغي، أو لم يحضر.
class AppointmentStatus {
  AppointmentStatus._();

  static const String booked = 'booked';
  static const String arrived = 'arrived';
  static const String completed = 'completed';
  static const String cancelled = 'cancelled';
  static const String noShow = 'no_show';

  static const List<String> all = <String>[booked, arrived, completed, cancelled, noShow];

  /// الحالات اللي بتشغل وقت الموظف (تمنع التعارض).
  static const Set<String> occupying = <String>{booked, arrived, completed};
}

/// مصدر الحجز.
class AppointmentSource {
  AppointmentSource._();

  static const String phone = 'phone';
  static const String walkIn = 'walk_in';
  static const String online = 'online';

  static const List<String> all = <String>[phone, walkIn, online];
}

class Appointment {
  const Appointment({
    this.id,
    this.branchId,
    this.subscriberId,
    required this.customerName,
    this.customerPhone,
    this.employeeId,
    this.employeeName,
    required this.serviceName,
    this.price = 0,
    required this.startAt,
    required this.endAt,
    this.status = AppointmentStatus.booked,
    this.source = AppointmentSource.phone,
    this.saleId,
    this.notes,
    this.createdAt,
    this.remindedAt,
  });

  final int? id;
  final int? branchId;
  final int? subscriberId;
  final String customerName;
  final String? customerPhone;
  final int? employeeId;
  final String? employeeName;
  final String serviceName;
  final double price;
  final DateTime startAt;
  final DateTime endAt;
  final String status;
  final String source;
  final int? saleId;
  final String? notes;
  final DateTime? createdAt;

  /// وقت إرسال تذكير الموعد للعميل (واتساب أو رسالة).
  final DateTime? remindedAt;

  Duration get duration => endAt.difference(startAt);
  bool get isOpen => status == AppointmentStatus.booked || status == AppointmentStatus.arrived;

  factory Appointment.fromMap(Map<String, dynamic> map) => Appointment(
        id: parseIntOrNull(map['id']),
        branchId: parseIntOrNull(map['branch_id']),
        subscriberId: parseIntOrNull(map['subscriber_id']),
        customerName: (map['customer_name'] as String?) ?? '',
        customerPhone: map['customer_phone'] as String?,
        employeeId: parseIntOrNull(map['employee_id']),
        employeeName: map['employee_name'] as String?,
        serviceName: (map['service_name'] as String?) ?? '',
        price: ((map['price'] as num?) ?? 0).toDouble(),
        startAt: parseDate(map['start_at']) ?? DateTime.now(),
        endAt: parseDate(map['end_at']) ?? DateTime.now(),
        status: (map['status'] as String?) ?? AppointmentStatus.booked,
        source: (map['source'] as String?) ?? AppointmentSource.phone,
        saleId: parseIntOrNull(map['sale_id']),
        notes: map['notes'] as String?,
        createdAt: parseDate(map['created_at']),
        remindedAt: parseDate(map['reminded_at']),
      );
}
