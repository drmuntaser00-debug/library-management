import 'package:sqflite/sqflite.dart';

import '../../models/clinic.dart';
import '../../models/sale.dart';
import '../../services/security/branch_scope.dart';
import '../../services/security/current_actor.dart';
import '../../state/app_events.dart';
import '../data_exception.dart';
import '../database/app_database.dart';
import 'sales_repository.dart';
import 'settings_repository.dart';

/// بنود فاتورة الزيارة قبل التحصيل.
class ClinicBillLine {
  const ClinicBillLine({required this.kind, required this.name, required this.quantity, required this.unitPrice, this.productId, this.itemId});

  /// consult | lab | drug
  final String kind;
  final String name;
  final double quantity;
  final double unitPrice;
  final int? productId;
  final int? itemId;

  double get total => quantity * unitPrice;
}

/// زيارة سابقة كاملة في ملف المريض.
class PatientVisitHistory {
  const PatientVisitHistory({required this.visit, this.record, this.prescription = const <PrescriptionItem>[], this.tests = const <LabOrder>[]});

  final ClinicVisit visit;
  final MedicalRecord? record;
  final List<PrescriptionItem> prescription;
  final List<LabOrder> tests;
}

/// مسار المريض في العيادة: الاستقبال يسجّل الوصول، الطبيب ينادي ويكتب الملف
/// والروشتة والفحوصات، المعمل يسجّل النتائج، والصيدلية تصرف وتحصّل بفاتورة واحدة.
///
/// ترتيب الطابور: المستعجل الأول (الموظف هو اللي بيحدده)، بعده الراجع بنتيجة
/// الفحوصات، وبعدهم الباقي حسب [ClinicQueueRule].
class ClinicRepository {
  ClinicRepository(this._appDatabase, this._sales);

  final AppDatabase _appDatabase;
  final SalesRepository _sales;

  Database get _db => _appDatabase.db;

  static const String consultFeeSetting = 'clinic_consult_fee';

  static String _dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static String? _clean(String? v) => (v == null || v.trim().isEmpty) ? null : v.trim();

  void _changed() => AppEvents.instance.notifyDataChanged('clinic_visits');

  Future<String> queueRule() async =>
      ClinicQueueRule.parse(await SettingsRepository(_appDatabase).getString(ClinicQueueRule.setting));

  Future<void> setQueueRule(String rule) =>
      SettingsRepository(_appDatabase).setValue(ClinicQueueRule.setting, ClinicQueueRule.parse(rule));

  Future<double> defaultConsultFee() => SettingsRepository(_appDatabase).getDouble(consultFeeSetting);

  // ---------- الاستقبال ----------

  /// تسجيل وصول مريض: بياخد رقم دور اليوم ويدخل طابور الطبيب.
  Future<ClinicVisit> checkIn({
    required String patientName,
    String? patientPhone,
    int? subscriberId,
    int? doctorId,
    String? doctorName,
    int? appointmentId,
    DateTime? bookedAt,
    bool urgent = false,
    double consultFee = 0,
    int? branchId,
    DateTime? at,
    String visitType = ClinicVisitType.consult,
    String? source,
  }) async {
    if (patientName.trim().isEmpty) throw const DataException('err_appt_customer_required');
    if (consultFee < 0) throw const DataException('err_price_negative');
    final arrived = at ?? DateTime.now();
    final day = _dayKey(arrived);
    final now = DateTime.now().toIso8601String();
    final branch = BranchScope.resolveWritableBranch(branchId);
    final id = await _db.transaction<int>((txn) async {
      if (appointmentId != null) {
        final open = await txn.query('clinic_visits',
            columns: <String>['id'],
            where: "appointment_id = ? AND deleted_at IS NULL AND station NOT IN ('done','cancelled')",
            whereArgs: <Object?>[appointmentId],
            limit: 1);
        if (open.isNotEmpty) throw const DataException('err_clinic_already_in');
      }
      final maxRow = await txn.rawQuery(
        'SELECT COALESCE(MAX(ticket), 0) AS m FROM clinic_visits WHERE visit_day = ?',
        <Object?>[day],
      );
      final ticket = ((maxRow.first['m'] as num?) ?? 0).toInt() + 1;
      final visitId = await txn.insert('clinic_visits', <String, Object?>{
        ...CurrentActor.columns,
        'branch_id': branch,
        'ticket': ticket,
        'visit_day': day,
        'subscriber_id': subscriberId,
        'patient_name': patientName.trim(),
        'patient_phone': _clean(patientPhone),
        'doctor_id': doctorId,
        'doctor_name': _clean(doctorName),
        'appointment_id': appointmentId,
        'booked_at': bookedAt?.toIso8601String(),
        'arrived_at': arrived.toIso8601String(),
        'station': ClinicStation.doctor,
        'state': ClinicVisitState.waiting,
        'station_since': arrived.toIso8601String(),
        'urgent': urgent ? 1 : 0,
        'consult_fee': consultFee,
        'visit_type': visitType,
        'source': source,
        'created_at': now,
        'updated_at': now,
      });
      if (appointmentId != null) {
        await txn.update('appointments', <String, Object?>{'status': 'arrived', 'updated_at': now},
            where: "id = ? AND status = 'booked'", whereArgs: <Object?>[appointmentId]);
      }
      return visitId;
    });
    _changed();
    AppEvents.instance.notifyDataChanged('appointments');
    return (await getVisit(id))!;
  }

  Future<ClinicVisit?> getVisit(int id) async {
    final rows = await _db.query('clinic_visits', where: 'id = ? AND deleted_at IS NULL', whereArgs: <Object?>[id], limit: 1);
    return rows.isEmpty ? null : ClinicVisit.fromMap(rows.first);
  }

  Future<ClinicVisit> _requireOpen(int id) async {
    final visit = await getVisit(id);
    if (visit == null) throw const DataException('err_clinic_visit_not_found');
    if (!visit.isOpen) throw const DataException('err_clinic_visit_closed');
    return visit;
  }

  Future<void> _update(DatabaseExecutor db, int id, Map<String, Object?> values) async {
    await db.update('clinic_visits', <String, Object?>{...values, 'updated_at': DateTime.now().toIso8601String()},
        where: 'id = ?', whereArgs: <Object?>[id]);
  }

  /// الموظف بيعلّم الحالة مستعجلة (أو يشيل العلامة). التطبيق ما بيحكمش.
  Future<void> setUrgent(int visitId, bool urgent) async {
    await _requireOpen(visitId);
    await _update(_db, visitId, <String, Object?>{'urgent': urgent ? 1 : 0});
    _changed();
  }

  Future<void> assignDoctor(int visitId, {int? doctorId, String? doctorName}) async {
    await _requireOpen(visitId);
    await _update(_db, visitId, <String, Object?>{'doctor_id': doctorId, 'doctor_name': _clean(doctorName)});
    _changed();
  }

  Future<void> cancel(int visitId) async {
    await _requireOpen(visitId);
    await _update(_db, visitId, <String, Object?>{
      'station': ClinicStation.cancelled,
      'state': ClinicVisitState.waiting,
      'finished_at': DateTime.now().toIso8601String(),
    });
    _changed();
  }

  // ---------- الطابور ----------

  /// زيارات اليوم المفتوحة (لشاشة الاستقبال وشاشة الانتظار).
  Future<List<ClinicVisit>> openVisits({int? branchId}) async {
    final args = <Object?>[];
    var where = "deleted_at IS NULL AND station IN ('doctor','lab','pharmacy','external','admitted')";
    final branch = BranchScope.effectiveBranchId(branchId);
    if (branch != null) {
      where += ' AND (branch_id IS NULL OR branch_id = ?)';
      args.add(branch);
    }
    final rows = await _db.query('clinic_visits', where: where, whereArgs: args);
    return rows.map(ClinicVisit.fromMap).toList();
  }

  /// طابور محطة مرتب. للطبيب: مرضاه + اللي من غير طبيب محدد.
  Future<List<ClinicVisit>> queue(String station, {int? doctorId, int? branchId, String? rule}) async {
    final all = await openVisits(branchId: branchId);
    final list = all.where((v) {
      if (v.station != station) return false;
      if (station == ClinicStation.doctor && doctorId != null) {
        return v.doctorId == null || v.doctorId == doctorId;
      }
      return true;
    }).toList();
    final applied = station == ClinicStation.doctor ? (rule ?? await queueRule()) : ClinicQueueRule.arrival;
    return sortQueue(list, station: station, rule: applied);
  }

  /// ترتيب الطابور (عام عشان يتختبر لوحده):
  /// 1) اللي اتنادى عليه فوق. 2) المستعجل بوقت دخوله المحطة. 3) الراجع للطبيب
  /// بالنتيجة. 4) الباقي: عند الطبيب بقاعدة [rule]، وفي المعمل والصيدلية بوقت الوصول للمحطة.
  static List<ClinicVisit> sortQueue(List<ClinicVisit> visits, {required String station, required String rule}) {
    int group(ClinicVisit v) {
      if (v.isCalled) return 0;
      if (v.urgent) return 1;
      if (v.returning) return 2;
      return 3;
    }

    DateTime key(ClinicVisit v) {
      final g = group(v);
      if (g < 3 || station != ClinicStation.doctor) return v.stationSince;
      if (rule == ClinicQueueRule.bookedTime && v.bookedAt != null) {
        return v.bookedAt!.isAfter(v.arrivedAt) ? v.bookedAt! : v.arrivedAt;
      }
      return v.arrivedAt;
    }

    final sorted = List<ClinicVisit>.from(visits);
    sorted.sort((a, b) {
      final ga = group(a);
      final gb = group(b);
      if (ga != gb) return ga.compareTo(gb);
      final c = key(a).compareTo(key(b));
      if (c != 0) return c;
      return a.ticket.compareTo(b.ticket);
    });
    return sorted;
  }

  /// ينادي على أول منتظر في المحطة (رقمه بيظهر على شاشة الانتظار).
  /// ينادي على أول منتظر في المحطة. [calledBy] = اسم اللي نادى (بيظهر في الاستقبال).
  Future<ClinicVisit?> callNext(String station, {int? doctorId, int? branchId, String? calledBy, String? doctorName}) async {
    final list = await queue(station, doctorId: doctorId, branchId: branchId);
    for (final v in list) {
      if (v.isCalled) continue;
      await _update(_db, v.id!, <String, Object?>{
        'state': ClinicVisitState.called,
        'called_at': DateTime.now().toIso8601String(),
        'called_by': _clean(calledBy),
        if (station == ClinicStation.doctor && doctorId != null && v.doctorId == null) 'doctor_id': doctorId,
        if (station == ClinicStation.doctor && doctorId != null && v.doctorId == null && _clean(doctorName) != null) 'doctor_name': _clean(doctorName),
      });
      _changed();
      return getVisit(v.id!);
    }
    return null;
  }

  Future<void> call(int visitId, {String? calledBy}) async {
    await _requireOpen(visitId);
    await _update(_db, visitId, <String, Object?>{
      'state': ClinicVisitState.called,
      'called_at': DateTime.now().toIso8601String(),
      'called_by': _clean(calledBy),
    });
    _changed();
  }

  /// آخر النداءات (اللي الاستقبال بيشوفها: «د. فلان استدعى رقم 5»).
  Future<List<ClinicVisit>> recentCalls({Duration within = const Duration(minutes: 20), int? branchId, DateTime? now}) async {
    final since = (now ?? DateTime.now()).subtract(within).toIso8601String();
    final all = await openVisits(branchId: branchId);
    final list = all.where((v) => v.isCalled && v.calledAt != null && v.calledAt!.toIso8601String().compareTo(since) >= 0).toList()
      ..sort((a, b) => b.calledAt!.compareTo(a.calledAt!));
    return list;
  }

  Future<void> _moveTo(DatabaseExecutor db, int visitId, String station, {bool returning = false, Map<String, Object?> extra = const <String, Object?>{}}) async {
    await _update(db, visitId, <String, Object?>{
      'station': station,
      'state': ClinicVisitState.waiting,
      'station_since': DateTime.now().toIso8601String(),
      'is_return': returning ? 1 : 0,
      ...extra,
    });
  }

  // ---------- الطبيب ----------

  Future<MedicalRecord?> record(int visitId) async {
    final rows = await _db.query('medical_records', where: 'visit_id = ? AND deleted_at IS NULL', whereArgs: <Object?>[visitId], limit: 1);
    return rows.isEmpty ? null : MedicalRecord.fromMap(rows.first);
  }

  Future<List<PrescriptionItem>> prescription(int visitId) async {
    final rows = await _db.query('prescription_items', where: 'visit_id = ? AND deleted_at IS NULL', whereArgs: <Object?>[visitId], orderBy: 'id ASC');
    return rows.map(PrescriptionItem.fromMap).toList();
  }

  Future<List<LabOrder>> labOrders(int visitId) async {
    final rows = await _db.query('lab_orders', where: 'visit_id = ? AND deleted_at IS NULL', whereArgs: <Object?>[visitId], orderBy: 'id ASC');
    return rows.map(LabOrder.fromMap).toList();
  }

  /// الطبيب خلّص الكشف: بيحفظ الملف والروشتة، والفحوصات الجديدة بتودّي المريض
  /// للمعمل، ومن غير فحوصات بيروح للصيدلية على طول. بعدها بينادي على اللي بعده.
  /// [resultsToDoctor]: النتيجة ترجع للطبيب قبل صرف العلاج.
  Future<ClinicVisit?> finishConsult(
    int visitId, {
    String? complaint,
    String? diagnosis,
    String? notes,
    String? vitals,
    List<PrescriptionItem> prescription = const <PrescriptionItem>[],
    List<LabOrder> newTests = const <LabOrder>[],
    bool resultsToDoctor = true,
    int? doctorId,
    String? doctorName,
    bool callNextPatient = true,
    String? disposition,
    String? externalLab,
    String? referralTo,
    String? referralNote,
    String? bedLabel,
    double bedRate = 0,
  }) async {
    final visit = await _requireOpen(visitId);
    final target = disposition ?? (newTests.isNotEmpty ? ClinicDisposition.lab : ClinicDisposition.pharmacy);
    if (!ClinicDisposition.all.contains(target)) throw const DataException('err_clinic_wrong_station');
    if ((target == ClinicDisposition.lab || target == ClinicDisposition.externalLab) && newTests.isEmpty) {
      throw const DataException('err_clinic_test_required');
    }
    if (target == ClinicDisposition.referral && _clean(referralTo) == null) throw const DataException('err_clinic_referral_required');
    if (bedRate < 0) throw const DataException('err_price_negative');
    if (visit.station != ClinicStation.doctor) throw const DataException('err_clinic_wrong_station');
    for (final item in prescription) {
      if (item.drugName.trim().isEmpty) throw const DataException('err_clinic_drug_required');
      if (item.quantity <= 0) throw const DataException('err_qty_positive');
    }
    for (final t in newTests) {
      if (t.testName.trim().isEmpty) throw const DataException('err_clinic_test_required');
      if (t.price < 0) throw const DataException('err_price_negative');
    }
    final now = DateTime.now().toIso8601String();
    await _db.transaction((txn) async {
      final existing = await txn.query('medical_records', columns: <String>['id'], where: 'visit_id = ? AND deleted_at IS NULL', whereArgs: <Object?>[visitId], limit: 1);
      final values = <String, Object?>{
        'subscriber_id': visit.subscriberId,
        'doctor_id': doctorId ?? visit.doctorId,
        'doctor_name': _clean(doctorName) ?? visit.doctorName,
        'complaint': _clean(complaint),
        'diagnosis': _clean(diagnosis),
        'notes': _clean(notes),
        'vitals': _clean(vitals),
        'updated_at': now,
      };
      if (existing.isEmpty) {
        await txn.insert('medical_records', <String, Object?>{...CurrentActor.columns, 'visit_id': visitId, ...values, 'created_at': now});
      } else {
        await txn.update('medical_records', values, where: 'id = ?', whereArgs: <Object?>[existing.first['id']]);
      }
      // الروشتة: البنود اللي ما اتصرفتش بتتستبدل بالقائمة الجديدة.
      await txn.delete('prescription_items', where: 'visit_id = ? AND dispensed_qty = 0', whereArgs: <Object?>[visitId]);
      for (final item in prescription) {
        if (item.id != null && item.dispensedQty > 0) continue;
        await txn.insert('prescription_items', <String, Object?>{
          'visit_id': visitId,
          'product_id': item.productId,
          'drug_name': item.drugName.trim(),
          'dose': _clean(item.dose),
          'frequency': _clean(item.frequency),
          'duration': _clean(item.duration),
          'quantity': item.quantity,
          'instructions': _clean(item.instructions),
          'created_at': now,
          'updated_at': now,
        });
      }
      final outside = target == ClinicDisposition.externalLab;
      for (final t in newTests) {
        await txn.insert('lab_orders', <String, Object?>{
          'visit_id': visitId,
          'product_id': outside ? null : t.productId,
          'test_name': t.testName.trim(),
          // المعمل الخارجي بيحاسب المريض بنفسه.
          'price': outside ? 0 : t.price,
          'created_at': now,
          'updated_at': now,
        });
      }
      final extra = <String, Object?>{
        if (doctorId != null) 'doctor_id': doctorId,
        if (_clean(doctorName) != null) 'doctor_name': _clean(doctorName),
      };
      extra['disposition'] = target;
      switch (target) {
        case ClinicDisposition.lab:
          await _moveTo(txn, visitId, ClinicStation.lab, extra: <String, Object?>{...extra, 'results_to_doctor': resultsToDoctor ? 1 : 0});
        case ClinicDisposition.externalLab:
          // المريض بيعمل الفحوصات برّه وبيرجع للاستقبال بالنتيجة، والنتيجة بترجع للطبيب.
          await _moveTo(txn, visitId, ClinicStation.external, extra: <String, Object?>{
            ...extra,
            'results_to_doctor': 1,
            'external_lab': _clean(externalLab),
          });
        case ClinicDisposition.referral:
          await _moveTo(txn, visitId, ClinicStation.pharmacy, extra: <String, Object?>{
            ...extra,
            'results_to_doctor': 0,
            'referral_to': _clean(referralTo),
            'referral_note': _clean(referralNote),
          });
        case ClinicDisposition.admission:
          await _moveTo(txn, visitId, ClinicStation.admitted, extra: <String, Object?>{
            ...extra,
            'results_to_doctor': 0,
            'bed_label': _clean(bedLabel),
            'bed_rate': bedRate,
            'admitted_at': now,
          });
        default:
          await _moveTo(txn, visitId, ClinicStation.pharmacy, extra: <String, Object?>{...extra, 'results_to_doctor': 0});
      }
    });
    _changed();
    if (!callNextPatient) return null;
    return callNext(ClinicStation.doctor, doctorId: doctorId ?? visit.doctorId, branchId: visit.branchId);
  }

  // ---------- المعمل ----------

  Future<void> markLabPrinted(int visitId) async {
    await _db.update('lab_orders', <String, Object?>{'printed_at': DateTime.now().toIso8601String(), 'updated_at': DateTime.now().toIso8601String()},
        where: 'visit_id = ? AND printed_at IS NULL', whereArgs: <Object?>[visitId]);
    _changed();
  }

  Future<void> saveResult(int labOrderId, {required String result, double? price}) async {
    final rows = await _db.query('lab_orders', where: 'id = ?', whereArgs: <Object?>[labOrderId], limit: 1);
    if (rows.isEmpty) throw const DataException('err_clinic_visit_not_found');
    await _requireOpen((rows.first['visit_id'] as num).toInt());
    if (price != null && price < 0) throw const DataException('err_price_negative');
    final clean = _clean(result);
    final now = DateTime.now().toIso8601String();
    await _db.update('lab_orders', <String, Object?>{
      'result': clean,
      'result_at': clean == null ? null : now,
      if (price != null) 'price': price,
      'updated_at': now,
    }, where: 'id = ?', whereArgs: <Object?>[labOrderId]);
    _changed();
  }

  /// المعمل خلّص كل الفحوصات: المريض بيرجع للطبيب لو طلب يشوف النتيجة،
  /// وإلا بيروح للصيدلية. بعدها المعمل بينادي على اللي بعده.
  Future<ClinicVisit?> completeLab(int visitId, {bool callNextPatient = true}) async {
    final visit = await _requireOpen(visitId);
    if (visit.station != ClinicStation.lab) throw const DataException('err_clinic_wrong_station');
    final tests = await labOrders(visitId);
    if (tests.any((t) => !t.isDone)) throw const DataException('err_clinic_results_missing');
    if (visit.resultsToDoctor) {
      await _moveTo(_db, visitId, ClinicStation.doctor, returning: true);
    } else {
      await _moveTo(_db, visitId, ClinicStation.pharmacy);
    }
    _changed();
    if (!callNextPatient) return null;
    return callNext(ClinicStation.lab, branchId: visit.branchId);
  }

  // ---------- الصيدلية والحساب ----------

  /// بنود الفاتورة: الكشف + الفحوصات + الأدوية اللي من مخزون الصيدلية.
  Future<List<ClinicBillLine>> billPreview(int visitId) async {
    final visit = await getVisit(visitId);
    if (visit == null) return const <ClinicBillLine>[];
    final lines = <ClinicBillLine>[];
    if (visit.consultFee > 0) {
      lines.add(ClinicBillLine(kind: 'consult', name: 'consult', quantity: 1, unitPrice: visit.consultFee));
    }
    for (final t in await labOrders(visitId)) {
      if (t.price > 0) lines.add(ClinicBillLine(kind: 'lab', name: t.testName, quantity: 1, unitPrice: t.price, productId: t.productId));
    }
    if (visit.bedRate > 0 && visit.admittedAt != null) {
      final nights = visit.nightsUntil(visit.dischargedAt ?? DateTime.now());
      lines.add(ClinicBillLine(kind: 'bed', name: visit.bedLabel ?? 'bed', quantity: nights.toDouble(), unitPrice: visit.bedRate));
    }
    for (final item in await prescription(visitId)) {
      if (item.productId == null) continue;
      final rows = await _db.query('products', columns: <String>['sell_price', 'name'], where: 'id = ? AND deleted_at IS NULL', whereArgs: <Object?>[item.productId], limit: 1);
      if (rows.isEmpty) continue;
      final remaining = item.quantity - item.dispensedQty;
      if (remaining <= 0) continue;
      lines.add(ClinicBillLine(
        kind: 'drug',
        name: item.drugName,
        quantity: remaining,
        unitPrice: ((rows.first['sell_price'] as num?) ?? 0).toDouble(),
        productId: item.productId,
        itemId: item.id,
      ));
    }
    return lines;
  }

  /// الصرف والتحصيل: فاتورة واحدة (الكشف والفحوصات خدمات، والأدوية بتتخصم من
  /// المخزون)، والزيارة بتتقفل. [dispense] لتعديل الكمية المصروفة أو الصنف.
  Future<ClinicVisit> checkout(
    int visitId, {
    List<DispenseLine>? dispense,
    required String consultLabel,
    String? bedLabel,
    String paymentMethod = 'cash',
    double? paidAmount,
    DateTime? at,
  }) async {
    final visit = await _requireOpen(visitId);
    if (visit.station != ClinicStation.pharmacy) throw const DataException('err_clinic_wrong_station');
    final preview = await billPreview(visitId);
    final byItem = <int, DispenseLine>{for (final d in dispense ?? const <DispenseLine>[]) d.itemId: d};
    final drafts = <SaleItemDraft>[];
    final dispensed = <int, double>{};
    for (final line in preview) {
      switch (line.kind) {
        case 'consult':
          drafts.add(SaleItemDraft.service(productName: consultLabel, quantity: 1, unitPrice: line.unitPrice));
          break;
        case 'lab':
          drafts.add(SaleItemDraft.service(productName: line.name, quantity: 1, unitPrice: line.unitPrice));
          break;
        case 'bed':
          drafts.add(SaleItemDraft.service(productName: bedLabel ?? line.name, quantity: line.quantity, unitPrice: line.unitPrice));
          break;
        case 'drug':
          final override = byItem[line.itemId];
          final qty = override?.quantity ?? line.quantity;
          if (qty < 0) throw const DataException('err_qty_positive');
          if (qty == 0) break;
          final productId = override?.productId ?? line.productId!;
          var price = line.unitPrice;
          if (productId != line.productId) {
            final rows = await _db.query('products', columns: <String>['sell_price'], where: 'id = ?', whereArgs: <Object?>[productId], limit: 1);
            if (rows.isNotEmpty) price = ((rows.first['sell_price'] as num?) ?? 0).toDouble();
          }
          drafts.add(SaleItemDraft(productId: productId, productName: line.name, quantity: qty, unitPrice: price));
          dispensed[line.itemId!] = qty;
          break;
      }
    }
    int? saleId;
    if (drafts.isNotEmpty) {
      final total = drafts.fold<double>(0, (t, d) => t + d.total);
      final sale = await _sales.createSale(
        subscriberId: visit.subscriberId,
        customerName: visit.patientName,
        items: drafts,
        paymentMethod: paymentMethod,
        paidAmount: paidAmount ?? total,
        branchId: visit.branchId,
        orderType: 'clinic',
        notes: '#${visit.ticket}',
        saleDate: at,
        idempotencyKey: 'clinic-visit-$visitId',
      );
      saleId = sale.id;
    }
    final now = DateTime.now().toIso8601String();
    await _db.transaction((txn) async {
      for (final entry in dispensed.entries) {
        await txn.rawUpdate(
          'UPDATE prescription_items SET dispensed_qty = dispensed_qty + ?, dispensed_at = ?, updated_at = ? WHERE id = ?',
          <Object?>[entry.value, now, now, entry.key],
        );
      }
      await _update(txn, visitId, <String, Object?>{
        'station': ClinicStation.done,
        'state': ClinicVisitState.waiting,
        'sale_id': saleId,
        'finished_at': (at ?? DateTime.now()).toIso8601String(),
      });
      if (visit.appointmentId != null) {
        await txn.update('appointments', <String, Object?>{'status': 'completed', 'sale_id': saleId, 'updated_at': now},
            where: "id = ? AND status IN ('booked','arrived')", whereArgs: <Object?>[visit.appointmentId]);
      }
    });
    _changed();
    AppEvents.instance.notifyDataChanged('appointments');
    return (await getVisit(visitId))!;
  }

  // ---------- ملف المريض ----------

  /// كل زيارات المريض السابقة بملفها الطبي (لصاحب صلاحية الملف الطبي بس).
  Future<List<PatientVisitHistory>> patientHistory({int? subscriberId, String? phone, String? name, int limit = 50}) async {
    final where = <String>['deleted_at IS NULL', "station <> 'cancelled'"];
    final args = <Object?>[];
    if (subscriberId != null) {
      where.add('subscriber_id = ?');
      args.add(subscriberId);
    } else if (_clean(phone) != null) {
      where.add('patient_phone = ?');
      args.add(phone!.trim());
    } else if (_clean(name) != null) {
      where.add('patient_name = ?');
      args.add(name!.trim());
    } else {
      return const <PatientVisitHistory>[];
    }
    final rows = await _db.query('clinic_visits', where: where.join(' AND '), whereArgs: args, orderBy: 'arrived_at DESC', limit: limit);
    final out = <PatientVisitHistory>[];
    for (final row in rows) {
      final v = ClinicVisit.fromMap(row);
      out.add(PatientVisitHistory(
        visit: v,
        record: await record(v.id!),
        prescription: await prescription(v.id!),
        tests: await labOrders(v.id!),
      ));
    }
    return out;
  }

  /// بحث في المرضى اللي ليهم زيارات (بالاسم أو التليفون).
  Future<List<ClinicVisit>> searchPatients(String term, {int limit = 30}) async {
    final t = term.trim();
    if (t.isEmpty) return const <ClinicVisit>[];
    final rows = await _db.rawQuery(
      'SELECT * FROM clinic_visits WHERE id IN (SELECT MAX(id) FROM clinic_visits '
      'WHERE deleted_at IS NULL AND (patient_name LIKE ? OR patient_phone LIKE ?) '
      'GROUP BY COALESCE(CAST(subscriber_id AS TEXT), patient_phone, patient_name)) ORDER BY arrived_at DESC LIMIT ?',
      <Object?>['%$t%', '%$t%', limit],
    );
    return rows.map(ClinicVisit.fromMap).toList();
  }

  /// الأطباء: المستخدمين بدور طبيب.
  Future<List<({int id, String name})>> doctors() async {
    final rows = await _db.query('users',
        columns: <String>['id', 'full_name', 'username'],
        where: "role = 'doctor' AND is_active = 1 AND deleted_at IS NULL",
        orderBy: 'full_name COLLATE NOCASE');
    return <({int id, String name})>[
      for (final r in rows)
        (id: (r['id'] as num).toInt(), name: ((r['full_name'] as String?)?.trim().isNotEmpty ?? false) ? (r['full_name'] as String).trim() : '${r['username']}'),
    ];
  }

  // ---------- المعمل الخارجي والتنويم ----------

  /// الاستقبال سجّل نتيجة المعمل الخارجي: المريض بيرجع لطابور الطبيب كراجع.
  Future<void> externalResultsBack(int visitId, {Map<int, String> results = const <int, String>{}}) async {
    final visit = await _requireOpen(visitId);
    if (visit.station != ClinicStation.external) throw const DataException('err_clinic_wrong_station');
    final now = DateTime.now().toIso8601String();
    await _db.transaction((txn) async {
      for (final entry in results.entries) {
        final clean = _clean(entry.value);
        await txn.update('lab_orders', <String, Object?>{'result': clean, 'result_at': clean == null ? null : now, 'updated_at': now},
            where: 'id = ? AND visit_id = ?', whereArgs: <Object?>[entry.key, visitId]);
      }
      await _moveTo(txn, visitId, ClinicStation.doctor, returning: true);
    });
    _changed();
  }

  /// خروج المريض المنوَّم: بيروح للصيدلية والحساب، والفاتورة بعدد الليالي.
  Future<void> discharge(int visitId, {DateTime? at}) async {
    final visit = await _requireOpen(visitId);
    if (visit.station != ClinicStation.admitted) throw const DataException('err_clinic_wrong_station');
    await _moveTo(_db, visitId, ClinicStation.pharmacy, extra: <String, Object?>{'discharged_at': (at ?? DateTime.now()).toIso8601String()});
    _changed();
  }

  /// الطبيب بيشوف المريض المنوَّم تاني (مرور): بيرجع لطابوره كراجع.
  Future<void> admittedToDoctor(int visitId) async {
    final visit = await _requireOpen(visitId);
    if (visit.station != ClinicStation.admitted) throw const DataException('err_clinic_wrong_station');
    await _moveTo(_db, visitId, ClinicStation.doctor, returning: true);
    _changed();
  }

  Future<List<ClinicVisit>> atStation(String station, {int? branchId}) async {
    final all = await openVisits(branchId: branchId);
    return all.where((v) => v.station == station).toList()..sort((a, b) => a.stationSince.compareTo(b.stationSince));
  }

  // ---------- الأطباء ----------

  /// كل الأطباء (مستخدمين بدور طبيب) ببياناتهم في العيادة. الطبيب اللي لسه
  /// ما اتسجلتش بياناته بيظهر باسمه بس.
  Future<List<DoctorProfile>> doctorProfiles({bool activeOnly = true}) async {
    final rows = await _db.rawQuery(
      "SELECT u.id AS uid, COALESCE(NULLIF(TRIM(u.full_name), ''), u.username) AS uname, p.* "
      'FROM users u LEFT JOIN doctor_profiles p ON p.user_id = u.id AND p.deleted_at IS NULL '
      "WHERE u.role = 'doctor' AND u.is_active = 1 AND u.deleted_at IS NULL "
      'ORDER BY uname COLLATE NOCASE',
    );
    final out = <DoctorProfile>[];
    for (final r in rows) {
      final map = Map<String, dynamic>.from(r);
      map['user_id'] = r['uid'];
      final display = (r['display_name'] as String?)?.trim();
      map['display_name'] = (display == null || display.isEmpty) ? r['uname'] : display;
      final p = DoctorProfile.fromMap(map);
      if (activeOnly && !p.isActive) continue;
      out.add(p);
    }
    return out;
  }

  Future<DoctorProfile?> doctorProfile(int userId) async {
    for (final p in await doctorProfiles(activeOnly: false)) {
      if (p.userId == userId) return p;
    }
    return null;
  }

  Future<void> saveDoctorProfile(DoctorProfile p) async {
    if (p.consultFee < 0 || p.followupFee < 0) throw const DataException('err_price_negative');
    if (p.name.trim().isEmpty) throw const DataException('err_appt_customer_required');
    final now = DateTime.now().toIso8601String();
    final values = <String, Object?>{
      'display_name': p.name.trim(),
      'specialty': _clean(p.specialty),
      'room': _clean(p.room),
      'shift_start': _clean(p.shiftStart),
      'shift_end': _clean(p.shiftEnd),
      'work_days': (p.workDays.toList()..sort()).join(','),
      'consult_fee': p.consultFee,
      'followup_fee': p.followupFee,
      'is_active': p.isActive ? 1 : 0,
      'updated_at': now,
    };
    final existing = await _db.query('doctor_profiles', columns: <String>['id'], where: 'user_id = ?', whereArgs: <Object?>[p.userId], limit: 1);
    if (existing.isEmpty) {
      await _db.insert('doctor_profiles', <String, Object?>{'user_id': p.userId, ...values, 'created_at': now});
    } else {
      await _db.update('doctor_profiles', <String, Object?>{...values, 'deleted_at': null}, where: 'id = ?', whereArgs: <Object?>[existing.first['id']]);
    }
    AppEvents.instance.notifyDataChanged('doctor_profiles');
  }

  /// الطبيب وصل (حضور الشيفت) أو مشي.
  Future<void> doctorCheck(int userId, {required bool checkIn, DateTime? at}) async {
    final profile = await doctorProfile(userId);
    if (profile == null) throw const DataException('err_clinic_doctor_unknown');
    if (profile.id == null) await saveDoctorProfile(profile);
    final when = (at ?? DateTime.now()).toIso8601String();
    await _db.update(
      'doctor_profiles',
      <String, Object?>{checkIn ? 'checked_in_at' : 'checked_out_at': when, 'updated_at': DateTime.now().toIso8601String()},
      where: 'user_id = ?',
      whereArgs: <Object?>[userId],
    );
    AppEvents.instance.notifyDataChanged('doctor_profiles');
  }

  /// سعر الكشف أو الإعادة للطبيب (أو السعر العام لو مالوش سعر).
  Future<double> feeFor(int? doctorUserId, String visitType) async {
    if (doctorUserId != null) {
      final p = await doctorProfile(doctorUserId);
      if (p != null) {
        final fee = visitType == ClinicVisitType.followup ? p.followupFee : p.consultFee;
        if (fee > 0) return fee;
      }
    }
    return defaultConsultFee();
  }

  // ---------- سجل المرضى ----------

  /// رقم ملف جديد بالترتيب.
  Future<String> _nextFileNo(DatabaseExecutor db) async {
    final rows = await db.rawQuery("SELECT MAX(CAST(file_no AS INTEGER)) AS m FROM patient_profiles WHERE file_no GLOB '[0-9]*'");
    final next = ((rows.first['m'] as num?) ?? 0).toInt() + 1;
    return next.toString().padLeft(5, '0');
  }

  /// المرضى المسجلين (بحث بالاسم أو التليفون أو رقم الملف).
  Future<List<PatientRecord>> patients({String? search, int limit = 100}) async {
    final where = <String>['s.deleted_at IS NULL', 'p.deleted_at IS NULL'];
    final args = <Object?>[];
    final t = _clean(search);
    if (t != null) {
      where.add('(s.name LIKE ? OR s.phone LIKE ? OR p.file_no LIKE ?)');
      args.addAll(<Object?>['%$t%', '%$t%', '%$t%']);
    }
    final rows = await _db.rawQuery(
      'SELECT s.id AS subscriber_id, s.name, s.phone, p.file_no, p.gender, p.birth_date, p.source, p.address '
      'FROM patient_profiles p JOIN subscribers s ON s.id = p.subscriber_id '
      'WHERE ${where.join(' AND ')} ORDER BY p.id DESC LIMIT ?',
      <Object?>[...args, limit],
    );
    return rows.map(PatientRecord.fromMap).toList();
  }

  /// مريض بنفس رقم التليفون (عشان ما يتسجلش مرتين).
  Future<PatientRecord?> patientByPhone(String phone) async {
    final p = _clean(phone);
    if (p == null) return null;
    final rows = await _db.rawQuery(
      'SELECT s.id AS subscriber_id, s.name, s.phone, p.file_no, p.gender, p.birth_date, p.source, p.address '
      'FROM patient_profiles p JOIN subscribers s ON s.id = p.subscriber_id '
      'WHERE s.deleted_at IS NULL AND p.deleted_at IS NULL AND s.phone = ? LIMIT 1',
      <Object?>[p],
    );
    return rows.isEmpty ? null : PatientRecord.fromMap(rows.first);
  }

  Future<PatientRecord?> patientById(int subscriberId) async {
    final rows = await _db.rawQuery(
      'SELECT s.id AS subscriber_id, s.name, s.phone, p.file_no, p.gender, p.birth_date, p.source, p.address '
      'FROM subscribers s LEFT JOIN patient_profiles p ON p.subscriber_id = s.id AND p.deleted_at IS NULL '
      'WHERE s.id = ? LIMIT 1',
      <Object?>[subscriberId],
    );
    if (rows.isEmpty) return null;
    final map = Map<String, dynamic>.from(rows.first);
    map['file_no'] ??= '';
    return PatientRecord.fromMap(map);
  }

  /// تسجيل مريض جديد (حضور أو مكالمة). المريض بيتسجل كعميل من غير اشتراك ولا
  /// دفع، وبياخد رقم ملف. لو التليفون مسجّل قبل كده بيرجع الملف القديم.
  Future<PatientRecord> registerPatient({
    required String name,
    String? phone,
    String? gender,
    DateTime? birthDate,
    String source = PatientSource.walkIn,
    String? address,
    int? branchId,
  }) async {
    if (name.trim().isEmpty) throw const DataException('err_appt_customer_required');
    final existing = await patientByPhone(phone ?? '');
    if (existing != null) return existing;
    final now = DateTime.now();
    final iso = now.toIso8601String();
    final subscriberId = await _db.transaction<int>((txn) async {
      final sid = await txn.insert('subscribers', <String, Object?>{
        'name': name.trim(),
        'phone': _clean(phone),
        'status': 'active',
        'subscription_amount': 0,
        'registration_date': iso,
        'debts': 0,
        'branch_id': BranchScope.resolveWritableBranch(branchId),
        'created_at': iso,
        'updated_at': iso,
      });
      await txn.insert('patient_profiles', <String, Object?>{
        'subscriber_id': sid,
        'file_no': await _nextFileNo(txn),
        'gender': _clean(gender),
        'birth_date': birthDate == null ? null : _dayKey(birthDate),
        'source': PatientSource.all.contains(source) ? source : PatientSource.walkIn,
        'address': _clean(address),
        'created_at': iso,
        'updated_at': iso,
      });
      return sid;
    });
    AppEvents.instance.notifyDataChanged('subscribers');
    return (await patientById(subscriberId))!;
  }

  /// عميل قديم (اتسجل قبل سجل المرضى) بياخد رقم ملف.
  Future<PatientRecord> ensurePatientFile(int subscriberId, {String source = PatientSource.walkIn}) async {
    final current = await patientById(subscriberId);
    if (current == null) throw const DataException('err_clinic_visit_not_found');
    if (current.fileNo.isNotEmpty) return current;
    final iso = DateTime.now().toIso8601String();
    await _db.transaction((txn) async {
      await txn.insert('patient_profiles', <String, Object?>{
        'subscriber_id': subscriberId,
        'file_no': await _nextFileNo(txn),
        'source': source,
        'created_at': iso,
        'updated_at': iso,
      });
    });
    return (await patientById(subscriberId))!;
  }
}
