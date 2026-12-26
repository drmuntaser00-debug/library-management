import '../utils/type_parsers.dart';

/// محطات مسار المريض في العيادة: استقبال ← طبيب ← معمل ← صيدلية/حساب ← انتهى.
class ClinicStation {
  ClinicStation._();

  static const String doctor = 'doctor';
  static const String lab = 'lab';
  static const String pharmacy = 'pharmacy';

  /// خرج يعمل فحوصات في معمل برّه، ومستنيين يرجع بالنتيجة للاستقبال.
  static const String external = 'external';

  /// محجوز (تنويم) جوه العيادة.
  static const String admitted = 'admitted';
  static const String done = 'done';
  static const String cancelled = 'cancelled';

  /// المحطات اللي فيها طابور انتظار.
  static const List<String> queues = <String>[doctor, lab, pharmacy];

  /// كل المحطات المفتوحة (الزيارة لسه ما خلصتش).
  static const List<String> open = <String>[doctor, lab, pharmacy, external, admitted];

  static bool isOpen(String station) => open.contains(station);
}

/// وجهة المريض بعد ما الطبيب يخلّص الكشف.
class ClinicDisposition {
  ClinicDisposition._();

  /// الصيدلية والحساب (صرف الروشتة ودفع الكشف).
  static const String pharmacy = 'pharmacy';

  /// معمل العيادة.
  static const String lab = 'lab';

  /// معمل خارجي: طلب الفحوصات بيتطبع، والمريض بيرجع بالنتيجة للاستقبال.
  static const String externalLab = 'external_lab';

  /// تحويل لعيادة أو طبيب برّه (خطاب تحويل)، وبعدها الحساب.
  static const String referral = 'referral';

  /// تنويم / حجز داخل العيادة.
  static const String admission = 'admission';

  static const List<String> all = <String>[pharmacy, lab, externalLab, referral, admission];
}

/// نوع الكشف.
class ClinicVisitType {
  ClinicVisitType._();
  static const String consult = 'consult';
  static const String followup = 'followup';
}

/// طريقة تسجيل المريض.
class PatientSource {
  PatientSource._();
  static const String phone = 'phone';
  static const String walkIn = 'walk_in';
  static const List<String> all = <String>[walkIn, phone];
}

/// بيانات الطبيب في العيادة: التخصص والشيفت وسعر الكشف وحضوره النهارده.
class DoctorProfile {
  const DoctorProfile({
    this.id,
    required this.userId,
    required this.name,
    this.specialty,
    this.room,
    this.shiftStart,
    this.shiftEnd,
    this.workDays = const <int>{},
    this.consultFee = 0,
    this.followupFee = 0,
    this.checkedInAt,
    this.checkedOutAt,
    this.isActive = true,
  });

  final int? id;
  final int userId;
  final String name;
  final String? specialty;
  final String? room;

  /// بداية ونهاية الشيفت بصيغة HH:MM.
  final String? shiftStart;
  final String? shiftEnd;

  /// أيام الشغل (DateTime.weekday: 1 = الاثنين ... 7 = الأحد). فاضية = كل الأيام.
  final Set<int> workDays;
  final double consultFee;
  final double followupFee;
  final DateTime? checkedInAt;
  final DateTime? checkedOutAt;
  final bool isActive;

  /// حاضر النهارده: سجّل حضور اليوم ولسه ما سجّلش انصراف بعده.
  bool presentOn(DateTime now) {
    final inAt = checkedInAt;
    if (inAt == null) return false;
    if (inAt.year != now.year || inAt.month != now.month || inAt.day != now.day) return false;
    final outAt = checkedOutAt;
    return outAt == null || outAt.isBefore(inAt);
  }

  bool worksOn(DateTime day) => workDays.isEmpty || workDays.contains(day.weekday);

  static Set<int> parseDays(String? raw) => <int>{
        for (final p in (raw ?? '').split(','))
          if (int.tryParse(p.trim()) case final d? when d >= 1 && d <= 7) d,
      };

  factory DoctorProfile.fromMap(Map<String, dynamic> map) => DoctorProfile(
        id: parseIntOrNull(map['id']),
        userId: parseIntOrNull(map['user_id']) ?? 0,
        name: (map['display_name'] as String?) ?? '',
        specialty: map['specialty'] as String?,
        room: map['room'] as String?,
        shiftStart: map['shift_start'] as String?,
        shiftEnd: map['shift_end'] as String?,
        workDays: parseDays(map['work_days'] as String?),
        consultFee: parseDouble(map['consult_fee']),
        followupFee: parseDouble(map['followup_fee']),
        checkedInAt: parseDate(map['checked_in_at']),
        checkedOutAt: parseDate(map['checked_out_at']),
        isActive: map['is_active'] == null ? true : parseBool(map['is_active']),
      );
}

/// مريض مسجّل في العيادة.
class PatientRecord {
  const PatientRecord({
    required this.subscriberId,
    required this.name,
    this.phone,
    required this.fileNo,
    this.gender,
    this.birthDate,
    this.source = PatientSource.walkIn,
    this.address,
  });

  final int subscriberId;
  final String name;
  final String? phone;
  final String fileNo;
  final String? gender;
  final DateTime? birthDate;
  final String source;
  final String? address;

  int? ageOn(DateTime now) {
    final b = birthDate;
    if (b == null) return null;
    var age = now.year - b.year;
    if (now.month < b.month || (now.month == b.month && now.day < b.day)) age--;
    return age < 0 ? 0 : age;
  }

  factory PatientRecord.fromMap(Map<String, dynamic> map) => PatientRecord(
        subscriberId: parseIntOrNull(map['subscriber_id']) ?? parseIntOrNull(map['id']) ?? 0,
        name: (map['name'] as String?) ?? '',
        phone: map['phone'] as String?,
        fileNo: (map['file_no'] as String?) ?? '',
        gender: map['gender'] as String?,
        birthDate: parseDate(map['birth_date']),
        source: (map['source'] as String?) ?? PatientSource.walkIn,
        address: map['address'] as String?,
      );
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
    this.visitType = ClinicVisitType.consult,
    this.source,
    this.calledAt,
    this.calledBy,
    this.disposition,
    this.referralTo,
    this.referralNote,
    this.externalLab,
    this.bedLabel,
    this.bedRate = 0,
    this.admittedAt,
    this.dischargedAt,
  });

  final String visitType;
  final String? source;
  final DateTime? calledAt;

  /// اسم اللي نادى (الطبيب أو المعمل أو الصيدلي) عشان يظهر في الاستقبال.
  final String? calledBy;
  final String? disposition;
  final String? referralTo;
  final String? referralNote;
  final String? externalLab;
  final String? bedLabel;
  final double bedRate;
  final DateTime? admittedAt;
  final DateTime? dischargedAt;

  /// عدد ليالي التنويم (أقل حاجة ليلة واحدة).
  int nightsUntil(DateTime end) {
    final start = admittedAt;
    if (start == null) return 0;
    final until = dischargedAt ?? end;
    final days = DateTime(until.year, until.month, until.day).difference(DateTime(start.year, start.month, start.day)).inDays;
    return days < 1 ? 1 : days;
  }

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
        visitType: (map['visit_type'] as String?) ?? ClinicVisitType.consult,
        source: map['source'] as String?,
        calledAt: parseDate(map['called_at']),
        calledBy: map['called_by'] as String?,
        disposition: map['disposition'] as String?,
        referralTo: map['referral_to'] as String?,
        referralNote: map['referral_note'] as String?,
        externalLab: map['external_lab'] as String?,
        bedLabel: map['bed_label'] as String?,
        bedRate: parseDouble(map['bed_rate']),
        admittedAt: parseDate(map['admitted_at']),
        dischargedAt: parseDate(map['discharged_at']),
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
