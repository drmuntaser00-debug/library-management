import 'dart:ui' show Locale;

import 'package:shared_preferences/shared_preferences.dart';

import '../../data/database/app_database.dart';
import '../../data/repositories/reminder_repository.dart';
import '../../domain/verticals/business_template.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/reminder_strings.dart';
import '../notifications/local_notification_service.dart';
import 'reminder_models.dart';
import 'reminder_planner.dart';
import 'reminder_settings_store.dart';
import 'reminder_sources.dart';

/// يخطط التذكيرات من بيانات التطبيق ثم يسجلها في السجل ويجدول إشعارات النظام.
class ReminderScheduler {
  ReminderScheduler(this._database);

  final AppDatabase _database;

  /// مفاتيح إشعارات النظام المجدولة حالياً (لإلغائها قبل إعادة الجدولة).
  static const String scheduledIdsKey = 'reminder_scheduled_ids_v1';
  static const int _firstScheduledId = 2000;
  static const int _lastScheduledId = 2899;

  /// يبني خطة التذكيرات الحالية دون أي تعديل على النظام.
  Future<ReminderPlan> plan({DateTime? now}) async {
    final at = now ?? DateTime.now();
    final settings = await ReminderSettingsStore.instance.load();
    final repository = ReminderRepository(_database);
    final sources = await ReminderSources(_database).load(
      now: at,
      baseMinute: settings.dailyCheckMinute,
      tracksExpiry: await _tracksExpiry(),
    );
    final custom = await repository.listCustomReminders();
    return planReminders(
      items: sources,
      custom: custom,
      settings: settings,
      now: at,
    );
  }

  /// يسجل ما فات وقته في السجل ويعيد جدولة إشعارات النظام القادمة.
  /// يرجع عدد الإشعارات المجدولة فعلياً.
  Future<int> reschedule({DateTime? now}) async {
    final at = now ?? DateTime.now();
    final settings = await ReminderSettingsStore.instance.load();
    final repository = ReminderRepository(_database);
    final strings = await _strings();
    final currentPlan = await plan(now: at);

    // 1) سجل التذكيرات التي فات وقتها (مرة واحدة لكل مصدر وموعد)
    for (final entry in currentPlan.past) {
      await repository.recordHistory(
        sourceKey: entry.key,
        kind: entry.type.name,
        title: _title(entry, strings),
        body: _body(entry, strings),
        target: entry.target.name,
        scheduledAt: entry.fireAt,
      );
    }
    await repository.pruneHistory();

    // 2) ألغ الإشعارات المجدولة سابقاً
    final prefs = await SharedPreferences.getInstance();
    final previous = prefs.getStringList(scheduledIdsKey) ?? const <String>[];
    for (final raw in previous) {
      final id = int.tryParse(raw);
      if (id != null) await LocalNotificationService.instance.cancel(id);
    }

    // 3) جدول الإشعارات القادمة إن كانت إشعارات النظام مفعّلة
    final scheduled = <String>[];
    if (settings.systemNotifications) {
      var nextId = _firstScheduledId;
      for (final entry in currentPlan.upcoming) {
        if (nextId > _lastScheduledId) break;
        final ok = await LocalNotificationService.instance.schedule(
          id: nextId,
          title: _title(entry, strings),
          body: _body(entry, strings),
          fireAt: entry.fireAt,
          payload: entry.target.name,
          silent: shouldBeSilent(entry.fireAt, settings),
          high: entry.important,
        );
        if (ok) {
          scheduled.add('$nextId');
          nextId++;
        }
      }
    }
    await prefs.setStringList(scheduledIdsKey, scheduled);
    return scheduled.length;
  }

  String _title(ReminderEntry entry, AppStrings strings) {
    final custom = entry.customTitle;
    if (custom != null && custom.trim().isNotEmpty) return custom;
    return reminderText(strings, entry.titleKey);
  }

  String _body(ReminderEntry entry, AppStrings strings) {
    final custom = entry.customBody;
    if (entry.type == ReminderType.custom) return (custom ?? '').trim();
    return reminderFormat(strings, entry.bodyKey, entry.args);
  }

  Future<AppStrings> _strings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final code = prefs.getString('app_locale') ?? 'ar';
      return AppLocalizations.forLocale(Locale(code));
    } catch (_) {
      return AppLocalizations.forLocale(const Locale('ar'));
    }
  }

  Future<bool> _tracksExpiry() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return BusinessTemplate.byId(prefs.getString('app_business_type')).tracksExpiry;
    } catch (_) {
      return false;
    }
  }
}
