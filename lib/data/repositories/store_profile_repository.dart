import 'package:sqflite/sqflite.dart';

import '../../models/store_profile.dart';
import '../../utils/type_parsers.dart';
import '../database/app_database.dart';

/// قراءة وحفظ الملف التعريفي للمتجر في جدول settings مع مزامنة المفاتيح القديمة.
class StoreProfileRepository {
  StoreProfileRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  static const String storageKey = 'store_profile_v1';

  Database get _db => _appDatabase.db;

  Future<StoreProfile> load() async {
    final rows = await _db.query(
      'settings',
      columns: <String>['key', 'value'],
      where: 'key IN (?, ?, ?, ?, ?, ?)',
      whereArgs: <Object?>[
        storageKey,
        'app_name',
        'currency',
        'tax_rate',
        'default_salary',
        'receipt_header',
      ],
    );
    final values = <String, String>{
      for (final row in rows) (row['key'] as String): (row['value'] as String?) ?? '',
    };
    final raw = values[storageKey];
    if (raw != null && raw.trim().isNotEmpty) {
      return StoreProfile.decode(raw);
    }
    // ترحيل القيم القديمة المخزنة كمفاتيح منفصلة.
    const defaults = StoreProfile();
    return StoreProfile(
      name: values['app_name'] ?? defaults.name,
      currency: values['currency'] ?? defaults.currency,
      receiptHeader: values['receipt_header'] ?? defaults.receiptHeader,
      defaultSalary: double.tryParse(values['default_salary'] ?? '') ?? defaults.defaultSalary,
      defaultTaxRate: double.tryParse(values['tax_rate'] ?? '') ?? defaults.defaultTaxRate,
    ).normalized();
  }

  Future<StoreProfile> save(StoreProfile profile) async {
    final now = DateTime.now();
    final normalized = profile.normalized().copyWith(updatedAt: now);
    final timestamp = isoNow();
    final values = <String, String>{
      storageKey: normalized.encode(),
      'app_name': normalized.name,
      'currency': normalized.currency,
      'tax_rate': '${normalized.defaultTaxRate}',
      'default_salary': '${normalized.defaultSalary}',
      'receipt_header': normalized.receiptHeader,
      'receipt_footer': normalized.receiptFooter,
    };
    await _db.transaction((txn) async {
      for (final entry in values.entries) {
        await txn.insert(
          'settings',
          <String, Object?>{
            'key': entry.key,
            'value': entry.value,
            'updated_at': timestamp,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
    return normalized;
  }
}
