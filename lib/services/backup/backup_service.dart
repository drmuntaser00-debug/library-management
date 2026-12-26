import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' show ConflictAlgorithm;

import '../../data/database/app_database.dart';
import '../../data/database/database_schema.dart';
import '../../data/data_exception.dart';
import 'backup_file_info.dart';

/// نسخ احتياطي واستعادة كاملة لكل جداول SQLite بصيغة JSON.
class BackupService {
  BackupService(this._appDatabase);

  final AppDatabase _appDatabase;

  /// مفتاح آخر نسخة احتياطية في جدول الإعدادات.
  static const String lastBackupKey = 'last_backup_at';

  /// بادئة اسم ملفات النسخ المحفوظة على الجهاز.
  static const String backupFilePrefix = 'library_backup_';

  /// ترتيب الإدخال (الآباء قبل الأبناء).
  static const List<String> tables = <String>[
    'branches',
    'subscription_plans',
    'users',
    'employees',
    'suppliers',
    'subscribers',
    'subscriptions',
    'products',
    'product_stock',
    'product_batches',
    'restaurant_tables',
    'inventory_movements',
    'purchase_orders',
    'purchase_items',
    'sales',
    'sale_items',
    'payments',
    'debts',
    'loyalty_transactions',
    'appointments',
    'work_orders',
    'work_order_items',
    'hotel_rooms',
    'room_bookings',
    'clinic_visits',
    'medical_records',
    'prescription_items',
    'lab_orders',
    'doctor_profiles',
    'patient_profiles',
    'product_recipes',
    'tenant_subscriptions',
    'settings',
    'sync_outbox',
  ];

  /// جداول تشغيلية لا تُستعاد من النسخة (سجل التدقيق وصندوق المزامنة).
  static const Set<String> _skippedOnRestore = <String>{'sync_outbox', 'audit_logs'};

  Future<Map<String, dynamic>> exportData() async {
    final db = _appDatabase.db;
    final data = <String, dynamic>{};
    for (final table in tables) {
      data[table] = await db.query(table);
    }
    return <String, dynamic>{
      'app': 'library_management',
      'schema_version': DatabaseSchema.version,
      'exported_at': DateTime.now().toIso8601String(),
      'tables': data,
    };
  }

  Future<String> exportToJson() async => jsonEncode(await exportData());

  /// حفظ النسخة في مجلد مستندات التطبيق وتسجيل وقتها كآخر نسخة احتياطية.
  Future<String> writeBackupFile(String json) async {
    final dir = await getApplicationDocumentsDirectory();
    final now = DateTime.now();
    final stamp = '${now.year}'
        '${now.month.toString().padLeft(2, '0')}'
        '${now.day.toString().padLeft(2, '0')}_'
        '${now.hour.toString().padLeft(2, '0')}'
        '${now.minute.toString().padLeft(2, '0')}';
    final file = File(p.join(dir.path, '$backupFilePrefix$stamp.json'));
    await file.writeAsString(json, flush: true);
    await markBackupDone(now);
    return file.path;
  }

  /// تسجيل وقت آخر نسخة احتياطية ناجحة.
  Future<void> markBackupDone(DateTime at) async {
    await _appDatabase.db.insert(
      'settings',
      <String, Object?>{
        'key': lastBackupKey,
        'value': at.toIso8601String(),
        'updated_at': at.toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// وقت آخر نسخة احتياطية أو null إذا لم تُنشأ بعد.
  Future<DateTime?> lastBackupAt() async {
    final rows = await _appDatabase.db.query(
      'settings',
      columns: <String>['value'],
      where: 'key = ?',
      whereArgs: <Object?>[lastBackupKey],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final value = rows.first['value'] as String?;
    if (value == null || value.isEmpty) return null;
    return DateTime.tryParse(value);
  }

  /// ملفات النسخ الاحتياطية المحفوظة على الجهاز، الأحدث أولاً.
  Future<List<BackupFileInfo>> listBackupFiles() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      if (!await dir.exists()) return <BackupFileInfo>[];
      final files = <BackupFileInfo>[];
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final name = p.basename(entity.path);
        if (!name.startsWith(backupFilePrefix) || !name.endsWith('.json')) continue;
        final stat = await entity.stat();
        files.add(
          BackupFileInfo(
            name: name,
            path: entity.path,
            modifiedAt: stat.modified,
            sizeBytes: stat.size,
          ),
        );
      }
      files.sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));
      return files;
    } catch (_) {
      return <BackupFileInfo>[];
    }
  }

  /// قراءة محتوى ملف نسخة احتياطية.
  Future<String> readBackupFile(String path) async {
    final file = File(path);
    if (!await file.exists()) throw const DataException('INVALID_BACKUP');
    return file.readAsString();
  }

  /// استعادة كاملة: يتحقق من الصياغة ثم يستبدل كل الجداول داخل معاملة واحدة.
  Future<void> importFromJson(String json) async {
    Map<String, dynamic> parsed;
    try {
      final decoded = jsonDecode(json);
      if (decoded is! Map<String, dynamic>) {
        throw const DataException('INVALID_BACKUP');
      }
      parsed = decoded;
    } catch (_) {
      throw const DataException('INVALID_BACKUP');
    }
    final tablesData = parsed['tables'];
    if (tablesData is! Map<String, dynamic>) {
      throw const DataException('INVALID_BACKUP');
    }

    final db = _appDatabase.db;
    await db.transaction((txn) async {
      for (final table in tables.reversed) {
        if (_skippedOnRestore.contains(table)) continue;
        await txn.delete(table);
      }
      for (final table in tables) {
        if (_skippedOnRestore.contains(table)) continue;
        final rows = tablesData[table];
        if (rows is! List) continue;
        for (final row in rows) {
          if (row is Map) {
            final map = Map<String, Object?>.from(row);
            await txn.insert(table, map);
          }
        }
      }
    });
    await _ensureDefaultsAfterRestore();
  }

  /// نسخة قديمة قد تخلو من جداول/إعدادات جديدة: أكمل الناقص بعد الاستعادة.
  Future<void> _ensureDefaultsAfterRestore() async {
    final db = _appDatabase.db;
    final now = DateTime.now().toIso8601String();
    final tenantRows = await db.query('tenant_subscriptions', limit: 1);
    if (tenantRows.isEmpty) {
      await db.insert('tenant_subscriptions', <String, Object?>{
        'plan_code': 'local',
        'plan_name': 'Free / Local',
        'price': 0.0,
        'starts_at': now,
        'expires_at': null,
        'max_users': 1,
        'max_branches': 1,
        'max_products': -1,
        'max_subscribers': -1,
        'status': 'active',
        'notes': 'ترخيص محلي مجاني افتراضي',
        'created_at': now,
        'updated_at': now,
      });
    }
    final defaults = <String, String>{
      'loyalty_enabled': '1',
      'loyalty_earn_rate': '0.05',
      'loyalty_point_value': '1.0',
      'loyalty_max_redeem_percent': '50',
    };
    for (final entry in defaults.entries) {
      final exists = await db.query(
        'settings',
        columns: <String>['key'],
        where: 'key = ?',
        whereArgs: <Object?>[entry.key],
        limit: 1,
      );
      if (exists.isEmpty) {
        await db.insert('settings', <String, Object?>{
          'key': entry.key,
          'value': entry.value,
          'updated_at': now,
        });
      }
    }
  }
}
