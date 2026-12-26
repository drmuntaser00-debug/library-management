import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/repositories/auth_repository.dart';
import 'package:library_management/data/repositories/clinic_repository.dart';
import 'package:library_management/data/repositories/product_repository.dart';
import 'package:library_management/data/repositories/sales_repository.dart';
import 'package:library_management/data/repositories/settings_repository.dart';
import 'package:library_management/models/clinic.dart';
import 'package:library_management/models/sale.dart';
import 'package:library_management/models/user.dart';
import 'package:library_management/screens/server/server_offline_tabs.dart';
import 'package:library_management/services/cloud/online_services.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// بيقفل أي اتصال بالنت: لو أي خطوة حاولت تتصل، الاختبار يفشل.
final class _NoNetwork extends IOOverrides {
  int attempts = 0;

  @override
  Future<Socket> socketConnect(dynamic host, int port, {dynamic sourceAddress, int sourcePort = 0, Duration? timeout}) {
    attempts++;
    throw const SocketException('offline (test)');
  }
}

void main() {
  sqfliteFfiInit();

  group('offline first', () {
    late AppDatabase database;

    setUp(() async {
      database = await AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi);
    });

    tearDown(() async => database.close());

    test('sign-up, sign-in, a sale and a clinic visit need no internet', () async {
      final net = _NoNetwork();
      await IOOverrides.runWithIOOverrides(() async {
        final auth = AuthRepository(database);
        await auth.createUser(username: 'manager', password: 'secret1', role: UserRole.superAdmin);
        final user = await auth.authenticate('manager', 'secret1');
        expect(user, isNotNull);

        final product = await ProductRepository(database).create(name: 'Tea', sellPrice: 10, stock: 5, unit: SaleItemDraft.pieceUnit);
        final sale = await SalesRepository(database).createSale(
          items: <SaleItemDraft>[SaleItemDraft(productId: product.id!, productName: 'Tea', quantity: 2, unitPrice: 10)],
          paidAmount: 20,
        );
        expect(sale.totalAmount, 20);

        final clinic = ClinicRepository(database, SalesRepository(database));
        final visit = await clinic.checkIn(patientName: 'Sara', doctorId: user!.id!, doctorName: 'Dr');
        await clinic.finishConsult(visit.id!, diagnosis: 'Cold', callNextPatient: false);
        expect((await clinic.getVisit(visit.id!))!.station, ClinicStation.pharmacy);
      }, net);
      expect(net.attempts, 0, reason: 'no step may reach the internet');
    });

    test('online backup and branch sync are off until the manager turns them on', () async {
      final settings = SettingsRepository(database);
      expect(await OnlineServices.cloudSyncOn(settings), isFalse);
      await OnlineServices.setCloudSync(settings, true);
      expect(await OnlineServices.cloudSyncOn(settings), isTrue);
    });
  });

  test('connection type from the network interface name', () {
    expect(connectionKindOf('eth0'), 'cable');
    expect(connectionKindOf('enp3s0'), 'cable');
    expect(connectionKindOf('Ethernet'), 'cable');
    expect(connectionKindOf('wlan0'), 'wifi');
    expect(connectionKindOf('Wi-Fi'), 'wifi');
    expect(connectionKindOf('rndis0'), 'usb');
    expect(connectionKindOf('usb0'), 'usb');
  });
}
