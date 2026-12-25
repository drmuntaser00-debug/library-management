import 'package:sqflite/sqflite.dart';

/// إضافات المخطط للإصدار 12: صلاحيات الشاشات لكل موظف.
/// - users.allowed_screens: قائمة JSON بمعرّفات الشاشات اللي المدير سمح بيها
///   للمستخدم ده. NULL معناها «حسب الدور» (السلوك القديم).
/// تُنفَّذ بفحص الأعمدة عند كل فتح لتعمل على القواعد القديمة والجديدة.
class SchemaV12 {
  SchemaV12._();

  static Future<void> ensure(Database db) async {
    final columns = await db.rawQuery('PRAGMA table_info(users)');
    if (columns.isEmpty) return;
    final exists = columns.any((row) => row['name'] == 'allowed_screens');
    if (!exists) {
      await db.execute('ALTER TABLE users ADD COLUMN allowed_screens TEXT');
    }
  }
}
