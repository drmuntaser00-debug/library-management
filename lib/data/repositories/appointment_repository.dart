import 'package:sqflite/sqflite.dart';

import '../../models/appointment.dart';
import '../../models/sale.dart';
import '../../services/security/branch_scope.dart';
import '../../services/security/current_actor.dart';
import '../../state/app_events.dart';
import '../data_exception.dart';
import '../database/app_database.dart';
import 'sales_repository.dart';

/// المواعيد والحجز: إضافة موعد مع منع التعارض على نفس الموظف، وتغيير حالته،
/// وإنهاؤه بفاتورة خدمة تدخل المبيعات والحسابات.
class AppointmentRepository {
  AppointmentRepository(this._appDatabase, this._sales);

  final AppDatabase _appDatabase;
  final SalesRepository _sales;

  Database get _db => _appDatabase.db;

  Future<List<Appointment>> list({
    required DateTime from,
    required DateTime to,
    int? branchId,
    int? employeeId,
  }) async {
    final where = <String>['deleted_at IS NULL', 'start_at >= ?', 'start_at < ?'];
    final args = <Object?>[from.toIso8601String(), to.toIso8601String()];
    final branch = BranchScope.effectiveBranchId(branchId);
    if (branch != null) {
      where.add('(branch_id IS NULL OR branch_id = ?)');
      args.add(branch);
    }
    if (employeeId != null) {
      where.add('employee_id = ?');
      args.add(employeeId);
    }
    final rows = await _db.query(
      'appointments',
      where: where.join(' AND '),
      whereArgs: args,
      orderBy: 'start_at ASC, id ASC',
    );
    return rows.map(Appointment.fromMap).toList();
  }

  Future<Appointment?> getById(int id) async {
    final rows = await _db.query('appointments', where: 'id = ? AND deleted_at IS NULL', whereArgs: <Object?>[id], limit: 1);
    return rows.isEmpty ? null : Appointment.fromMap(rows.first);
  }

  /// موعد آخر لنفس الموظف بيتقاطع مع الوقت ده (لو موجود).
  Future<Appointment?> findConflict({
    required int employeeId,
    required DateTime start,
    required DateTime end,
    int? ignoreId,
  }) async {
    final marks = List<String>.filled(AppointmentStatus.occupying.length, '?').join(',');
    final rows = await _db.query(
      'appointments',
      where: 'deleted_at IS NULL AND employee_id = ? AND status IN ($marks) '
          'AND start_at < ? AND end_at > ?${ignoreId == null ? '' : ' AND id <> ?'}',
      whereArgs: <Object?>[
        employeeId,
        ...AppointmentStatus.occupying,
        end.toIso8601String(),
        start.toIso8601String(),
        if (ignoreId != null) ignoreId,
      ],
      limit: 1,
    );
    return rows.isEmpty ? null : Appointment.fromMap(rows.first);
  }

  void _validate(String customer, String service, DateTime start, DateTime end, double price) {
    if (customer.trim().isEmpty) throw const DataException('err_appt_customer_required');
    if (service.trim().isEmpty) throw const DataException('err_appt_service_required');
    if (!end.isAfter(start)) throw const DataException('err_appt_end_before_start');
    if (price < 0) throw const DataException('err_price_negative');
  }

  Future<Appointment> create({
    required String customerName,
    String? customerPhone,
    int? subscriberId,
    int? employeeId,
    String? employeeName,
    required String serviceName,
    double price = 0,
    required DateTime start,
    required DateTime end,
    String source = AppointmentSource.phone,
    String? notes,
    int? branchId,
  }) async {
    _validate(customerName, serviceName, start, end, price);
    if (employeeId != null) {
      final clash = await findConflict(employeeId: employeeId, start: start, end: end);
      if (clash != null) {
        throw DataException('err_appt_conflict', <String, Object>{'name': clash.customerName});
      }
    }
    final now = DateTime.now().toIso8601String();
    final branch = BranchScope.resolveWritableBranch(branchId);
    final id = await _db.insert('appointments', <String, Object?>{
      ...CurrentActor.columns,
      'branch_id': branch,
      'subscriber_id': subscriberId,
      'customer_name': customerName.trim(),
      'customer_phone': _clean(customerPhone),
      'employee_id': employeeId,
      'employee_name': _clean(employeeName),
      'service_name': serviceName.trim(),
      'price': price,
      'start_at': start.toIso8601String(),
      'end_at': end.toIso8601String(),
      'status': AppointmentStatus.booked,
      'source': AppointmentSource.all.contains(source) ? source : AppointmentSource.phone,
      'notes': _clean(notes),
      'created_at': now,
      'updated_at': now,
    });
    AppEvents.instance.notifyDataChanged('appointments');
    return (await getById(id))!;
  }

  /// تعديل وقت الموعد أو بياناته قبل إنهائه.
  Future<Appointment> reschedule(
    int id, {
    required DateTime start,
    required DateTime end,
    int? employeeId,
    String? employeeName,
  }) async {
    final current = await getById(id);
    if (current == null) throw const DataException('err_appt_not_found');
    if (!current.isOpen) throw const DataException('err_appt_closed');
    _validate(current.customerName, current.serviceName, start, end, current.price);
    final staff = employeeId ?? current.employeeId;
    if (staff != null) {
      final clash = await findConflict(employeeId: staff, start: start, end: end, ignoreId: id);
      if (clash != null) {
        throw DataException('err_appt_conflict', <String, Object>{'name': clash.customerName});
      }
    }
    await _db.update(
      'appointments',
      <String, Object?>{
        'start_at': start.toIso8601String(),
        'end_at': end.toIso8601String(),
        'employee_id': staff,
        if (employeeId != null) 'employee_name': _clean(employeeName),
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    AppEvents.instance.notifyDataChanged('appointments');
    return (await getById(id))!;
  }

  /// وصل، ملغي، أو لم يحضر. الإنهاء بفاتورة من [complete].
  Future<Appointment> setStatus(int id, String status) async {
    if (status == AppointmentStatus.completed || !AppointmentStatus.all.contains(status)) {
      throw const DataException('err_appt_bad_status');
    }
    final current = await getById(id);
    if (current == null) throw const DataException('err_appt_not_found');
    if (!current.isOpen) throw const DataException('err_appt_closed');
    await _db.update(
      'appointments',
      <String, Object?>{'status': status, 'updated_at': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    AppEvents.instance.notifyDataChanged('appointments');
    return (await getById(id))!;
  }

  /// إنهاء الموعد: فاتورة خدمة بالسعر (لو أكبر من صفر) وربطها بالموعد.
  Future<Appointment> complete(
    int id, {
    String paymentMethod = 'cash',
    double? paidAmount,
  }) async {
    final current = await getById(id);
    if (current == null) throw const DataException('err_appt_not_found');
    if (!current.isOpen) throw const DataException('err_appt_closed');
    int? saleId;
    if (current.price > 0) {
      final sale = await _sales.createSale(
        subscriberId: current.subscriberId,
        customerName: current.customerName,
        items: <SaleItemDraft>[
          SaleItemDraft.service(productName: current.serviceName, quantity: 1, unitPrice: current.price),
        ],
        paymentMethod: paymentMethod,
        paidAmount: paidAmount ?? current.price,
        branchId: current.branchId,
        orderType: 'appointment',
        idempotencyKey: 'appointment-$id',
      );
      saleId = sale.id;
    }
    await _db.update(
      'appointments',
      <String, Object?>{
        'status': AppointmentStatus.completed,
        'sale_id': saleId,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    AppEvents.instance.notifyDataChanged('appointments');
    return (await getById(id))!;
  }

  Future<void> delete(int id) async {
    await _db.update(
      'appointments',
      <String, Object?>{'deleted_at': DateTime.now().toIso8601String(), 'updated_at': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    AppEvents.instance.notifyDataChanged('appointments');
  }

  /// تسجيل إن التذكير اتبعت للعميل.
  Future<void> markReminded(int id) async {
    final now = DateTime.now().toIso8601String();
    await _db.update('appointments', <String, Object?>{'reminded_at': now, 'updated_at': now},
        where: 'id = ?', whereArgs: <Object?>[id]);
    AppEvents.instance.notifyDataChanged('appointments');
  }

  /// مواعيد يوم معيّن لسه ما اتبعتلهاش تذكير (محجوزة وليها رقم تليفون).
  Future<List<Appointment>> dueReminders(DateTime day, {int? branchId}) async {
    final start = DateTime(day.year, day.month, day.day);
    final list = await this.list(from: start, to: start.add(const Duration(days: 1)), branchId: branchId);
    return list
        .where((a) => a.status == AppointmentStatus.booked && a.remindedAt == null && (a.customerPhone ?? '').trim().isNotEmpty)
        .toList();
  }

  static String? _clean(String? v) => (v == null || v.trim().isEmpty) ? null : v.trim();
}
