import '../../models/study_cafe_models.dart';
import '../../l10n/ui_strings.dart';

/// قواعد عمل مكتبة المذاكرة (دوال نقية قابلة للاختبار بدون واجهة أو قاعدة بيانات).

const String studyMemberQrPrefix = 'STUDY-MEMBER-';

/// كود QR الخاص بالمشترك (يُطبع أو يعرض في شاشة المشترك).
String studyMemberQrCode(int memberId) => '$studyMemberQrPrefix$memberId';

/// يستخرج رقم المشترك من نص الـ QR، أو null إن لم يكن كود عضوية.
int? parseStudyMemberQr(String raw) {
  final text = raw.trim();
  if (text.startsWith(studyMemberQrPrefix)) {
    return int.tryParse(text.substring(studyMemberQrPrefix.length));
  }
  final direct = int.tryParse(text);
  if (direct != null && direct > 0) return direct;
  return null;
}

/// يحسب تكلفة الزيارة: بالساعة (تقريب لأعلى ساعة) وإن تجاوزت الحد تتحول لاشتراك يومي.
StudyBillingResult calculateVisitBilling({
  required int durationMinutes,
  required double hourlyRate,
  required double dailyRate,
  int dailyThresholdMinutes = 120,
}) {
  final minutes = durationMinutes < 0 ? 0 : durationMinutes;
  final threshold = dailyThresholdMinutes <= 0 ? 120 : dailyThresholdMinutes;
  if (minutes > threshold) {
    return StudyBillingResult(
      durationMinutes: minutes,
      hours: (minutes / 60).ceil(),
      amount: _round2(dailyRate),
      convertedToDaily: true,
      billingType: 'daily',
    );
  }
  final hours = minutes <= 0 ? 1 : (minutes / 60).ceil();
  return StudyBillingResult(
    durationMinutes: minutes,
    hours: hours,
    amount: _round2(hourlyRate * hours),
    convertedToDaily: false,
    billingType: 'hourly',
  );
}

double _round2(double value) => (value * 100).roundToDouble() / 100;

/// هل يمنع التاب المفتوح الخروج؟ (يحتاج تسوية أو تحويل على الحساب).
bool isTabBlockingExit(double openTabTotal) => openTabTotal > 0.0001;

/// نص المدة المتبقية لاشتراك (عدّ تنازلي) أو "منتهي".
String membershipCountdownLabel(DateTime? endDate, DateTime now) {
  if (endDate == null) return tr('sc_no_sub');
  final diff = endDate.difference(now);
  if (diff.isNegative) return tr('sc_expired');
  final days = diff.inDays;
  final hours = diff.inHours % 24;
  final minutes = diff.inMinutes % 60;
  if (days > 0) return tr('sc_days_hours', <String, Object>{'d': days, 'h': hours.toString().padLeft(2, '0')});
  return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}';
}

/// عدّاد وقت الجلسة (مدة الجلوس الحالية).
String visitElapsedLabel(DateTime checkInAt, DateTime now) {
  final diff = now.difference(checkInAt);
  final safe = diff.isNegative ? Duration.zero : diff;
  final hours = safe.inHours;
  final minutes = safe.inMinutes % 60;
  final seconds = safe.inSeconds % 60;
  return '${hours.toString().padLeft(2, '0')}:'
      '${minutes.toString().padLeft(2, '0')}:'
      '${seconds.toString().padLeft(2, '0')}';
}

/// فئة السعر للبوفيه حسب التصنيف (للكيوسك والمنيو).
String topItemLabel(Iterable<MapEntry<String, double>> items, {int limit = 5}) {
  final sorted = items.toList()..sort((a, b) => b.value.compareTo(a.value));
  final top = sorted.take(limit).toList();
  return top.map((e) => '${e.key}: ${e.value.toStringAsFixed(0)}').join(' • ');
}
