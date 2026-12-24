/// قواعد دمج تغييرات المزامنة المحلية (بدون شبكة، قابلة للاختبار).
///
/// قاعدة التعارض:
/// * آخر تعديل يفوز (last-write-wins) بمقارنة `updated_at`.
/// * عند تساوي الوقت (تعارض حقيقي) يفوز صاحب المركز: المركز يعتمد نسخته،
///   والعميل يعتمد نسخة المركز.
class LanSyncMerge {
  LanSyncMerge._();

  /// هل نطبّق التغيير القادم فوق الصف المحلي؟
  ///
  /// [preferIncomingOnTie] يكون true على العميل (نسخة المركز تفوز) و false
  /// على المركز (نسخته هي المرجع عند التعادل).
  static bool shouldApplyIncoming({
    DateTime? localUpdatedAt,
    required DateTime? incomingUpdatedAt,
    required bool preferIncomingOnTie,
  }) {
    if (incomingUpdatedAt == null) return false;
    if (localUpdatedAt == null) return true;
    if (incomingUpdatedAt.isAfter(localUpdatedAt)) return true;
    if (incomingUpdatedAt.isBefore(localUpdatedAt)) return false;
    return preferIncomingOnTie;
  }

  /// يقرأ الطابع الزمني من صف JSON نصي أو رقمي.
  static DateTime? updatedAtOf(Map<String, dynamic> row) {
    final raw = row['updated_at'];
    if (raw == null) return null;
    return DateTime.tryParse(raw.toString());
  }
}

/// حصيلة تطبيق تغييرات على قاعدة البيانات.
class LanSyncPushStats {
  int applied = 0;
  int skipped = 0;
  int conflicts = 0;
  int rejected = 0;

  /// أسباب الرفض مجمّعة (كود → عدد) لتشخيص المشاكل وإظهارها للمستخدم.
  final Map<String, int> rejectedReasons = <String, int>{};

  Map<String, dynamic> toJson() => <String, dynamic>{
        'applied': applied,
        'skipped': skipped,
        'conflicts': conflicts,
        'rejected': rejected,
        'rejectedReasons': rejectedReasons,
      };

  LanSyncPushStats merge(LanSyncPushStats other) {
    applied += other.applied;
    skipped += other.skipped;
    conflicts += other.conflicts;
    rejected += other.rejected;
    other.rejectedReasons.forEach((code, count) {
      rejectedReasons[code] = (rejectedReasons[code] ?? 0) + count;
    });
    return this;
  }
}
