import '../../models/models.dart';
import '../analytics/money_math.dart';

/// تجميد اشتراك: يمتد تاريخ الانتهاء بعدد أيام التجميد.
DateTime? freezeMembership(
  DateTime? endDate, {
  required int freezeDays,
}) {
  if (endDate == null || freezeDays <= 0) return endDate;
  return endDate.add(Duration(days: freezeDays));
}

/// رسوم التجديد المحسوبة بغرض التقسيم (30 يوماً) مع إمكانية تجميد لاحق.
double proRataPrice({
  required double monthlyPrice,
  required int days,
}) {
  if (monthlyPrice <= 0 || days <= 0) return 0;
  return round2(monthlyPrice / 30 * days);
}

/// حصة اشتراك باقية عند الإلغاء (تقدير بسيط حسب الأيام).
double refundableMembershipValue({
  required double price,
  required DateTime start,
  required DateTime end,
  required DateTime cancelAt,
}) {
  final totalDays = end.difference(start).inDays;
  if (totalDays <= 0) return 0;
  final usedDays = cancelAt.difference(start).inDays.clamp(0, totalDays);
  final remaining = totalDays - usedDays;
  if (remaining <= 0) return 0;
  return round2(price / totalDays * remaining);
}

/// حصة فترات (كلاسات) الرياضية: سعة وعدد محجوزات.
class ClassSlot {
  const ClassSlot({
    required this.id,
    required this.name,
    required this.capacity,
    required this.booked,
    required this.startsAt,
  });

  final int id;
  final String name;
  final int capacity;
  final int booked;
  final DateTime startsAt;

  int get available => capacity - booked < 0 ? 0 : capacity - booked;
  bool get isFull => available == 0;
}

bool bookClass(ClassSlot slot) => !slot.isFull;

/// تسجيل تمرين جلسة (للتدريب): الحجم = مجموعات × تكرار × وزن.
double sessionVolume({required int sets, required int reps, required double weight}) {
  if (sets <= 0 || reps <= 0 || weight <= 0) return 0;
  return round2(sets * reps * weight);
}

/// قائمة انتظار الطاولات: أفضل وقت مقدر حسب مدة الجلوس المتوسطة.
class WaitlistEntry {
  const WaitlistEntry({
    required this.id,
    required this.guests,
    required this.joinedAt,
  });

  final int id;
  final int guests;
  final DateTime joinedAt;
}

int estimateWaitMinutes(
  List<WaitlistEntry> queue, {
  required int tableSeatsAvailable,
  int averageTurnMinutes = 45,
}) {
  if (queue.isEmpty) return 0;
  var peopleAhead = 0;
  for (final entry in queue) {
    if (entry.guests <= tableSeatsAvailable) peopleAhead++;
  }
  if (peopleAhead <= 1) return 0;
  return averageTurnMinutes * (peopleAhead - 1);
}

/// حجز طاولة: تعارض إذا تقاطع الوقتان أو نفس الطاولة.
bool tableBookingConflicts({
  required DateTime aStart,
  required DateTime aEnd,
  required DateTime bStart,
  required DateTime bEnd,
}) =>
    aStart.isBefore(bEnd) && bStart.isBefore(aEnd);
