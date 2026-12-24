import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/repositories/store_profile_repository.dart';
import 'package:library_management/models/store_profile.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late AppDatabase database;
  late StoreProfileRepository repository;

  setUp(() async {
    database = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    repository = StoreProfileRepository(database);
  });

  tearDown(() async {
    await database.close();
  });

  test('profile encodes and decodes json', () {
    const profile = StoreProfile(
      name: 'متجر النور',
      phone: '01000000000',
      address: 'القاهرة',
      taxNumber: '123-456-789',
      currency: 'EGP',
      receiptHeader: 'أهلاً بكم',
      receiptFooter: 'شكراً لزيارتكم',
      cashRounding: 0.5,
      maxDiscountPercent: 20,
      weightUnit: 'g',
      fiscalYearStartMonth: 7,
      expenseCategories: <String>['إيجار', 'كهرباء'],
      defaultSalary: 3000,
      defaultTaxRate: 14,
    );
    final decoded = StoreProfile.decode(profile.encode());
    expect(decoded.name, 'متجر النور');
    expect(decoded.taxNumber, '123-456-789');
    expect(decoded.currency, 'EGP');
    expect(decoded.receiptHeader, 'أهلاً بكم');
    expect(decoded.cashRounding, 0.5);
    expect(decoded.maxDiscountPercent, 20);
    expect(decoded.weightUnit, 'g');
    expect(decoded.fiscalYearStartMonth, 7);
    expect(decoded.expenseCategories, <String>['إيجار', 'كهرباء']);
    expect(decoded.defaultSalary, 3000);
    expect(decoded.defaultTaxRate, 14);
  });

  test('normalizes out of range values', () {
    final profile = const StoreProfile(
      cashRounding: 0.3,
      maxDiscountPercent: 150,
      weightUnit: 'lb',
      fiscalYearStartMonth: 13,
      expenseCategories: <String>['إيجار', '  ', 'كهرباء'],
    ).normalized();
    expect(profile.cashRounding, 0);
    expect(profile.maxDiscountPercent, 100);
    expect(profile.weightUnit, 'kg');
    expect(profile.fiscalYearStartMonth, 12);
    expect(profile.expenseCategories, <String>['إيجار', 'كهرباء']);
  });

  test('bad json falls back to defaults', () {
    final profile = StoreProfile.decode('not json');
    expect(profile.currency, 'جنيه');
    expect(profile.weightUnit, 'kg');
    expect(profile.expenseCategories, isNotEmpty);
    expect(StoreProfile.decode(null).name, '');
  });

  test('saves, loads and mirrors legacy settings keys', () async {
    final saved = await repository.save(
      const StoreProfile(
        name: 'متجر النور',
        currency: 'EGP',
        taxNumber: '123-456',
        receiptHeader: 'أهلاً',
        receiptFooter: 'شكراً',
        cashRounding: 0.5,
        maxDiscountPercent: -5,
        weightUnit: 'lb',
        fiscalYearStartMonth: 13,
        expenseCategories: <String>['إيجار', ' ', 'كهرباء'],
        defaultSalary: 2500,
        defaultTaxRate: 14,
      ),
    );
    expect(saved.maxDiscountPercent, 0);
    expect(saved.weightUnit, 'kg');
    expect(saved.fiscalYearStartMonth, 12);
    expect(saved.expenseCategories, <String>['إيجار', 'كهرباء']);
    expect(saved.updatedAt, isNotNull);

    final loaded = await repository.load();
    expect(loaded.name, 'متجر النور');
    expect(loaded.currency, 'EGP');
    expect(loaded.taxNumber, '123-456');
    expect(loaded.receiptHeader, 'أهلاً');
    expect(loaded.receiptFooter, 'شكراً');
    expect(loaded.cashRounding, 0.5);
    expect(loaded.defaultSalary, 2500);
    expect(loaded.defaultTaxRate, 14);

    final rows = await database.db.query(
      'settings',
      columns: <String>['key', 'value'],
      where: 'key IN (?, ?, ?, ?)',
      whereArgs: <Object?>['app_name', 'currency', 'tax_rate', 'default_salary'],
    );
    final values = <String, String>{
      for (final row in rows) (row['key'] as String): (row['value'] as String?) ?? '',
    };
    expect(values['app_name'], 'متجر النور');
    expect(values['currency'], 'EGP');
    expect(values['tax_rate'], '14.0');
    expect(values['default_salary'], '2500.0');
  });

  test('loads legacy keys when no profile is saved yet', () async {
    await database.db.insert(
      'settings',
      <String, Object?>{
        'key': 'app_name',
        'value': 'مكتبة قديمة',
        'updated_at': '2026-01-01T00:00:00.000',
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await database.db.insert(
      'settings',
      <String, Object?>{
        'key': 'tax_rate',
        'value': '12',
        'updated_at': '2026-01-01T00:00:00.000',
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    final legacy = await repository.load();
    expect(legacy.name, 'مكتبة قديمة');
    expect(legacy.defaultTaxRate, 12);
  });
}
