import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/repositories/employee_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late AppDatabase database;
  late EmployeeRepository repository;

  setUp(() async {
    database = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    repository = EmployeeRepository(database);
  });

  tearDown(() async {
    await database.close();
  });

  test('employee KPI counts total and active employees', () async {
    expect(await repository.count(), 0);
    expect(await repository.countActive(), 0);

    final first = await repository.addEmployee(name: 'أحمد', position: 'كاشير');
    await repository.addEmployee(name: 'سارة', position: 'محاسبة');
    final third = await repository.addEmployee(name: 'محمود', position: 'ويتر');

    expect(await repository.count(), 3);
    expect(await repository.countActive(), 3);

    await repository.toggleActive(first.id!, false);
    expect(await repository.count(), 3);
    expect(await repository.countActive(), 2);

    await repository.softDelete(third.id!);
    expect(await repository.count(), 2);
    expect(await repository.countActive(), 1);
  });
}
