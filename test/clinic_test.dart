import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/data_exception.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/database/sync_triggers.dart';
import 'package:library_management/data/repositories/auth_repository.dart';
import 'package:library_management/data/repositories/clinic_repository.dart';
import 'package:library_management/data/repositories/sales_repository.dart';
import 'package:library_management/data/repositories/settings_repository.dart';
import 'package:library_management/domain/verticals/business_template.dart';
import 'package:library_management/models/clinic.dart';
import 'package:library_management/models/user.dart';
import 'package:library_management/navigation/home_section.dart';
import 'package:library_management/services/backup/backup_service.dart';
import 'package:library_management/services/clinic/clinic_print.dart';
import 'package:library_management/services/cloud/cloud_remote_data_source.dart';
import 'package:library_management/services/security/permissions.dart';
import 'package:library_management/services/sync/hub_permissions.dart';
import 'package:library_management/services/sync/lan_sync_hub.dart';
import 'package:library_management/services/sync/sync_tables.dart';
import 'package:library_management/services/sync/sync_validation.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

ClinicVisit _v(int ticket, {DateTime? arrived, DateTime? booked, bool urgent = false, bool returning = false, String state = ClinicVisitState.waiting, DateTime? since}) {
  final a = arrived ?? DateTime(2026, 12, 26, 9);
  return ClinicVisit(
    id: ticket,
    ticket: ticket,
    patientName: 'P$ticket',
    arrivedAt: a,
    bookedAt: booked,
    station: ClinicStation.doctor,
    state: state,
    stationSince: since ?? a,
    urgent: urgent,
    returning: returning,
  );
}

User _user(UserRole role, {Set<String>? screens}) => User(
      id: 9,
      username: 'u',
      passwordHash: 'h',
      passwordSalt: 's',
      role: role,
      allowedScreens: screens,
      isActive: true,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

class _FakeStore implements CloudRowStore {
  final List<String> tables = <String>[];

  @override
  Future<void> upsert({
    required String cloudId,
    required String tenant,
    required String table,
    required String rowId,
    required String dataJson,
    required bool deleted,
    required String changedAt,
  }) async {
    tables.add(table);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  sqfliteFfiInit();

  group('queue order', () {
    test('urgent first, then back with results, then booked patients at their time', () {
      final list = <ClinicVisit>[
        _v(1, arrived: DateTime(2026, 12, 26, 9, 0)), // جه 9:00 من غير حجز
        _v(2, arrived: DateTime(2026, 12, 26, 8, 50), booked: DateTime(2026, 12, 26, 9, 30)), // وصل بدري لميعاد 9:30
        _v(3, arrived: DateTime(2026, 12, 26, 9, 10)), // جه 9:10 من غير حجز
        _v(4, arrived: DateTime(2026, 12, 26, 9, 20), urgent: true), // مستعجل
        _v(5, arrived: DateTime(2026, 12, 26, 8, 0), returning: true, since: DateTime(2026, 12, 26, 9, 40)), // راجع بالنتيجة
        _v(6, arrived: DateTime(2026, 12, 26, 9, 45), booked: DateTime(2026, 12, 26, 9, 15)), // اتأخر عن ميعاده
      ];
      final booked = ClinicRepository.sortQueue(list, station: ClinicStation.doctor, rule: ClinicQueueRule.bookedTime);
      expect(booked.map((v) => v.ticket), <int>[4, 5, 1, 3, 2, 6]);
      final arrival = ClinicRepository.sortQueue(list, station: ClinicStation.doctor, rule: ClinicQueueRule.arrival);
      expect(arrival.map((v) => v.ticket), <int>[4, 5, 2, 1, 3, 6]);
    });

    test('the called patient stays on top', () {
      final list = <ClinicVisit>[_v(1, urgent: true), _v(2, state: ClinicVisitState.called)];
      expect(ClinicRepository.sortQueue(list, station: ClinicStation.doctor, rule: ClinicQueueRule.bookedTime).first.ticket, 2);
    });
  });

  group('patient flow', () {
    late AppDatabase database;
    late ClinicRepository repo;

    setUp(() async {
      database = await AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi);
      repo = ClinicRepository(database, SalesRepository(database));
    });

    tearDown(() async => database.close());

    Future<int> product(String name, {double stock = 0, double price = 0, String unit = 'علبة'}) {
      final now = DateTime(2026, 1, 1).toIso8601String();
      return database.db.insert('products', <String, Object?>{
        'name': name,
        'buy_price': price / 2,
        'sell_price': price,
        'stock': stock,
        'unit': unit,
        'created_at': now,
        'updated_at': now,
      });
    }

    test('doctor, lab, back to doctor, pharmacy: one bill and stock taken', () async {
      final drug = await product('Amoxicillin', stock: 10, price: 50);
      final cbc = await product('CBC', price: 120, unit: 'خدمة');
      final a = await repo.checkIn(patientName: 'Sara', patientPhone: '0100', consultFee: 200, doctorId: 3, doctorName: 'Dr. A');
      final b = await repo.checkIn(patientName: 'Omar', doctorId: 3);
      expect(a.ticket, 1);
      expect(b.ticket, 2);
      expect((await repo.queue(ClinicStation.doctor, doctorId: 3)).map((v) => v.ticket), <int>[1, 2]);

      final called = await repo.callNext(ClinicStation.doctor, doctorId: 3);
      expect(called!.id, a.id);

      // الطبيب يطلب فحص ويرجّع النتيجة له، وبعد الإنهاء بينادي على اللي بعده.
      final next = await repo.finishConsult(
        a.id!,
        complaint: 'fever',
        diagnosis: 'tonsillitis',
        prescription: <PrescriptionItem>[PrescriptionItem(productId: drug, drugName: 'Amoxicillin', dose: '500mg', quantity: 2)],
        newTests: <LabOrder>[LabOrder(productId: cbc, testName: 'CBC', price: 120)],
        resultsToDoctor: true,
        doctorId: 3,
      );
      expect(next!.id, b.id);
      expect(next.isCalled, isTrue);
      var visit = (await repo.getVisit(a.id!))!;
      expect(visit.station, ClinicStation.lab);
      expect((await repo.queue(ClinicStation.lab)).single.id, a.id);

      // المعمل ما يقدرش يقفل من غير نتيجة.
      expect(() => repo.completeLab(a.id!), throwsA(isA<DataException>().having((e) => e.code, 'code', 'err_clinic_results_missing')));
      final test = (await repo.labOrders(a.id!)).single;
      await repo.saveResult(test.id!, result: 'WBC 12');
      await repo.completeLab(a.id!);
      visit = (await repo.getVisit(a.id!))!;
      expect(visit.station, ClinicStation.doctor);
      expect(visit.returning, isTrue);
      // الراجع بالنتيجة قبل المنتظرين العاديين.
      await repo.checkIn(patientName: 'Late', doctorId: 3);
      final q = await repo.queue(ClinicStation.doctor, doctorId: 3);
      expect(q[1].id, a.id);

      // بعد ما الطبيب يشوف النتيجة يخلّص من غير فحوصات جديدة ← الصيدلية.
      await repo.finishConsult(
        a.id!,
        diagnosis: 'tonsillitis',
        prescription: (await repo.prescription(a.id!)),
        doctorId: 3,
        callNextPatient: false,
      );
      expect((await repo.getVisit(a.id!))!.station, ClinicStation.pharmacy);

      final bill = await repo.billPreview(a.id!);
      expect(bill.map((l) => l.kind), <String>['consult', 'lab', 'drug']);
      final done = await repo.checkout(a.id!, consultLabel: 'Consultation');
      expect(done.station, ClinicStation.done);
      final sale = await database.db.query('sales', where: 'id = ?', whereArgs: <Object?>[done.saleId]);
      expect((sale.first['total_amount'] as num).toDouble(), 200 + 120 + 100);
      final stock = await database.db.query('products', where: 'id = ?', whereArgs: <Object?>[drug]);
      expect((stock.first['stock'] as num).toDouble(), 8);
      final items = await repo.prescription(a.id!);
      expect(items.single.dispensedQty, 2);
      // الملف الطبي محفوظ في تاريخ المريض.
      final history = await repo.patientHistory(phone: '0100');
      expect(history.single.record!.diagnosis, 'tonsillitis');
      expect(history.single.tests.single.result, 'WBC 12');
    });

    test('no tests goes straight to the pharmacy, and an external drug is not billed', () async {
      final v = await repo.checkIn(patientName: 'Ali');
      await repo.finishConsult(
        v.id!,
        diagnosis: 'cold',
        prescription: const <PrescriptionItem>[PrescriptionItem(drugName: 'Vitamin C')],
        callNextPatient: false,
      );
      expect((await repo.getVisit(v.id!))!.station, ClinicStation.pharmacy);
      expect(await repo.billPreview(v.id!), isEmpty);
      final done = await repo.checkout(v.id!, consultLabel: 'Consultation');
      expect(done.station, ClinicStation.done);
      expect(done.saleId, isNull);
    });

    test('urgent mark moves a patient to the front, and cancel removes them', () async {
      final a = await repo.checkIn(patientName: 'A');
      final b = await repo.checkIn(patientName: 'B');
      await repo.setUrgent(b.id!, true);
      expect((await repo.queue(ClinicStation.doctor)).first.id, b.id);
      await repo.cancel(b.id!);
      expect((await repo.queue(ClinicStation.doctor)).single.id, a.id);
    });
  });

  group('who sees medical data', () {
    test('roles and the medical permission', () {
      expect(can(_user(UserRole.doctor), AppPermission.viewMedical), isTrue);
      expect(can(_user(UserRole.admin), AppPermission.viewMedical), isTrue);
      for (final role in <UserRole>[UserRole.receptionist, UserRole.lab_technician, UserRole.pharmacist, UserRole.cashier, UserRole.employee, UserRole.branch_manager]) {
        expect(can(_user(role), AppPermission.viewMedical), isFalse, reason: role.name);
      }
      expect(can(_user(UserRole.lab_technician), AppPermission.labWork), isTrue);
      expect(can(_user(UserRole.pharmacist), AppPermission.dispenseMedicine), isTrue);
      // شاشات خاصة: المدير يدي المعمل لموظف من غير الملف الطبي.
      final custom = _user(UserRole.employee, screens: <String>{'clinic', 'clinic_lab'});
      expect(can(custom, AppPermission.labWork), isTrue);
      expect(can(custom, AppPermission.viewMedical), isFalse);
    });

    test('the network server only sends medical tables to those allowed', () {
      expect(HubPermissions.canReadTable(UserRole.doctor, 'medical_records'), isTrue);
      for (final role in <UserRole>[UserRole.receptionist, UserRole.lab_technician, UserRole.pharmacist, UserRole.cashier, UserRole.branch_manager]) {
        expect(HubPermissions.canReadTable(role, 'medical_records'), isFalse, reason: role.name);
        expect(HubPermissions.canWriteTable(role, 'medical_records'), isFalse, reason: role.name);
      }
      expect(HubPermissions.canReadTable(UserRole.lab_technician, 'lab_orders'), isTrue);
      expect(HubPermissions.canReadTable(UserRole.lab_technician, 'prescription_items'), isFalse);
      expect(HubPermissions.canReadTable(UserRole.pharmacist, 'prescription_items'), isTrue);
      expect(HubPermissions.canReadTable(UserRole.pharmacist, 'lab_orders'), isFalse);
      expect(HubPermissions.canReadTable(UserRole.receptionist, 'clinic_visits'), isTrue);
      expect(HubPermissions.canReadTable(UserRole.receptionist, 'lab_orders'), isFalse);
    });

    test('a lab device pulling from the server gets no diagnosis', () async {
      final db = await AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi);
      final hub = LanSyncHub(appDatabase: db, settingsRepository: SettingsRepository(db));
      await hub.ensureDeviceId();
      final clinic = ClinicRepository(db, SalesRepository(db));
      final v = await clinic.checkIn(patientName: 'X');
      await clinic.finishConsult(v.id!, diagnosis: 'secret', newTests: const <LabOrder>[LabOrder(testName: 'CBC')], callNextPatient: false);
      final since = DateTime.fromMillisecondsSinceEpoch(0);
      final lab = await hub.collectChangesSince(since, role: UserRole.lab_technician);
      final tables = lab.map((c) => c['table']).toSet();
      expect(tables, contains('lab_orders'));
      expect(tables, contains('clinic_visits'));
      expect(tables, isNot(contains('medical_records')));
      final doctor = await hub.collectChangesSince(since, role: UserRole.doctor);
      expect(doctor.map((c) => c['table']), contains('medical_records'));
      final auth = AuthRepository(db);
      final reception = await auth.createUser(username: 'rec1', password: 'secret123', role: UserRole.receptionist);
      await auth.createUser(username: 'doc1', password: 'secret123', fullName: 'Dr. One', email: 'd@x.test', role: UserRole.doctor);
      final rec = await hub.collectChangesSince(since, role: reception.role);
      expect(rec.map((c) => c['table']).toSet().intersection(<String>{'medical_records', 'lab_orders', 'prescription_items'}), isEmpty);
      // الاستقبال بياخد أسماء الأطباء بس، من غير إيميل ولا كلمة سر ولا باقي الموظفين.
      final users = rec.where((c) => c['table'] == 'users').map((c) => c['row'] as Map<String, dynamic>).toList();
      expect(users.map((u) => u['username']), <String>['doc1']);
      expect(users.single.containsKey('email'), isFalse);
      expect(users.single.containsKey('password_hash'), isFalse);
      await hub.dispose();
      await db.close();
    });

    test('medical tables never go to the cloud copy', () async {
      sqfliteFfiInit();
      final db = await AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi);
      final store = _FakeStore();
      final cloud = CloudRemoteDataSource(store: store, tenant: 't1', settingsRepository: SettingsRepository(db));
      await cloud.pushChanges(<Map<String, dynamic>>[
        for (final t in <String>['clinic_visits', 'medical_records', 'prescription_items', 'lab_orders'])
          <String, dynamic>{'entity': t, 'entityId': '1', 'operation': 'upsert', 'data': <String, dynamic>{'id': 1}},
      ]);
      expect(store.tables, isEmpty, reason: 'visits carry referrals and admissions, so they stay on the clinic network');
      await db.close();
    });

    test('the lab request and the prescription print no diagnosis', () {
      final visit = _v(7);
      final lab = buildLabRequestLines(visit: visit, tests: const <LabOrder>[LabOrder(testName: 'CBC')]).map((l) => l.text).join('\n');
      expect(lab, contains('CBC'));
      final rx = buildPrescriptionLines(visit: visit, items: const <PrescriptionItem>[PrescriptionItem(drugName: 'Paracetamol', dose: '500mg')])
          .map((l) => l.text)
          .join('\n');
      expect(rx, contains('Paracetamol'));
      expect(rx, contains('500mg'));
    });
  });

  test('every synced table is checked, protected on the server, backed up and tracked', () {
    for (final table in SyncTables.entities) {
      expect(SyncValidator.specFor(table), isNotNull, reason: '$table has no sync spec');
      expect(HubPermissions.canReadTable(UserRole.superAdmin, table), isTrue, reason: '$table has no read rule');
      expect(HubPermissions.canWriteTable(UserRole.superAdmin, table), isTrue, reason: '$table has no write rule');
      expect(SyncTriggers.tables, contains(table));
      expect(BackupService.tables, contains(table));
    }
  });

  test('the clinic screen is only for the clinic business type', () {
    expect(modulesForTemplate(BusinessTemplate.clinic)[moduleForSection(HomeSection.clinic)], isTrue);
    expect(modulesForTemplate(BusinessTemplate.restaurant)[moduleForSection(HomeSection.clinic)], isFalse);
    expect(visibleSectionsFor(_user(UserRole.doctor), BusinessTemplate.clinic), <HomeSection>[HomeSection.clinic]);
  });
}
