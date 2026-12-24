import 'dart:convert';

/// أنواع التذكيرات التي يولّدها التطبيق تلقائياً من بياناته المحلية.
enum ReminderType {
  debts,
  installments,
  cheques,
  batches,
  stock,
  backup,
  subscription,
  licenses,
  memberships,
  shifts,
  custom,
  orders,
}

/// وجهة الانتقال عند الضغط على التذكير.
enum ReminderTarget {
  debts,
  cheques,
  inventory,
  backup,
  subscription,
  licenses,
  clients,
  shifts,
  kitchen,
  reminders,
}

/// نمط تكرار التذكير المخصص.
enum ReminderRepeat { none, daily, weekly, monthly }

/// طريقة حساب وقت الإشعار قبل الاستحقاق.
enum ReminderLeadMode { dayBefore, sameDay, hoursBefore }

/// إعداد التقديم: قبل يوم، في نفس اليوم، أو عدد ساعات قبل الموعد.
class ReminderLead {
  const ReminderLead({this.mode = ReminderLeadMode.dayBefore, this.hours = 2});

  final ReminderLeadMode mode;
  final int hours;

  /// المدة التي يُقدَّم بها الإشعار عن تاريخ الاستحقاق.
  Duration get offset {
    switch (mode) {
      case ReminderLeadMode.dayBefore:
        return const Duration(days: 1);
      case ReminderLeadMode.sameDay:
        return Duration.zero;
      case ReminderLeadMode.hoursBefore:
        return Duration(hours: hours <= 0 ? 1 : hours);
    }
  }

  Map<String, Object> toJson() => <String, Object>{
        'mode': mode.name,
        'hours': hours,
      };

  factory ReminderLead.fromJson(Map<String, dynamic> json) {
    final rawMode = json['mode'];
    var mode = ReminderLeadMode.dayBefore;
    for (final value in ReminderLeadMode.values) {
      if (value.name == rawMode) mode = value;
    }
    final rawHours = json['hours'];
    final hours = rawHours is num ? rawHours.toInt() : int.tryParse('$rawHours') ?? 2;
    return ReminderLead(mode: mode, hours: hours);
  }
}

/// إعدادات مركز التذكيرات التي يحفظها المستخدم على الجهاز.
class ReminderSettings {
  const ReminderSettings({
    this.systemNotifications = true,
    this.enabled = const <ReminderType, bool>{},
    this.quietHoursEnabled = true,
    this.quietStartMinute = 22 * 60,
    this.quietEndMinute = 8 * 60,
    this.lead = const ReminderLead(),
    this.dailyCheckEnabled = true,
    this.dailyCheckMinute = 9 * 60,
    this.horizonDays = 7,
  });

  /// هل تُرسل إشعارات النظام (أندرويد/آيفون) للمستخدم.
  final bool systemNotifications;

  /// حالة كل نوع؛ النوع غير المذكور مفعّل افتراضياً.
  final Map<ReminderType, bool> enabled;

  final bool quietHoursEnabled;

  /// بداية ونهاية ساعات الهدوء بالدقائق من منتصف الليل (0..1439).
  final int quietStartMinute;
  final int quietEndMinute;
  final ReminderLead lead;
  final bool dailyCheckEnabled;
  final int dailyCheckMinute;
  final int horizonDays;

  bool isTypeEnabled(ReminderType type) => enabled[type] ?? true;

  ReminderSettings copyWith({
    bool? systemNotifications,
    Map<ReminderType, bool>? enabled,
    bool? quietHoursEnabled,
    int? quietStartMinute,
    int? quietEndMinute,
    ReminderLead? lead,
    bool? dailyCheckEnabled,
    int? dailyCheckMinute,
    int? horizonDays,
  }) {
    return ReminderSettings(
      systemNotifications: systemNotifications ?? this.systemNotifications,
      enabled: enabled ?? this.enabled,
      quietHoursEnabled: quietHoursEnabled ?? this.quietHoursEnabled,
      quietStartMinute: quietStartMinute ?? this.quietStartMinute,
      quietEndMinute: quietEndMinute ?? this.quietEndMinute,
      lead: lead ?? this.lead,
      dailyCheckEnabled: dailyCheckEnabled ?? this.dailyCheckEnabled,
      dailyCheckMinute: dailyCheckMinute ?? this.dailyCheckMinute,
      horizonDays: horizonDays ?? this.horizonDays,
    );
  }

  /// نسخة معدّلة بتفعيل/تعطيل نوع واحد.
  ReminderSettings withTypeEnabled(ReminderType type, bool value) {
    final next = Map<ReminderType, bool>.from(enabled);
    next[type] = value;
    return copyWith(enabled: next);
  }

  Map<String, Object> toJson() => <String, Object>{
        'system_notifications': systemNotifications,
        'enabled': <String, bool>{
          for (final entry in enabled.entries) entry.key.name: entry.value,
        },
        'quiet_hours_enabled': quietHoursEnabled,
        'quiet_start': quietStartMinute,
        'quiet_end': quietEndMinute,
        'lead': lead.toJson(),
        'daily_check_enabled': dailyCheckEnabled,
        'daily_check_minute': dailyCheckMinute,
        'horizon_days': horizonDays,
      };

  String encode() => jsonEncode(toJson());

  /// يقرأ الإعدادات المحفوظة، وأي خطأ أو غياب يرجع الإعدادات الافتراضية.
  factory ReminderSettings.decode(String? raw) {
    const defaults = ReminderSettings();
    if (raw == null || raw.trim().isEmpty) return defaults;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return defaults;
      final map = <String, dynamic>{
        for (final entry in decoded.entries) '${entry.key}': entry.value,
      };
      final enabled = <ReminderType, bool>{};
      final rawEnabled = map['enabled'];
      if (rawEnabled is Map) {
        for (final type in ReminderType.values) {
          final value = rawEnabled[type.name];
          if (value is bool) enabled[type] = value;
        }
      }
      final rawLead = map['lead'];
      final lead = rawLead is Map
          ? ReminderLead.fromJson(<String, dynamic>{
              for (final entry in rawLead.entries) '${entry.key}': entry.value,
            })
          : defaults.lead;
      return ReminderSettings(
        systemNotifications: _bool(map['system_notifications'], defaults.systemNotifications),
        enabled: enabled,
        quietHoursEnabled: _bool(map['quiet_hours_enabled'], defaults.quietHoursEnabled),
        quietStartMinute: _minute(map['quiet_start'], defaults.quietStartMinute),
        quietEndMinute: _minute(map['quiet_end'], defaults.quietEndMinute),
        lead: lead,
        dailyCheckEnabled: _bool(map['daily_check_enabled'], defaults.dailyCheckEnabled),
        dailyCheckMinute: _minute(map['daily_check_minute'], defaults.dailyCheckMinute),
        horizonDays: _int(map['horizon_days'], defaults.horizonDays),
      );
    } catch (_) {
      return defaults;
    }
  }

  static bool _bool(dynamic value, bool fallback) => value is bool ? value : fallback;

  static int _int(dynamic value, int fallback) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? fallback;
    return fallback;
  }

  static int _minute(dynamic value, int fallback) {
    final parsed = _int(value, fallback);
    if (parsed < 0 || parsed >= 24 * 60) return fallback;
    return parsed;
  }
}

/// مصدر تذكير محسوب من بيانات قاعدة البيانات قبل جدولته.
class ReminderSourceItem {
  const ReminderSourceItem({
    required this.type,
    required this.key,
    required this.titleKey,
    required this.bodyKey,
    this.args = const <String, Object>{},
    required this.dueAt,
    this.target = ReminderTarget.reminders,
    this.useLead = true,
    this.recurring = false,
    this.leadMinutes,
    this.important = false,
  });

  final ReminderType type;

  /// معرّف ثابت للتذكير (مثل cheque:12) يُستخدم لمنع التكرار في السجل.
  final String key;
  final String titleKey;
  final String bodyKey;
  final Map<String, Object> args;

  /// وقت الاستحقاق (عادة تاريخ اليوم + وقت الفحص اليومي).
  final DateTime dueAt;
  final ReminderTarget target;

  /// هل يُطبَّق إعداد التقديم (قبل يوم/ساعات) على هذا التذكير.
  final bool useLead;

  /// إن فات وقته يتكرر تلقائياً في الفحص اليومي القادم (تنبيهات بلا تاريخ).
  final bool recurring;

  /// تقديم خاص بالدقائق يتجاوز إعداد التقديم العام (مثل وردية قبل 30 دقيقة).
  final int? leadMinutes;
  final bool important;
}

/// تذكير مجدول (أو فات وقته) جاهز للعرض والإشعار.
class ReminderEntry {
  const ReminderEntry({
    required this.type,
    required this.key,
    required this.titleKey,
    required this.bodyKey,
    this.args = const <String, Object>{},
    this.customTitle,
    this.customBody,
    required this.fireAt,
    required this.target,
    this.important = false,
  });

  final ReminderType type;

  /// مفتاح المصدر (cheque:12) أو التذكير المخصص (custom:3).
  final String key;
  final String titleKey;
  final String bodyKey;
  final Map<String, Object> args;

  /// عنوان ونص حرّان للتذكيرات المخصصة (تجاوزا مفاتيح الترجمة).
  final String? customTitle;
  final String? customBody;
  final DateTime fireAt;
  final ReminderTarget target;
  final bool important;

  String get historyKey => '$key|${fireAt.toIso8601String()}';
}

/// نتيجة التخطيط: ما سيُجدول قادماً وما فات وقته (يُسجَّل في السجل).
class ReminderPlan {
  const ReminderPlan({required this.upcoming, required this.past});

  final List<ReminderEntry> upcoming;
  final List<ReminderEntry> past;
}
