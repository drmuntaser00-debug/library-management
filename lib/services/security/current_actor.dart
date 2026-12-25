import 'package:sqflite/sqflite.dart';

import '../../models/user.dart';

/// الفاعل الحالي (المستخدم المسجّل دخوله) اللي بيعمل العمليات.
/// بيتحفظ في جدول app_session (سطر واحد id = 1) عشان تقرأه مشغلات قاعدة
/// البيانات في سجل التدقيق، وبيتحدّث عند كل تسجيل دخول أو خروج.
class CurrentActor {
  CurrentActor._();

  static int? userId;
  static String? userName;

  static bool get hasActor =>
      userId != null || (userName != null && userName!.trim().isNotEmpty);

  /// أعمدة الفاعل اللي تُضاف لصفوف الإدخال في الجداول المهمة.
  static Map<String, Object?> get columns => <String, Object?>{
        'user_id': userId,
        'user_name': userName,
      };

  /// الاسم الظاهر للمستخدم: الاسم الكامل لو موجود وإلا اسم الدخول.
  static String resolveName(User? user) {
    if (user == null) return '';
    final full = (user.fullName ?? '').trim();
    if (full.isNotEmpty) return full;
    return user.username.trim();
  }

  /// يضبط الفاعل الحالي ويكتبه في app_session (سطر واحد id = 1).
  static Future<void> setActor(
    DatabaseExecutor? db, {
    int? userId,
    String? userName,
  }) async {
    CurrentActor.userId = userId;
    final trimmed = (userName ?? '').trim();
    CurrentActor.userName = trimmed.isEmpty ? null : trimmed;
    if (db == null) return;
    try {
      await db.insert(
        'app_session',
        <String, Object?>{
          'id': 1,
          'user_id': userId,
          'user_name': CurrentActor.userName,
          'updated_at': DateTime.now().toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (_) {
      // الجدول قد لا يكون موجوداً في قاعدة قديمة جداً؛ نكمل بدون فشل.
    }
  }

  static Future<void> applyUser(DatabaseExecutor? db, User? user) async {
    if (user == null) {
      await setActor(db, userId: null, userName: null);
      return;
    }
    await setActor(db, userId: user.id, userName: resolveName(user));
  }

  static Future<void> clear(DatabaseExecutor? db) =>
      setActor(db, userId: null, userName: null);
}
