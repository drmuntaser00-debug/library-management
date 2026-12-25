import '../../data/database/app_database.dart';
import '../../models/user.dart';
import '../security/password_hasher.dart';
import '../../l10n/ui_strings.dart';

/// حساب السيرفر الثابت (حساب الجهاز/الماكينة) — منفصل تماماً عن حسابات
/// المدير والمستخدمين. لا يُسجَّل الدخول به إلا من جهاز السيرفر نفسه، ولا يُحذف،
/// ويحمل هوية الجهاز الثابتة للسيرفر ويظهر في قائمة الأجهزة كجهاز السيرفر.
class HubServerAccount {
  HubServerAccount._();

  static const String username = 'server';
  static String get displayName => tr('server_device_name');
  static const String deviceId = 'hub-server';
  static const String roleValue = 'superAdmin';
  static const String marker = 'server';
  static const String lockedHash = '!server-account-locked!';

  static bool isReservedUsername(String? value) =>
      (value ?? '').trim().toLowerCase() == username;

  static bool isServerAccount(User? user) =>
      user != null && isReservedUsername(user.username);

  static bool isServerRow(Map<String, dynamic> row) =>
      isReservedUsername(row['username']?.toString());

  /// يضمن وجود حساب السيرفر مرة واحدة ويعيده. آمن ومتكرر.
  static Future<Map<String, dynamic>> ensure(
    AppDatabase appDatabase, {
    String? initialPassword,
  }) async {
    final db = appDatabase.db;
    final rows = await db.query(
      'users',
      where: 'username = ?',
      whereArgs: <Object?>[username],
      limit: 1,
    );
    final now = DateTime.now().toIso8601String();
    if (rows.isNotEmpty) {
      final row = rows.first;
      final currentHash = (row['password_hash'] as String?) ?? '';
      final needsFix = row['deleted_at'] != null ||
          row['is_active'] != 1 ||
          row['job_title'] != marker ||
          row['role'] != roleValue;
      final needsPassword = initialPassword != null &&
          initialPassword.isNotEmpty &&
          (currentHash.isEmpty || currentHash == lockedHash);
      if (needsFix || needsPassword) {
        final updates = <String, Object?>{
          if (needsFix) 'deleted_at': null,
          if (needsFix) 'is_active': 1,
          if (needsFix) 'role': roleValue,
          if (needsFix) 'job_title': marker,
          if (needsFix && (row['full_name']?.toString().trim().isEmpty ?? true))
            'full_name': displayName,
          'updated_at': now,
        };
        if (needsPassword) {
          final salt = PasswordHasher.generateSalt();
          updates['password_salt'] = salt;
          updates['password_hash'] = PasswordHasher.hash(initialPassword!, salt);
        }
        await db.update('users', updates, where: 'id = ?', whereArgs: <Object?>[row['id']]);
        final fixed = await db.query(
          'users',
          where: 'id = ?',
          whereArgs: <Object?>[row['id']],
          limit: 1,
        );
        if (fixed.isNotEmpty) return Map<String, dynamic>.from(fixed.first);
      }
      return Map<String, dynamic>.from(row);
    }
    final salt = PasswordHasher.generateSalt();
    final hash = (initialPassword != null && initialPassword.isNotEmpty)
        ? PasswordHasher.hash(initialPassword, salt)
        : lockedHash;
    final id = await db.insert('users', <String, Object?>{
      'username': username,
      'full_name': displayName,
      'password_hash': hash,
      'password_salt': salt,
      'role': roleValue,
      'job_title': marker,
      'is_active': 1,
      'created_at': now,
      'updated_at': now,
    });
    return <String, dynamic>{
      'id': id,
      'username': username,
      'full_name': displayName,
      'role': roleValue,
      'job_title': marker,
    };
  }

  /// تعيين/تغيير كلمة مرور حساب السيرفر (من جهاز السيرفر فقط).
  static Future<void> setPassword(AppDatabase appDatabase, String password) async {
    final clean = password.trim();
    if (clean.length < 6) {
      throw ArgumentError('server_account_password_short');
    }
    await ensure(appDatabase);
    final salt = PasswordHasher.generateSalt();
    final hash = PasswordHasher.hash(clean, salt);
    await appDatabase.db.update(
      'users',
      <String, Object?>{
        'password_hash': hash,
        'password_salt': salt,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'username = ?',
      whereArgs: <Object?>[username],
    );
  }

  static Future<int?> idOf(AppDatabase appDatabase) async {
    final rows = await appDatabase.db.query(
      'users',
      columns: <String>['id'],
      where: 'username = ?',
      whereArgs: <Object?>[username],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final raw = rows.first['id'];
    return raw is int ? raw : int.tryParse('${raw ?? ''}');
  }
}
