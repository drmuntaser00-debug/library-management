import 'package:sqflite/sqflite.dart';

import '../../models/employee.dart';
import '../../services/security/password_hasher.dart';
import '../../utils/type_parsers.dart';
import '../data_exception.dart';
import '../database/app_database.dart';
import '../../services/security/current_actor.dart';

class EmployeeRepository {
  EmployeeRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.db;

  Future<List<Employee>> list() async {
    final rows = await _db.query(
      'employees',
      where: 'deleted_at IS NULL',
      orderBy: 'created_at DESC',
    );
    return rows.map(Employee.fromMap).toList();
  }

  Future<int> count({bool activeOnly = false, int? branchId}) async {
    final where = <String>['deleted_at IS NULL'];
    final args = <Object?>[];
    if (activeOnly) where.add('is_active = 1');
    if (branchId != null) {
      where.add('branch_id = ?');
      args.add(branchId);
    }
    final rows = await _db.rawQuery(
      'SELECT COUNT(*) AS c FROM employees WHERE ${where.join(' AND ')}',
      args,
    );
    return (rows.first['c'] as int?) ?? 0;
  }

  /// عدد الموظفين على رأس العمل (نشط + غير محذوف).
  Future<int> countActive({int? branchId}) =>
      count(activeOnly: true, branchId: branchId);

  Future<Employee> addEmployee({
    required String name,
    String? email,
    String? phone,
    String? position,
    String? role,
    double salary = 0,
    String? username,
    String? password,
    String? notes,
    int? branchId,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) throw const DataException('اسم الموظف مطلوب');

    return _db.transaction<Employee>((txn) async {
      final nowDate = DateTime.now();
      final now = nowDate.toIso8601String();
      int? userId;

      if (password != null && password.isNotEmpty) {
        final loginName = (username ?? email ?? '').trim();
        if (loginName.isEmpty) {
          throw const DataException('اسم المستخدم أو البريد مطلوب لإنشاء حساب الموظف');
        }
        if (password.length < 6) {
          throw const DataException('كلمة المرور يجب أن تكون 6 أحرف على الأقل');
        }
        final existing = await txn.query(
          'users',
          where: 'username = ?',
          whereArgs: <Object?>[loginName],
          limit: 1,
        );
        if (existing.isNotEmpty) {
          throw const DataException('اسم المستخدم مستخدم بالفعل');
        }
        final salt = PasswordHasher.generateSalt();
        final hash = PasswordHasher.hash(password, salt);
        userId = await txn.insert('users', <String, Object?>{
          ...CurrentActor.columns,
          'username': loginName,
          'email': email?.trim(),
          'full_name': trimmedName,
          'phone': phone?.trim(),
          'password_hash': hash,
          'password_salt': salt,
          'role': role ?? 'employee',
          'branch_id': branchId,
          'is_active': 1,
          'created_at': now,
          'updated_at': now,
        });
      }

      final id = await txn.insert('employees', <String, Object?>{
        ...CurrentActor.columns,
        'user_id': userId,
        'name': trimmedName,
        'email': email?.trim(),
        'phone': phone?.trim(),
        'position': position?.trim(),
        'salary': salary,
        'is_active': 1,
        'hire_date': now,
        'notes': notes?.trim(),
        'branch_id': branchId,
        'created_at': now,
        'updated_at': now,
      });

      return Employee(
        id: id,
        userId: userId,
        name: trimmedName,
        email: email?.trim(),
        phone: phone?.trim(),
        position: position?.trim(),
        salary: salary,
        isActive: true,
        hireDate: nowDate,
        notes: notes?.trim(),
        branchId: branchId,
        createdAt: nowDate,
        updatedAt: nowDate,
      );
    });
  }

  Future<void> updateEmployee(Employee employee) async {
    final id = employee.id;
    if (id == null) throw const DataException('معرف الموظف غير موجود');
    final data = employee.toMap()..remove('id');
    data['updated_at'] = isoNow();
    await _db.update('employees', data, where: 'id = ?', whereArgs: <Object?>[id]);
    // نحافظ على ربط حساب الموظف بنفس الفرع.
    if (employee.userId != null) {
      await _db.update(
        'users',
        <String, Object?>{'branch_id': employee.branchId, 'updated_at': isoNow()},
        where: 'id = ?',
        whereArgs: <Object?>[employee.userId],
      );
    }
  }

  Future<void> toggleActive(int id, bool isActive) async {
    await _db.update(
      'employees',
      <String, Object?>{'is_active': boolToInt(isActive), 'updated_at': isoNow()},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> updateSalary(int id, double salary) async {
    if (salary < 0) throw const DataException('الراتب لا يمكن أن يكون سالباً');
    await _db.update(
      'employees',
      <String, Object?>{'salary': salary, 'updated_at': isoNow()},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> softDelete(int id) async {
    final now = isoNow();
    await _db.update(
      'employees',
      <String, Object?>{'deleted_at': now, 'is_active': 0, 'updated_at': now},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }
}
