import 'package:sqflite/sqflite.dart';

import '../../models/cheque_installment.dart';
import '../../utils/type_parsers.dart';
import '../data_exception.dart';
import '../database/app_database.dart';
import '../../services/security/current_actor.dart';

/// الشيكات الآجلة وأقساط العملاء.
class ChequeRepository {
  ChequeRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.db;

  Future<List<PostdatedCheque>> listCheques({
    String? status,
    String? direction,
    int? branchId,
  }) async {
    final where = <String>['deleted_at IS NULL'];
    final args = <Object?>[];
    if (status != null && status.isNotEmpty) {
      where.add('status = ?');
      args.add(status);
    }
    if (direction != null && direction.isNotEmpty) {
      where.add('direction = ?');
      args.add(direction);
    }
    if (branchId != null) {
      where.add('(branch_id = ? OR branch_id IS NULL)');
      args.add(branchId);
    }
    final rows = await _db.query(
      'postdated_cheques',
      where: where.join(' AND '),
      whereArgs: args,
      orderBy: 'due_date ASC',
    );
    return rows.map(PostdatedCheque.fromMap).toList();
  }

  Future<PostdatedCheque?> getCheque(int id) async {
    final rows = await _db.query(
      'postdated_cheques',
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return PostdatedCheque.fromMap(rows.first);
  }

  Future<PostdatedCheque> saveCheque(PostdatedCheque cheque) async {
    if (cheque.partyName.trim().isEmpty) {
      throw const DataException('اسم الطرف مطلوب');
    }
    if (cheque.amount <= 0) {
      throw const DataException('المبلغ يجب أن يكون أكبر من صفر');
    }
    final now = DateTime.now();
    final updated = cheque.copyWith(updatedAt: now);
    if (updated.id == null) {
      final data = updated.toMap()..remove('id');
      data['user_id'] = CurrentActor.userId;
      data['user_name'] = CurrentActor.userName;
      final id = await _db.insert('postdated_cheques', data);
      return (await getCheque(id)) ?? updated;
    }
    final data = updated.toMap()
      ..remove('id')
      ..remove('created_at');
    await _db.update(
      'postdated_cheques',
      data,
      where: 'id = ?',
      whereArgs: <Object?>[updated.id],
    );
    return (await getCheque(updated.id!)) ?? updated;
  }

  Future<void> setChequeStatus(int id, String status) async {
    await _db.update(
      'postdated_cheques',
      <String, Object?>{'status': status, 'updated_at': isoNow()},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> deleteCheque(int id) async {
    final now = isoNow();
    await _db.update(
      'postdated_cheques',
      <String, Object?>{'deleted_at': now, 'updated_at': now},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  /// ملخص الشيكات المعلقة: وارد، صادر، متأخر، ومستحق خلال 7 أيام.
  Future<Map<String, double>> chequeSummary({int? branchId}) async {
    final cheques = await listCheques(status: 'pending', branchId: branchId);
    double incoming = 0;
    double outgoing = 0;
    double overdue = 0;
    double dueSoon = 0;
    final now = DateTime.now();
    for (final cheque in cheques) {
      if (cheque.isIncoming) {
        incoming += cheque.amount;
      } else {
        outgoing += cheque.amount;
      }
      if (cheque.dueDate.isBefore(now)) {
        overdue += cheque.amount;
      } else if (cheque.daysLeft <= 7) {
        dueSoon += cheque.amount;
      }
    }
    return <String, double>{
      'incoming': incoming,
      'outgoing': outgoing,
      'overdue': overdue,
      'dueSoon': dueSoon,
    };
  }

  Future<List<CustomerInstallment>> listInstallments({
    int? branchId,
    bool onlyUnpaid = false,
  }) async {
    final where = <String>[];
    final args = <Object?>[];
    if (onlyUnpaid) {
      where.add("status NOT IN ('paid', 'cancelled')");
    }
    if (branchId != null) {
      where.add('(branch_id = ? OR branch_id IS NULL)');
      args.add(branchId);
    }
    final rows = await _db.query(
      'customer_installments',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args,
      orderBy: 'due_date ASC',
    );
    return rows.map(CustomerInstallment.fromMap).toList();
  }

  Future<CustomerInstallment?> getInstallment(int id) async {
    final rows = await _db.query(
      'customer_installments',
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return CustomerInstallment.fromMap(rows.first);
  }

  Future<CustomerInstallment> saveInstallment(CustomerInstallment item) async {
    if (item.customerName.trim().isEmpty) {
      throw const DataException('اسم العميل مطلوب');
    }
    if (item.amount <= 0) {
      throw const DataException('قيمة القسط يجب أن تكون أكبر من صفر');
    }
    final now = DateTime.now();
    final status = item.computedStatus;
    final updated = item.copyWith(status: status, updatedAt: now);
    if (updated.id == null) {
      final data = updated.toMap()..remove('id');
      data['user_id'] = CurrentActor.userId;
      data['user_name'] = CurrentActor.userName;
      final id = await _db.insert('customer_installments', data);
      return (await getInstallment(id)) ?? updated;
    }
    final data = updated.toMap()
      ..remove('id')
      ..remove('created_at');
    await _db.update(
      'customer_installments',
      data,
      where: 'id = ?',
      whereArgs: <Object?>[updated.id],
    );
    return (await getInstallment(updated.id!)) ?? updated;
  }

  /// سداد مبلغ من قسط؛ لا يتجاوز المتبقي ويحدّث الحالة تلقائياً.
  Future<CustomerInstallment> payInstallment(int id, double amount) async {
    if (amount <= 0) throw const DataException('المبلغ يجب أن يكون أكبر من صفر');
    final current = await getInstallment(id);
    if (current == null) throw const DataException('القسط غير موجود');
    final paid = current.paidAmount + amount;
    final capped = paid > current.amount ? current.amount : paid;
    final next = current.copyWith(
      paidAmount: capped,
      status: capped >= current.amount ? 'paid' : 'partial',
      updatedAt: DateTime.now(),
    );
    final data = next.toMap()
      ..remove('id')
      ..remove('created_at');
    await _db.update(
      'customer_installments',
      data,
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    return (await getInstallment(id)) ?? next;
  }

  Future<void> deleteInstallment(int id) async {
    await _db.delete('customer_installments', where: 'id = ?', whereArgs: <Object?>[id]);
  }

  /// إجمالي الأقساط: المتبقي، المتأخر، والمحصّل.
  Future<Map<String, double>> installmentSummary({int? branchId}) async {
    final items = await listInstallments(branchId: branchId);
    double remaining = 0;
    double overdue = 0;
    double collected = 0;
    for (final item in items) {
      if (item.status == 'cancelled') continue;
      collected += item.paidAmount;
      remaining += item.remaining;
      if (item.isOverdue) overdue += item.remaining;
    }
    return <String, double>{
      'remaining': remaining,
      'overdue': overdue,
      'collected': collected,
    };
  }
}
