import 'package:sqflite/sqflite.dart';

import '../../models/user.dart';
import '../../services/security/password_hasher.dart';
import '../../utils/type_parsers.dart';
import '../data_exception.dart';
import '../database/app_database.dart';
import '../../services/security/current_actor.dart';

/// كل عمليات المستخدمين والمصادقة محلياً في SQLite.
class AuthRepository {
  AuthRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.db;

  Future<int> countUsers() async {
    final rows = await _db.rawQuery('SELECT COUNT(*) AS c FROM users WHERE deleted_at IS NULL');
    return (rows.first['c'] as int?) ?? 0;
  }

  Future<List<User>> listUsers({bool includeDeleted = false}) async {
    final rows = await _db.query(
      'users',
      where: includeDeleted ? null : 'deleted_at IS NULL',
      orderBy: 'created_at DESC',
    );
    return rows.map(User.fromMap).toList();
  }

  Future<User?> getById(int id) async {
    final rows = await _db.query(
      'users',
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return User.fromMap(rows.first);
  }

  Future<User?> findByUsername(String username) async {
    final rows = await _db.query(
      'users',
      where: 'username = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[username.trim()],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return User.fromMap(rows.first);
  }

  Future<User> createUser({
    required String username,
    required String password,
    String? email,
    String? fullName,
    String? phone,
    UserRole role = UserRole.employee,
    String? jobTitle,
    int? branchId,
    bool isActive = true,
  }) async {
    final trimmed = username.trim();
    if (trimmed.isEmpty) throw const DataException('اسم المستخدم مطلوب');
    if (password.length < 6) throw const DataException('كلمة المرور يجب أن تكون 6 أحرف على الأقل');

    final existing = await _db.query(
      'users',
      where: 'username = ?',
      whereArgs: <Object?>[trimmed],
      limit: 1,
    );
    if (existing.isNotEmpty) throw const DataException('اسم المستخدم مستخدم بالفعل');

    final salt = PasswordHasher.generateSalt();
    final hash = PasswordHasher.hash(password, salt);
    final nowDate = DateTime.now();
    final now = nowDate.toIso8601String();

    final id = await _db.insert('users', <String, Object?>{
      ...CurrentActor.columns,
      'username': trimmed,
      'email': email?.trim(),
      'full_name': fullName?.trim(),
      'phone': phone?.trim(),
      'password_hash': hash,
      'password_salt': salt,
      'role': role.value,
      'job_title': jobTitle?.trim(),
      'branch_id': branchId,
      'is_active': boolToInt(isActive),
      'created_at': now,
      'updated_at': now,
    });

    return User(
      id: id,
      username: trimmed,
      email: email?.trim(),
      fullName: fullName?.trim(),
      phone: phone?.trim(),
      passwordHash: hash,
      passwordSalt: salt,
      role: role,
      jobTitle: jobTitle?.trim(),
      branchId: branchId,
      isActive: isActive,
      createdAt: nowDate,
      updatedAt: nowDate,
    );
  }

  Future<User?> authenticate(String username, String password) async {
    final user = await findByUsername(username);
    if (user == null) return null;
    if (!user.isActive) return null;
    if (!PasswordHasher.verify(password, user.passwordSalt, user.passwordHash)) {
      return null;
    }
    return user;
  }

  Future<void> updateUser(User user) async {
    final id = user.id;
    if (id == null) throw const DataException('معرف المستخدم غير موجود');
    final data = user.toMap()..remove('id');
    data['updated_at'] = isoNow();
    await _db.update('users', data, where: 'id = ?', whereArgs: <Object?>[id]);
  }

  Future<void> updateJobTitle(int userId, String? jobTitle) async {
    await _db.update(
      'users',
      <String, Object?>{'job_title': jobTitle?.trim(), 'updated_at': isoNow()},
      where: 'id = ?',
      whereArgs: <Object?>[userId],
    );
  }

  Future<void> updateBranch(int userId, int? branchId) async {
    await _db.update(
      'users',
      <String, Object?>{'branch_id': branchId, 'updated_at': isoNow()},
      where: 'id = ?',
      whereArgs: <Object?>[userId],
    );
  }

  Future<void> updateRole(int userId, UserRole role) async {
    await _db.update(
      'users',
      <String, Object?>{'role': role.value, 'updated_at': isoNow()},
      where: 'id = ?',
      whereArgs: <Object?>[userId],
    );
  }

  /// حفظ الشاشات اللي المدير سمح بيها للمستخدم (null = حسب الدور).
  Future<void> updateAllowedScreens(int userId, Set<String>? screens) async {
    await _db.update(
      'users',
      <String, Object?>{
        'allowed_screens': encodeAllowedScreens(screens),
        'updated_at': isoNow(),
      },
      where: 'id = ?',
      whereArgs: <Object?>[userId],
    );
  }

  Future<void> setActive(int userId, bool isActive) async {
    await _db.update(
      'users',
      <String, Object?>{'is_active': boolToInt(isActive), 'updated_at': isoNow()},
      where: 'id = ?',
      whereArgs: <Object?>[userId],
    );
  }

  Future<void> updatePassword(int userId, String newPassword) async {
    if (newPassword.length < 6) throw const DataException('كلمة المرور يجب أن تكون 6 أحرف على الأقل');
    final salt = PasswordHasher.generateSalt();
    final hash = PasswordHasher.hash(newPassword, salt);
    await _db.update(
      'users',
      <String, Object?>{
        'password_hash': hash,
        'password_salt': salt,
        'updated_at': isoNow(),
      },
      where: 'id = ?',
      whereArgs: <Object?>[userId],
    );
  }

  Future<void> softDelete(int userId) async {
    final now = isoNow();
    await _db.update(
      'users',
      <String, Object?>{'deleted_at': now, 'is_active': 0, 'updated_at': now},
      where: 'id = ?',
      whereArgs: <Object?>[userId],
    );
  }
}
