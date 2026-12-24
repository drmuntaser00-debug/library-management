import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/repositories/study_cafe_repository.dart';
import 'package:library_management/data/repositories/subscriber_repository.dart';
import 'package:library_management/models/study_cafe_models.dart';
import 'package:library_management/services/study_cafe/study_cafe_rules.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  group('قواعد مكتبة المذاكرة (دوال نقية)', () {
    test('تحليل كود QR للعضوية', () {
      expect(studyMemberQrCode(42), 'STUDY-MEMBER-42');
      expect(parseStudyMemberQr('STUDY-MEMBER-42'), 42);
      expect(parseStudyMemberQr('  STUDY-MEMBER-7 '), 7);
      expect(parseStudyMemberQr('17'), 17);
      expect(parseStudyMemberQr('hello'), isNull);
      expect(parseStudyMemberQr('STUDY-MEMBER-x'), isNull);
      expect(parseStudyMemberQr('0'), isNull);
    });

    test('الفاتورة: بالساعة حتى ساعتين، وتتحول لليومي بعد الحد', () {
      final oneHour = calculateVisitBilling(
        durationMinutes: 60,
        hourlyRate: 20,
        dailyRate: 60,
      );
      expect(oneHour.convertedToDaily, isFalse);
      expect(oneHour.hours, 1);
      expect(oneHour.amount, 20);
      expect(oneHour.billingType, 'hourly');

      final partial = calculateVisitBilling(
        durationMinutes: 61,
        hourlyRate: 20,
        dailyRate: 60,
      );
      expect(partial.hours, 2);
      expect(partial.amount, 40);

      // 120 دقيقة بالضبط ما زالت بالساعة (التحويل بعد تجاوز الحد).
      final twoHours = calculateVisitBilling(
        durationMinutes: 120,
        hourlyRate: 20,
        dailyRate: 60,
      );
      expect(twoHours.convertedToDaily, isFalse);
      expect(twoHours.amount, 40);

      final over = calculateVisitBilling(
        durationMinutes: 121,
        hourlyRate: 20,
        dailyRate: 60,
      );
      expect(over.convertedToDaily, isTrue);
      expect(over.amount, 60);
      expect(over.billingType, 'daily');

      final zero = calculateVisitBilling(
        durationMinutes: 0,
        dailyRate: 60,
        hourlyRate: 20,
      );
      expect(zero.hours, 1);
      expect(zero.amount, 20);
    });

    test('التاب المفتوح يمنع الخروج فقط لو عليه مبلغ', () {
      expect(isTabBlockingExit(0), isFalse);
      expect(isTabBlockingExit(0.00001), isFalse);
      expect(isTabBlockingExit(15.5), isTrue);
    });

    test('عدّاد الاشتراك ووقت الجلسة', () {
      final now = DateTime(2026, 12, 24, 12);
      expect(membershipCountdownLabel(null, now), isNotEmpty);
      expect(
        membershipCountdownLabel(now.subtract(const Duration(minutes: 1)), now),
        isNotEmpty,
      );
      expect(
        membershipCountdownLabel(now.add(const Duration(days: 2, hours: 3)), now),
        contains('2'),
      );
      expect(
        visitElapsedLabel(now.subtract(const Duration(hours: 1, minutes: 2, seconds: 3)), now),
        '01:02:03',
      );
    });
  });

  group('مستودع مكتبة المذاكرة (SQLite في الذاكرة)', () {
    late AppDatabase database;
    late StudyCafeRepository repo;
    late SubscriberRepository subscriberRepository;

    setUp(() async {
      database = await AppDatabase.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      );
      repo = StudyCafeRepository(database);
      subscriberRepository = SubscriberRepository(database);
    });

    tearDown(() async {
      await database.close();
    });

    test('إنشاء الكراسي وقراءتها وحذفها', () async {
      final seat = await repo.createSeat(code: 'A1', name: 'شباك');
      expect(seat.id, isNotNull);
      expect(seat.displayName, 'A1 - شباك');
      var seats = await repo.listSeats();
      expect(seats.length, 1);
      expect(seats.first.code, 'A1');

      await repo.deleteSeat(seat.id!);
      seats = await repo.listSeats();
      expect(seats, isEmpty);
    });

    test('تسجيل الدخول والخروج يحسب الفاتورة بالساعة', () async {
      final member = await subscriberRepository.createSubscriber(name: 'عضو تجربة');
      final seat = await repo.createSeat(code: 'B2');
      final t0 = DateTime(2026, 12, 24, 10);
      final visit = await repo.checkIn(
        memberId: member.id!,
        seatId: seat.id,
        at: t0,
      );
      expect(visit.status, 'open');
      expect(visit.seatId, seat.id);

      final closed = await repo.checkOut(
        visitId: visit.id!,
        at: t0.add(const Duration(minutes: 90)),
      );
      expect(closed.status, 'closed');
      expect(closed.billingType, 'hourly');
      expect(closed.amount, 40);

      final seats = await repo.listSeats();
      expect(seats.first.status, 'free');
      expect(seats.first.currentMemberId, isNull);
    });

    test('تجاوز الحد يتحول لليومي ويضاف الفرق على حساب العضو', () async {
      final member = await subscriberRepository.createSubscriber(name: 'عضو يومي');
      final t0 = DateTime(2026, 12, 24, 10);
      final visit = await repo.checkIn(memberId: member.id!, at: t0);
      final closed = await repo.checkOut(
        visitId: visit.id!,
        at: t0.add(const Duration(minutes: 130)),
      );
      expect(closed.billingType, 'daily');
      expect(closed.amount, 60);
      expect(closed.chargedToAccount, isTrue);
      final updatedMember = await subscriberRepository.getById(member.id!);
      expect(updatedMember!.debts, 60);
    });

    test('التاب المفتوح يمنع الخروج وتسويته تسمح به', () async {
      final member = await subscriberRepository.createSubscriber(name: 'عضو تاب');
      final t0 = DateTime(2026, 12, 24, 10);
      final visit = await repo.checkIn(memberId: member.id!, at: t0);
      await repo.addTabItem(
        memberId: member.id!,
        productName: 'قهوة',
        unitPrice: 30,
        quantity: 1,
        visitId: visit.id,
      );
      final tab = await repo.getOpenTab(member.id!);
      expect(tab, isNotNull);
      expect(tab!.total, 30);

      await expectLater(
        repo.checkOut(visitId: visit.id!, at: t0.add(const Duration(hours: 1))),
        throwsA(isA<StudyOpenTabException>()),
      );

      await repo.settleTab(tabId: tab.id!, paymentMethod: 'cash');
      final closed = await repo.checkOut(
        visitId: visit.id!,
        at: t0.add(const Duration(hours: 1)),
      );
      expect(closed.status, 'closed');
      expect(closed.amount, 20);
    });

    test('حفظ الأسعار والإحصائيات', () async {
      await repo.saveRates(
        const StudyRates(
          hourlyRate: 25,
          dailyRate: 70,
          monthlyRate: 450,
          dailyThresholdMinutes: 150,
        ),
      );
      final rates = await repo.loadRates();
      expect(rates.hourlyRate, 25);
      expect(rates.dailyRate, 70);
      expect(rates.monthlyRate, 450);
      expect(rates.dailyThresholdMinutes, 150);

      final member = await subscriberRepository.createSubscriber(name: 'عضو تقرير');
      final t0 = DateTime(2026, 12, 24, 10);
      final visit = await repo.checkIn(memberId: member.id!, at: t0);
      await repo.checkOut(visitId: visit.id!, at: t0.add(const Duration(minutes: 60)));
      final stats = await repo.loadStats(now: DateTime(2026, 12, 24, 15));
      expect(stats.totalVisits, 1);
      expect(stats.averageStayMinutes, 60);
      expect(stats.convertedVisits, 0);
    });
  });
}
