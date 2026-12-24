import '../../models/custom_reminder.dart';
import 'reminder_models.dart';

/// أقصى عدد إشعارات مجدولة معاً (حد iOS للنظام 64 إشعاراً معلقاً).
const int kMaxScheduledReminders = 60;

/// بداية اليوم (منتصف الليل) في التوقيت المحلي.
DateTime startOfDay(DateTime value) => DateTime(value.year, value.month, value.day);

/// تاريخ + وقت الفحص اليومي بالدقائق.
DateTime atMinuteOfDay(DateTime date, int minuteOfDay) {
  final minute = minuteOfDay < 0
      ? 0
      : (minuteOfDay > 24 * 60 - 1 ? 24 * 60 - 1 : minuteOfDay);
  return DateTime(date.year, date.month, date.day, minute ~/ 60, minute % 60);
}

/// هل الوقت داخل ساعات الهدوء؟ تدعم الفترة التي تعبر منتصف الليل (22:00-08:00).
bool isWithinQuietHours(DateTime time, int startMinute, int endMinute) {
  if (startMinute == endMinute) return false;
  final minute = time.hour * 60 + time.minute;
  if (startMinute < endMinute) {
    return minute >= startMinute && minute < endMinute;
  }
  return minute >= startMinute || minute < endMinute;
}

/// هل يُرسل الإشعار صامتاً (داخل ساعات الهدوء والهدوء مفعّل)؟
bool shouldBeSilent(DateTime time, ReminderSettings settings) =>
    settings.quietHoursEnabled &&
    isWithinQuietHours(time, settings.quietStartMinute, settings.quietEndMinute);

/// موعد الفحص اليومي القادم (اليوم إن لم يفت، وإلا غداً).
DateTime nextDailyCheck(DateTime now, int minuteOfDay) {
  final today = atMinuteOfDay(now, minuteOfDay);
  if (today.isAfter(now)) return today;
  return atMinuteOfDay(DateTime(now.year, now.month, now.day + 1), minuteOfDay);
}

/// وقت إشعار تذكير بتاريخ استحقاق معيّن بعد تطبيق التقديم.
DateTime reminderFireTime(ReminderSourceItem item, ReminderLead lead) {
  if (item.leadMinutes != null) {
    return item.dueAt.subtract(Duration(minutes: item.leadMinutes!));
  }
  return item.dueAt.subtract(lead.offset);
}

DateTime _addMonths(DateTime base, int months) {
  final total = base.year * 12 + (base.month - 1) + months;
  final year = total ~/ 12;
  final month = total % 12 + 1;
  final lastDay = DateTime(year, month + 1, 0).day;
  final day = base.day > lastDay ? lastDay : base.day;
  return DateTime(year, month, day, base.hour, base.minute);
}

/// مواعيد تكرار تذكير مخصص داخل النافذة [from, to].
/// يحافظ على ساعة الحائط نفسها عبر تغييرات التوقيت الصيفي.
List<DateTime> occurrencesBetween(
  DateTime first,
  ReminderRepeat repeat,
  DateTime from,
  DateTime to,
) {
  final result = <DateTime>[];
  if (first.isAfter(to)) return result;
  if (repeat == ReminderRepeat.none) {
    if (!first.isBefore(from) && !first.isAfter(to)) result.add(first);
    return result;
  }
  var step = 0;
  if (first.isBefore(from)) {
    final hours = from.difference(first).inHours;
    if (repeat == ReminderRepeat.daily) {
      step = hours ~/ 24;
    } else if (repeat == ReminderRepeat.weekly) {
      step = hours ~/ (24 * 7);
    } else {
      step = (from.year - first.year) * 12 + (from.month - first.month);
    }
    if (step < 0) step = 0;
  }
  var guard = 0;
  while (guard < 400) {
    guard++;
    final DateTime candidate;
    if (repeat == ReminderRepeat.monthly) {
      candidate = _addMonths(first, step);
    } else {
      final days = repeat == ReminderRepeat.daily ? step : step * 7;
      candidate = DateTime(
        first.year,
        first.month,
        first.day + days,
        first.hour,
        first.minute,
      );
    }
    if (candidate.isAfter(to)) break;
    if (candidate.isBefore(from)) {
      step++;
      continue;
    }
    result.add(candidate);
    step++;
  }
  return result;
}

/// يحوّل نص التكرار المحفوظ إلى [ReminderRepeat].
ReminderRepeat parseReminderRepeat(String? value) {
  switch (value) {
    case 'daily':
      return ReminderRepeat.daily;
    case 'weekly':
      return ReminderRepeat.weekly;
    case 'monthly':
      return ReminderRepeat.monthly;
    default:
      return ReminderRepeat.none;
  }
}

/// يحوّل التكرار إلى القيمة المحفوظة في قاعدة البيانات.
String reminderRepeatValue(ReminderRepeat repeat) => repeat.name;

/// يبني خطة التذكيرات: القادمة (للجدولة) وما فات وقته خلال آخر 48 ساعة (للسجل).
ReminderPlan planReminders({
  required List<ReminderSourceItem> items,
  required List<CustomReminder> custom,
  required ReminderSettings settings,
  required DateTime now,
}) {
  final horizonDays = settings.horizonDays <= 0 ? 7 : settings.horizonDays;
  final horizonEnd = now.add(Duration(days: horizonDays));
  final pastWindowStart = now.subtract(const Duration(days: 2));
  final upcoming = <ReminderEntry>[];
  final past = <ReminderEntry>[];

  ReminderEntry toEntry(ReminderSourceItem item, DateTime fireAt) => ReminderEntry(
        type: item.type,
        key: item.key,
        titleKey: item.titleKey,
        bodyKey: item.bodyKey,
        args: item.args,
        fireAt: fireAt,
        target: item.target,
        important: item.important,
      );

  for (final item in items) {
    if (!settings.isTypeEnabled(item.type)) continue;
    final fireAt = item.useLead
        ? reminderFireTime(item, settings.lead)
        : item.dueAt;
    if (fireAt.isBefore(now)) {
      if (!fireAt.isBefore(pastWindowStart)) {
        past.add(toEntry(item, fireAt));
      }
      if (item.recurring) {
        final next = nextDailyCheck(now, settings.dailyCheckMinute);
        if (!next.isAfter(horizonEnd)) upcoming.add(toEntry(item, next));
      }
      continue;
    }
    if (fireAt.isAfter(horizonEnd)) continue;
    upcoming.add(toEntry(item, fireAt));
  }

  if (settings.isTypeEnabled(ReminderType.custom)) {
    for (final reminder in custom) {
      if (!reminder.enabled) continue;
      final repeat = parseReminderRepeat(reminder.repeat);
      final dates = occurrencesBetween(reminder.remindAt, repeat, pastWindowStart, horizonEnd);
      for (final when in dates) {
        final entry = ReminderEntry(
          type: ReminderType.custom,
          key: 'custom:${reminder.id ?? reminder.title}',
          titleKey: 'rem_custom_title',
          bodyKey: 'rem_custom_body',
          customTitle: reminder.title,
          customBody: reminder.body,
          fireAt: when,
          target: ReminderTarget.reminders,
        );
        if (when.isBefore(now)) {
          past.add(entry);
        } else {
          upcoming.add(entry);
        }
      }
    }
  }

  upcoming.sort((a, b) => a.fireAt.compareTo(b.fireAt));
  past.sort((a, b) => b.fireAt.compareTo(a.fireAt));

  final capped = upcoming.length > kMaxScheduledReminders
      ? upcoming.sublist(0, kMaxScheduledReminders)
      : upcoming;
  return ReminderPlan(upcoming: capped, past: past);
}

/// ملخص نصي لعدد التذكيرات القادمة في يوم معيّن (يستخدمه مركز التذكيرات).
int countRemindersOnDay(List<ReminderEntry> entries, DateTime day) {
  final start = startOfDay(day);
  final end = DateTime(day.year, day.month, day.day + 1);
  return entries.where((e) => !e.fireAt.isBefore(start) && e.fireAt.isBefore(end)).length;
}
