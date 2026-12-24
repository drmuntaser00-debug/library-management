import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/models/custom_reminder.dart';
import 'package:library_management/services/reminders/reminder_models.dart';
import 'package:library_management/services/reminders/reminder_planner.dart';

ReminderSourceItem _item({
  required String key,
  required DateTime dueAt,
  ReminderType type = ReminderType.cheques,
  bool useLead = true,
  bool recurring = false,
  int? leadMinutes,
}) {
  return ReminderSourceItem(
    type: type,
    key: key,
    titleKey: 't',
    bodyKey: 'b',
    dueAt: dueAt,
    useLead: useLead,
    recurring: recurring,
    leadMinutes: leadMinutes,
  );
}

CustomReminder _custom({
  int? id = 1,
  String title = 'اتصل بالمورد',
  required DateTime remindAt,
  String repeat = 'none',
  bool enabled = true,
}) {
  return CustomReminder(
    id: id,
    title: title,
    remindAt: remindAt,
    repeat: repeat,
    enabled: enabled,
    createdAt: remindAt,
    updatedAt: remindAt,
  );
}

void main() {
  group('lead times', () {
    test('lead modes give the expected offset', () {
      expect(
        const ReminderLead(mode: ReminderLeadMode.dayBefore).offset,
        const Duration(days: 1),
      );
      expect(
        const ReminderLead(mode: ReminderLeadMode.sameDay).offset,
        Duration.zero,
      );
      expect(
        const ReminderLead(mode: ReminderLeadMode.hoursBefore, hours: 5).offset,
        const Duration(hours: 5),
      );
      expect(
        const ReminderLead(mode: ReminderLeadMode.hoursBefore, hours: 0).offset,
        const Duration(hours: 1),
      );
    });

    test('reminderFireTime applies lead and per-item override', () {
      final due = DateTime(2026, 12, 30, 9, 0);
      final item = _item(key: 'a', dueAt: due);
      expect(
        reminderFireTime(item, const ReminderLead(mode: ReminderLeadMode.dayBefore)),
        DateTime(2026, 12, 29, 9, 0),
      );
      expect(
        reminderFireTime(item, const ReminderLead(mode: ReminderLeadMode.sameDay)),
        due,
      );
      expect(
        reminderFireTime(
          item,
          const ReminderLead(mode: ReminderLeadMode.hoursBefore, hours: 3),
        ),
        DateTime(2026, 12, 30, 6, 0),
      );
      final shift = _item(
        key: 'shift:1',
        dueAt: DateTime(2026, 12, 30, 8, 0),
        type: ReminderType.shifts,
        leadMinutes: 30,
      );
      expect(
        reminderFireTime(shift, const ReminderLead(mode: ReminderLeadMode.dayBefore)),
        DateTime(2026, 12, 30, 7, 30),
      );
    });
  });

  group('quiet hours', () {
    test('overnight window wraps midnight', () {
      const start = 22 * 60;
      const end = 8 * 60;
      expect(isWithinQuietHours(DateTime(2026, 12, 24, 23, 0), start, end), isTrue);
      expect(isWithinQuietHours(DateTime(2026, 12, 24, 3, 30), start, end), isTrue);
      expect(isWithinQuietHours(DateTime(2026, 12, 24, 8, 0), start, end), isFalse);
      expect(isWithinQuietHours(DateTime(2026, 12, 24, 12, 0), start, end), isFalse);
      expect(isWithinQuietHours(DateTime(2026, 12, 24, 22, 0), start, end), isTrue);
    });

    test('same-day window', () {
      const start = 13 * 60;
      const end = 15 * 60;
      expect(isWithinQuietHours(DateTime(2026, 12, 24, 14, 0), start, end), isTrue);
      expect(isWithinQuietHours(DateTime(2026, 12, 24, 15, 0), start, end), isFalse);
      expect(isWithinQuietHours(DateTime(2026, 12, 24, 12, 59), start, end), isFalse);
    });

    test('equal start and end means no quiet hours', () {
      expect(isWithinQuietHours(DateTime(2026, 12, 24, 3, 0), 600, 600), isFalse);
    });

    test('shouldBeSilent respects the toggle', () {
      final at = DateTime(2026, 12, 24, 23, 30);
      const enabled = ReminderSettings();
      expect(shouldBeSilent(at, enabled), isTrue);
      expect(shouldBeSilent(at, enabled.copyWith(quietHoursEnabled: false)), isFalse);
      expect(shouldBeSilent(DateTime(2026, 12, 24, 12, 0), enabled), isFalse);
    });
  });

  group('repeat occurrences', () {
    final first = DateTime(2026, 12, 24, 9, 0);

    test('once returns the single date only inside the window', () {
      expect(
        occurrencesBetween(first, ReminderRepeat.none, DateTime(2026, 12, 24), DateTime(2026, 12, 31)),
        <DateTime>[first],
      );
      expect(
        occurrencesBetween(first, ReminderRepeat.none, DateTime(2026, 12, 25), DateTime(2026, 12, 31)),
        isEmpty,
      );
    });

    test('daily skips past occurrences and keeps the wall-clock time', () {
      final dates = occurrencesBetween(
        first,
        ReminderRepeat.daily,
        DateTime(2026, 12, 24, 10, 0),
        DateTime(2026, 12, 27, 23, 59),
      );
      expect(dates, <DateTime>[
        DateTime(2026, 12, 25, 9, 0),
        DateTime(2026, 12, 26, 9, 0),
        DateTime(2026, 12, 27, 9, 0),
      ]);
    });

    test('weekly repeats every seven days', () {
      final dates = occurrencesBetween(
        first,
        ReminderRepeat.weekly,
        DateTime(2026, 12, 24),
        DateTime(2027, 1, 15),
      );
      expect(dates.length, 4);
      expect(dates.first, DateTime(2026, 12, 24, 9, 0));
      expect(dates.last, DateTime(2027, 1, 14, 9, 0));
    });

    test('monthly keeps the day of month and clamps short months', () {
      final dates = occurrencesBetween(
        DateTime(2026, 1, 31, 8, 30),
        ReminderRepeat.monthly,
        DateTime(2026, 1, 1),
        DateTime(2026, 4, 30, 23, 59),
      );
      expect(dates, <DateTime>[
        DateTime(2026, 1, 31, 8, 30),
        DateTime(2026, 2, 28, 8, 30),
        DateTime(2026, 3, 31, 8, 30),
        DateTime(2026, 4, 30, 8, 30),
      ]);
    });
  });

  group('planReminders', () {
    final now = DateTime(2026, 12, 24, 14, 0);
    const settings = ReminderSettings(
      dailyCheckMinute: 9 * 60,
      lead: ReminderLead(mode: ReminderLeadMode.dayBefore),
    );

    test('dated items use the lead time and respect the horizon', () {
      final plan = planReminders(
        items: <ReminderSourceItem>[
          _item(key: 'due-soon', dueAt: DateTime(2026, 12, 26, 9, 0)),
          _item(key: 'too-far', dueAt: DateTime(2027, 2, 1, 9, 0)),
        ],
        custom: const <CustomReminder>[],
        settings: settings,
        now: now,
      );
      expect(plan.upcoming.length, 1);
      expect(plan.upcoming.first.key, 'due-soon');
      expect(plan.upcoming.first.fireAt, DateTime(2026, 12, 25, 9, 0));
      expect(plan.past, isEmpty);
    });

    test('disabled types are skipped', () {
      final plan = planReminders(
        items: <ReminderSourceItem>[
          _item(key: 'cheque:1', dueAt: DateTime(2026, 12, 26, 9, 0)),
        ],
        custom: const <CustomReminder>[],
        settings: settings.withTypeEnabled(ReminderType.cheques, false),
        now: now,
      );
      expect(plan.upcoming, isEmpty);
    });

    test('recurring overdue alerts move to the next daily check and record the past', () {
      final plan = planReminders(
        items: <ReminderSourceItem>[
          _item(
            key: 'stock',
            type: ReminderType.stock,
            dueAt: DateTime(2026, 12, 24, 9, 0),
            useLead: false,
            recurring: true,
          ),
        ],
        custom: const <CustomReminder>[],
        settings: settings,
        now: now,
      );
      expect(plan.past.length, 1);
      expect(plan.past.first.fireAt, DateTime(2026, 12, 24, 9, 0));
      expect(plan.upcoming.length, 1);
      expect(plan.upcoming.first.fireAt, DateTime(2026, 12, 25, 9, 0));
    });

    test('an old dated reminder is dropped, a recent one goes to the history', () {
      final plan = planReminders(
        items: <ReminderSourceItem>[
          _item(key: 'old', dueAt: DateTime(2026, 11, 1, 9, 0)),
          _item(key: 'recent', dueAt: DateTime(2026, 12, 23, 15, 0)),
        ],
        custom: const <CustomReminder>[],
        settings: settings,
        now: now,
      );
      expect(plan.upcoming, isEmpty);
      expect(plan.past.map((e) => e.key), <String>['recent']);
    });

    test('custom reminders expand by repeat and respect enabled', () {
      final plan = planReminders(
        items: const <ReminderSourceItem>[],
        custom: <CustomReminder>[
          _custom(id: 1, remindAt: DateTime(2026, 12, 25, 10, 0), repeat: 'daily'),
          _custom(id: 2, remindAt: DateTime(2026, 12, 26, 8, 0), enabled: false),
        ],
        settings: settings,
        now: now,
      );
      expect(plan.upcoming.length, 7);
      expect(plan.upcoming.every((e) => e.type == ReminderType.custom), isTrue);
      expect(plan.upcoming.first.customTitle, 'اتصل بالمورد');
      expect(plan.upcoming.first.fireAt, DateTime(2026, 12, 25, 10, 0));
    });

    test('upcoming reminders are capped for the platform limit', () {
      final items = <ReminderSourceItem>[
        for (var i = 0; i < 80; i++)
          _item(key: 'cheque:$i', dueAt: DateTime(2026, 12, 26, 9, 0)),
      ];
      final plan = planReminders(
        items: items,
        custom: const <CustomReminder>[],
        settings: settings,
        now: now,
      );
      expect(plan.upcoming.length, kMaxScheduledReminders);
    });
  });

  group('settings encoding', () {
    test('round trips through json', () {
      const original = ReminderSettings(
        systemNotifications: false,
        quietHoursEnabled: false,
        quietStartMinute: 23 * 60,
        quietEndMinute: 6 * 60,
        lead: ReminderLead(mode: ReminderLeadMode.hoursBefore, hours: 6),
        dailyCheckMinute: 10 * 60,
      );
      final decoded = ReminderSettings.decode(original.encode());
      expect(decoded.systemNotifications, isFalse);
      expect(decoded.quietHoursEnabled, isFalse);
      expect(decoded.quietStartMinute, 23 * 60);
      expect(decoded.quietEndMinute, 6 * 60);
      expect(decoded.lead.mode, ReminderLeadMode.hoursBefore);
      expect(decoded.lead.hours, 6);
      expect(decoded.dailyCheckMinute, 10 * 60);
    });

    test('per type toggles survive encoding', () {
      final settings = const ReminderSettings().withTypeEnabled(ReminderType.stock, false);
      final decoded = ReminderSettings.decode(settings.encode());
      expect(decoded.isTypeEnabled(ReminderType.stock), isFalse);
      expect(decoded.isTypeEnabled(ReminderType.cheques), isTrue);
    });

    test('bad input falls back to defaults', () {
      expect(ReminderSettings.decode('not json').dailyCheckMinute, 9 * 60);
      expect(ReminderSettings.decode(null).systemNotifications, isTrue);
    });
  });
}
