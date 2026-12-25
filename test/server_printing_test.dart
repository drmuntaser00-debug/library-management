import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/repositories/auth_repository.dart';
import 'package:library_management/data/repositories/settings_repository.dart';
import 'package:library_management/models/user.dart';
import 'package:library_management/services/printing/printer_service.dart';
import 'package:library_management/services/printing/receipt_layout.dart';
import 'package:library_management/services/sync/hub_client_mode.dart';
import 'package:library_management/services/sync/lan_sync_hub.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late AppDatabase db;
  late LanSyncHub hub;
  late int port;
  const token = 'pin123456';

  setUp(() async {
    db = await AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi);
    hub = LanSyncHub(appDatabase: db, settingsRepository: SettingsRepository(db));
    await hub.ensureDeviceId();
    final probe = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
    port = probe.port;
    await probe.close();
    expect(await hub.start(port: port, token: token), isTrue);
  });

  tearDown(() async {
    await hub.dispose();
    await db.close();
  });

  Future<String> staffToken(String username) async {
    await AuthRepository(db).createUser(
      username: username,
      password: 'secret123',
      role: UserRole.cashier,
    );
    final session = await HubClientAuth.login(
      hubUrl: 'http://127.0.0.1:$port',
      username: username,
      password: 'secret123',
      deviceId: 'dev-$username',
    );
    return session.token;
  }

  test('staff login carries the server subscription so the device can use it', () async {
    hub.licenseTokenProvider = () => 'signed.license';
    await AuthRepository(db).createUser(username: 'lic1', password: 'secret123', role: UserRole.cashier);
    final session = await HubClientAuth.login(
      hubUrl: 'http://127.0.0.1:$port',
      username: 'lic1',
      password: 'secret123',
      deviceId: 'dev-lic1',
    );
    expect(session.license, 'signed.license');
    hub.licenseTokenProvider = () => null;
  });

  test('receipt lines survive the trip to the server', () {
    const line = ReceiptLine('الإجمالي 50', bold: true, align: ReceiptAlign.end, barcode: false);
    final back = ReceiptLine.fromJson(line.toJson())!;
    expect(back.text, line.text);
    expect(back.bold, isTrue);
    expect(back.align, ReceiptAlign.end);
  });

  test('staff device prints receipts and raw commands on the server printer', () async {
    final received = <ReceiptLine>[];
    final raw = <int>[];
    hub.printHandler = (lines) async {
      received.addAll(lines);
      return null;
    };
    hub.rawPrintHandler = (bytes) async {
      raw.addAll(bytes);
      return null;
    };
    hub.printerPaperWidth = () async => 58;
    final session = await staffToken('printer1');
    final link = ServerPrinterLink(
      connection: () async => (hubUrl: 'http://127.0.0.1:$port', token: session),
    );
    final service = PrinterService(SettingsRepository(db), serverPrinter: link);
    expect(await service.paperWidthMm(), 58);
    final error = await service.printLines(const <ReceiptLine>[
      ReceiptLine('مكتبة النور', bold: true, align: ReceiptAlign.center),
      ReceiptLine('شكراً لزيارتكم'),
    ]);
    expect(error, isNull);
    expect(received.map((l) => l.text), <String>['مكتبة النور', 'شكراً لزيارتكم']);
    final config = await service.loadConfig();
    expect(config.isConfigured, isTrue);
    expect(await service.sendBytes(<int>[27, 112, 0], config), isNull);
    expect(raw, <int>[27, 112, 0]);
  });

  test('missing server printer gives a clear code', () async {
    final session = await staffToken('printer2');
    final link = ServerPrinterLink(
      connection: () async => (hubUrl: 'http://127.0.0.1:$port', token: session),
    );
    expect(await link.printLines(const <ReceiptLine>[ReceiptLine('x')]), 'NO_SERVER_PRINTER');
  });

  test('login returns the screens the manager chose', () async {
    final auth = AuthRepository(db);
    final cashier = await auth.createUser(
      username: 'cashier1',
      password: 'secret123',
      role: UserRole.cashier,
    );
    await auth.updateAllowedScreens(cashier.id!, <String>{'pos', 'clients'});
    final session = await HubClientAuth.login(
      hubUrl: 'http://127.0.0.1:$port',
      username: 'cashier1',
      password: 'secret123',
      deviceId: 'dev-1',
    );
    expect(session.allowedScreens?.toSet(), <String>{'pos', 'clients'});
    final plain = await auth.createUser(
      username: 'cashier2',
      password: 'secret123',
      role: UserRole.cashier,
    );
    expect(plain.allowedScreens, isNull);
    final second = await HubClientAuth.login(
      hubUrl: 'http://127.0.0.1:$port',
      username: 'cashier2',
      password: 'secret123',
      deviceId: 'dev-2',
    );
    expect(second.allowedScreens, isNull);
  });

  test('business type lives on the server and reaches every device', () async {
    final auth = AuthRepository(db);
    await auth.createUser(username: 'owner', password: 'secret123', role: UserRole.superAdmin);
    await auth.createUser(username: 'cashier9', password: 'secret123', role: UserRole.cashier);
    final service = HubClientService(appDatabase: db, settingsRepository: SettingsRepository(db));
    final owner = await service.login(
      hubUrl: 'http://127.0.0.1:$port',
      username: 'owner',
      password: 'secret123',
    );
    expect(owner.business, isEmpty);
    expect(await service.pushBusiness('salon'), isTrue);
    final staff = await HubClientAuth.login(
      hubUrl: 'http://127.0.0.1:$port',
      username: 'cashier9',
      password: 'secret123',
      deviceId: 'dev-9',
    );
    expect(staff.business, 'salon');
  });
}
