import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show databaseFactoryFfi, sqfliteFfiInit;

import 'audit_triggers.dart';
import 'database_schema.dart';
import 'schema_v4.dart';
import 'schema_v5.dart';
import 'schema_v6.dart';
import 'schema_v7.dart';
import 'schema_v8.dart';
import 'schema_v9.dart';
import 'schema_v10.dart';
import 'schema_v11.dart';
import 'schema_v12.dart';
import 'schema_v13.dart';
import 'schema_v14.dart';
import 'schema_v15.dart';
import 'sync_triggers.dart';

/// الغلاف الرئيسي لاتصال SQLite المحلي.
class AppDatabase {
  AppDatabase._(this.db);

  /// اتصال قاعدة البيانات. كل المستودعات تستخدمه ولا يوجد أي استعلام شبكي.
  final Database db;

  static Future<AppDatabase> open({String? path, DatabaseFactory? factory}) async {
    final dbFactory = factory ?? await _defaultFactory();
    final dbPath = path ?? await _defaultPath();
    final database = await dbFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: DatabaseSchema.version,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: DatabaseSchema.onCreate,
        onUpgrade: DatabaseSchema.onUpgrade,
        onOpen: DatabaseSchema.onOpen,
      ),
    );
    // إضافات الإصدار 4 (اشتراك المنصة، التدقيق، المشتريات، الولاء) — IF NOT EXISTS.
    await SchemaV4.ensure(database);
    // إضافات الإصدار 5 (شيكات، مجموعات، جرد، ورديات، موردون، تراخيص، تقارير) — IF NOT EXISTS.
    await SchemaV5.ensure(database);
    // إضافات الإصدار 6 (التذكيرات المخصصة وسجل الإشعارات) — IF NOT EXISTS.
    await SchemaV6.ensure(database);
    // إضافات الإصدار 7 (المسمى الوظيفي للمستخدم) — IF NOT EXISTS/فحص الأعمدة.
    await SchemaV7.ensure(database);
    // إضافات الإصدار 8 (مكتبة المذاكرة: الكراسي، الزيارات، التابات، الكاميرات) — IF NOT EXISTS.
    await SchemaV8.ensure(database);
    // إضافات الإصدار 9 (ربط المستخدم بالفروع: users.branch_id) — فحص الأعمدة.
    await SchemaV9.ensure(database);
    // إضافات الإصدار 10 (نقطة البيع الحديثة: إعفاء ضريبي، كود رف، خصم بند،
    // مفتاح منع التكرار، المبلغ المستلم والفكة) — فحص الأعمدة.
    await SchemaV10.ensure(database);
    // إضافات الإصدار 11 (جدول app_session وأعمدة الفاعل user_id/user_name) — فحص الأعمدة.
    await SchemaV11.ensure(database);
    // إضافات الإصدار 12 (الشاشات المسموحة لكل موظف: users.allowed_screens) — فحص الأعمدة.
    await SchemaV12.ensure(database);
    // إضافات الإصدار 13 (المواعيد وأوامر الشغل والغرف والمتجر) — IF NOT EXISTS.
    await SchemaV13.ensure(database);
    // إضافات الإصدار 14 (مسار المريض في العيادة) — IF NOT EXISTS وفحص الأعمدة.
    await SchemaV14.ensure(database);
    // إضافات الإصدار 15 (تطبيق العيادة والمطعم ومكتبة المذاكرة) — IF NOT EXISTS وفحص الأعمدة.
    await SchemaV15.ensure(database);
    // مشغلات sync_outbox تُنشأ عند كل فتح (IF NOT EXISTS) بعد كل الجداول، حتى تعمل
    // على القواعد القديمة وعلى جداول الإصدارات الجديدة بدون ترقية إصدار المخطط.
    await SyncTriggers.ensure(database);
    // مشغلات سجل التدقيق تُنشأ أيضاً بـ IF NOT EXISTS لكل قاعدة قائمة.
    await AuditTriggers.ensure(database);
    return AppDatabase._(database);
  }

  static Future<DatabaseFactory> _defaultFactory() async {
    if (kIsWeb) {
      return databaseFactory;
    }
    if (defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      sqfliteFfiInit();
      return databaseFactoryFfi;
    }
    return databaseFactory;
  }

  static Future<String> _defaultPath() async {
    final dir = await getApplicationDocumentsDirectory();
    return p.join(dir.path, 'library_management.db');
  }

  Future<void> close() => db.close();
}
