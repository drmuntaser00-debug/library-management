import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/repositories/attendance_repository.dart';
import 'package:library_management/services/attendance/checkin_qr.dart';
import 'package:library_management/services/study_cafe/study_cafe_rules.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  group('CheckinQrPayload', () {
    test('encodes and decodes the fixed door QR', () {
      final payload = CheckinQrPayload.encode('branch-1');
      expect(payload, 'LIBCHECKIN:v1:branch-1');
      expect(CheckinQrPayload.decodeSiteId(payload), 'branch-1');
      expect(CheckinQrPayload.isFixedCheckin(payload), isTrue);
    });

    test('rejects non check-in QR codes', () {
      expect(CheckinQrPayload.decodeSiteId('STUDY-MEMBER-5'), isNull);
      expect(CheckinQrPayload.decodeSiteId('LIBCHECKIN:v2:x'), isNull);
      expect(CheckinQrPayload.decodeSiteId('LIBCHECKIN:v1:'), isNull);
      expect(CheckinQrPayload.isFixedCheckin(null), isFalse);
    });

    test('old per-person member QR still parses', () {
      expect(studyMemberQrCode(12), 'STUDY-MEMBER-12');
      expect(parseStudyMemberQr('STUDY-MEMBER-12'), 12);
    });
  });

  group('attendance decision', () {
    final now = DateTime(2026, 12, 24, 9, 0);

    test('check in when no record or last was check-out/yesterday', () {
      expect(attendanceCheckinDecision(lastWasCheckIn: null, lastAt: null, now: now),
          AttendanceCheckinDecision.checkIn);
      expect(
          attendanceCheckinDecision(
              lastWasCheckIn: false, lastAt: now.subtract(const Duration(hours: 1)), now: now),
          AttendanceCheckinDecision.checkIn);
      expect(
          attendanceCheckinDecision(
              lastWasCheckIn: true, lastAt: now.subtract(const Duration(days: 1)), now: now),
          AttendanceCheckinDecision.checkIn);
    });

    test('already checked in today', () {
      expect(
          attendanceCheckinDecision(
              lastWasCheckIn: true, lastAt: now.subtract(const Duration(minutes: 30)), now: now),
          AttendanceCheckinDecision.alreadyCheckedIn);
    });
  });

  group('network guard and offline flag', () {
    test('same /24 subnet allowed, different subnet denied', () {
      expect(CheckinNetworkGuard.sameSubnet('192.168.1.20', '192.168.1.77'), isTrue);
      expect(CheckinNetworkGuard.sameSubnet('192.168.1.20', '192.168.2.77'), isFalse);
      expect(
          CheckinNetworkGuard.isOnVenueNetwork(
              hubUrl: 'http://192.168.1.20:8090', localIp: '192.168.1.44'),
          isTrue);
      expect(
          CheckinNetworkGuard.isOnVenueNetwork(
              hubUrl: 'http://192.168.1.20:8090', localIp: '10.0.0.9'),
          isFalse);
      expect(CheckinNetworkGuard.isOnVenueNetwork(hubUrl: null, localIp: ''), isTrue);
      expect(CheckinNetworkGuard.isOnVenueNetwork(hubUrl: '', localIp: '10.0.0.9'), isTrue);
    });

    test('offline shortly after check-in window', () {
      final checkIn = DateTime(2026, 12, 24, 9, 0);
      expect(
          isOfflineShortlyAfterCheckin(
              checkInAt: checkIn, leftAt: checkIn.add(const Duration(minutes: 2))),
          isTrue);
      expect(
          isOfflineShortlyAfterCheckin(
              checkInAt: checkIn, leftAt: checkIn.add(const Duration(minutes: 10))),
          isFalse);
      expect(
          isOfflineShortlyAfterCheckin(
              checkInAt: checkIn, leftAt: checkIn.subtract(const Duration(minutes: 1))),
          isFalse);
    });

    test('device binding key is stable per device', () {
      expect(memberDeviceBindingKey('abc'), memberDeviceBindingKey(' abc '));
      expect(memberDeviceBindingKey('abc'), isNot(memberDeviceBindingKey('xyz')));
    });
  });

  group('AttendanceRepository', () {
    late AppDatabase db;
    late AttendanceRepository repo;

    setUp(() async {
      db = await AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi);
      repo = AttendanceRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('stores device fingerprint fields and finds today by username', () async {
      final at = DateTime(2026, 12, 24, 8, 30);
      await repo.record(
        username: 'cashier1',
        userName: 'أحمد',
        type: 'check_in',
        method: 'qr',
        at: at,
        deviceId: 'dev-1',
        deviceName: 'كاشير',
        deviceModel: 'Pixel',
        ip: '192.168.1.44',
        siteId: 'main',
      );
      final rows = await repo.list();
      expect(rows.length, 1);
      expect(rows.first.deviceId, 'dev-1');
      expect(rows.first.deviceModel, 'Pixel');
      expect(rows.first.ip, '192.168.1.44');
      final last = await repo.lastTodayFor(username: 'cashier1', now: at);
      expect(last, isNotNull);
      expect(last!.isCheckIn, isTrue);
    });

    test('flags check-ins when device goes offline shortly after', () async {
      final now = DateTime.now();
      await repo.record(
        username: 'cashier1',
        userName: 'أحمد',
        type: 'check_in',
        method: 'qr',
        at: now.subtract(const Duration(seconds: 30)),
        deviceId: 'dev-1',
      );
      await repo.record(
        username: 'older',
        userName: 'قديم',
        type: 'check_in',
        method: 'qr',
        at: now.subtract(const Duration(minutes: 20)),
        deviceId: 'dev-1',
      );
      final flagged = await repo.flagOfflineAfterCheckin(deviceId: 'dev-1', leftAt: now);
      expect(flagged, 1);
      final rows = await repo.list();
      expect(rows.firstWhere((r) => r.userName == 'أحمد').flagged, isTrue);
      expect(rows.firstWhere((r) => r.userName == 'قديم').flagged, isFalse);
    });
  });
}
