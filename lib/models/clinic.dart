import '../utils/type_parsers.dart';

/// محطات مسار المريض في العيادة: استقبال ← طبيب ← معمل ← صيدلية/حساب ← انتهى.
class ClinicStation {
  ClinicStation._();

  static const String doctor = 'doctor';
  static const String lab = 'lab';
  static const String pharmacy = 'pharmacy';
  static const String done = 'done';
  static const String cancelled = 'cancelled';

  /// المحطات اللي فيها طابور انتظار.
  static const List<String> queues = <String>[doctor, lab, pharmacy];

  static bool isOpen(String station) => queues.contains(station);
}

/// حالة المريض داخل محطته الحالية.
class ClinicVisitState {
  ClinicVisitState._();

  /// منتظر دوره.
  static const String waiting = 'waiting';

  /// اتنادى عليه (رقمه ظاهر على شاشة الانتظار).
  static const String called = 'called';
}

/// قاعدة ترتيب المنتظرين غير المستعجلين عند الطبيب.
class ClinicQueueRule {
  ClinicQueueRule._();

  static const String setting = 'clinic_queue_rule';

  /// المحجوز يدخل في ميعاده لو وصل قبله، ولو اتأخر يدخل بترتيب وصوله.
  /// اللي جاي من غير حجز بترتيب وصوله.
  static const String bookedTime = 'booked_time';

  /// الكل بترتيب الوصول فقط.
  static const String arrival = 'arrival';

  static const List<String> all = <String>[bookedTime, arrival];

  static String parse(String? raw) => all.contains(raw) ? raw! : bookedTime;
}

/// زيارة مريض: بيانات الطابور فقط (بدون أي تفاصيل طبية).
class ClinicVisit {
  const ClinicVisit({
    this.id,
    this.branchId,
    required this.ticket,
    this.subscriberId,
    required this.patientName,
    this.patientPhone,
    this.doctorId,
    this.doctorName,
    this.appointmentId,
    this.bookedAt,
    required this.arrivedAt,
    required this.station,
    this.state = ClinicVisitState.waiting,
    required this.stationSince,
    this.urgent = false,
    this.returning = false,
    this.resultsToDoctor = false,
    this.consultFee = 0,
    this.saleId,
    this.finishedAt,
  });

  final int? id;
  final int? branchId;
  final int ticket;
  final int? subscriberId;
  final String patientName;
  final String? patientPhone;
  final int? doctorId;
  final String? doctorName;
  final int? appointmentId;
  final DateTime? bookedAt;
  final DateTime arrivedAt;
  final String station;
  final String state;
  final DateTime stationSince;
  final bool urgent;

  /// راجع للطبيب بنتيجة الفحوصات.
  final bool returning;

  /// الطبيب طلب يشوف النتيجة قبل صرف العلاج.
  final bool resultsToDoctor;
  final double consultFee;
  final int? saleId;
  final DateTime? finishedAt;

  bool get isCalled => state == ClinicVisitState.called;
  bool get isOpen => ClinicStation.isOpen(station);

  factory ClinicVisit.fromMap(Map<String, dynamic> map) => ClinicVisit(
        id: parseIntOrNull(map['id']),
        branchId: parseIntOrNull(map['branch_id']),
        ticket: parseIntOrNull(map['ticket']) ?? 0,
        subscriberId: parseIntOrNull(map['subscriber_id']),
        patientName: (map['patient_name'] as String?) ?? '',
        patientPhone: map['patient_phone'] as String?,
        doctorId: parseIntOrNull(map['doctor_id']),
        doctorName: map['doctor_name'] as String?,
        appointmentId: parseIntOrNull(map['appointment_id']),
        bookedAt: parseDate(map['booked_at']),
        arrivedAt: parseDateOrNow(map['arrived_at']),
        station: (map['station'] as String?) ?? ClinicStation.doctor,
        state: (map['state'] as String?) ?? ClinicVisitState.waiting,
        stationSince: parseDateOrNow(map['station_since']),
        urgent: parseBool(map['urgent']),
        returning: parseBool(map['is_return']),
        resultsToDoctor: parseBool(map['results_to_doctor']),
        consultFee: parseDouble(map['consult_fee']),
        saleId: parseIntOrNull(map['sale_id']),
        finishedAt: parseDate(map['finished_at']),
      );
}

/// الملف الطبي للزيارة (الشكوى والتشخيص والعلامات الحيوية). يقرأه صاحب
/// صلاحية الملف الطبي بس.
class MedicalRecord {
  const MedicalRecord({
    this.id,
    required this.visitId,
    this.subscriberId,
    this.doctorId,
    this.doctorName,
    this.complaint,
    this.diagnosis,
    this.notes,
    this.vitals,
    this.createdAt,
  });

  final int? id;
  final int visitId;
  final int? subscriberId;
  final int? doctorId;
  final String? doctorName;
  final String? complaint;
  final String? diagnosis;
  final String? notes;
  final String? vitals;
  final DateTime? createdAt;

  bool get isEmpty =>
      (complaint ?? '').trim().isEmpty &&
      (diagnosis ?? '').trim().isEmpty &&
      (notes ?? '').trim().isEmpty &&
      (vitals ?? '').trim().isEmpty;

  factory MedicalRecord.fromMap(Map<String, dynamic> map) => MedicalRecord(
        id: parseIntOrNull(map['id']),
        visitId: parseIntOrNull(map['visit_id']) ?? 0,
        subscriberId: parseIntOrNull(map['subscriber_id']),
        doctorId: parseIntOrNull(map['doctor_id']),
        doctorName: map['doctor_name'] as String?,
        complaint: map['complaint'] as String?,
        diagnosis: map['diagnosis'] as String?,
        notes: map['notes'] as String?,
        vitals: map['vitals'] as String?,
        createdAt: parseDate(map['created_at']),
      );
}

/// بند في الروشتة. [productId] لو الدواء من مخزون الصيدلية.
class PrescriptionItem {
  const PrescriptionItem({
    this.id,
    this.visitId = 0,
    this.productId,
    required this.drugName,
    this.dose,
    this.frequency,
    this.duration,
    this.quantity = 1,
    this.instructions,
    this.dispensedQty = 0,
  });

  final int? id;
  final int visitId;
  final int? productId;
  final String drugName;
  final String? dose;
  final String? frequency;
  final String? duration;
  final double quantity;
  final String? instructions;
  final double dispensedQty;

  /// سطر الجرعة كما يُطبع في الروشتة.
  String get directions => <String?>[dose, frequency, duration, instructions]
      .whereType<String>()
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .join(' - ');

  factory PrescriptionItem.fromMap(Map<String, dynamic> map) => PrescriptionItem(
        id: parseIntOrNull(map['id']),
        visitId: parseIntOrNull(map['visit_id']) ?? 0,
        productId: parseIntOrNull(map['product_id']),
        drugName: (map['drug_name'] as String?) ?? '',
        dose: map['dose'] as String?,
        frequency: map['frequency'] as String?,
        duration: map['duration'] as String?,
        quantity: parseDouble(map['quantity']),
        instructions: map['instructions'] as String?,
        dispensedQty: parseDouble(map['dispensed_qty']),
      );
}

/// فحص مطلوب من المعمل ونتيجته.
class LabOrder {
  const LabOrder({
    this.id,
    this.visitId = 0,
    this.productId,
    required this.testName,
    this.price = 0,
    this.result,
    this.resultAt,
    this.printedAt,
  });

  final int? id;
  final int visitId;
  final int? productId;
  final String testName;
  final double price;
  final String? result;
  final DateTime? resultAt;
  final DateTime? printedAt;

  bool get isDone => resultAt != null;

  factory LabOrder.fromMap(Map<String, dynamic> map) => LabOrder(
        id: parseIntOrNull(map['id']),
        visitId: parseIntOrNull(map['visit_id']) ?? 0,
        productId: parseIntOrNull(map['product_id']),
        testName: (map['test_name'] as String?) ?? '',
        price: parseDouble(map['price']),
        result: map['result'] as String?,
        resultAt: parseDate(map['result_at']),
        printedAt: parseDate(map['printed_at']),
      );
}

/// صرف بند من الروشتة في الصيدلية.
class DispenseLine {
  const DispenseLine({required this.itemId, this.productId, required this.quantity});

  final int itemId;
  final int? productId;
  final double quantity;
}
