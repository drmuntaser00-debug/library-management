import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/database/app_database.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/reminder_strings.dart';
import '../../services/notifications/local_notification_service.dart';
import '../../services/reminders/reminder_models.dart';
import '../../services/reminders/reminder_scheduler.dart';
import '../../services/reminders/reminder_settings_store.dart';
import '../../state/app_events.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/loading_state.dart';
import '../../widgets/section_header.dart';
import 'reminder_ui.dart';

/// تبويب إعدادات الإشعارات: صلاحية النظام، أنواع التذكيرات،
/// ساعات الهدوء، وقت التقديم، والفحص اليومي.
class ReminderSettingsTab extends StatefulWidget {
  const ReminderSettingsTab({super.key});

  @override
  State<ReminderSettingsTab> createState() => _ReminderSettingsTabState();
}

class _ReminderSettingsTabState extends State<ReminderSettingsTab> {
  late final AppDatabase _database;
  bool _loading = true;
  bool _busy = false;
  bool _enabledAtSystem = true;
  ReminderSettings _settings = const ReminderSettings();

  static const List<int> _leadHourOptions = <int>[1, 2, 3, 4, 6, 8, 12, 24];

  @override
  void initState() {
    super.initState();
    _database = context.read<AppDatabase>();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    final settings = await ReminderSettingsStore.instance.load();
    var enabled = true;
    try {
      await LocalNotificationService.instance.init();
      enabled = await LocalNotificationService.instance.areNotificationsEnabled();
    } catch (_) {
      enabled = true;
    }
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _enabledAtSystem = enabled;
      _loading = false;
    });
  }

  Future<void> _persist(ReminderSettings next, {bool reschedule = true}) async {
    setState(() => _settings = next);
    await ReminderSettingsStore.instance.save(next);
    if (reschedule) {
      setState(() => _busy = true);
      try {
        await ReminderScheduler(_database).reschedule();
        AppEvents.instance.notifyDataChanged('reminders');
      } catch (_) {}
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleSystem(bool value) async {
    final strings = context.s;
    if (!value) {
      await _persist(_settings.copyWith(systemNotifications: false));
      return;
    }
    if (!LocalNotificationService.instance.isSupported) {
      showAppSnackBar(
        context,
        reminderText(strings, 'rem_not_supported'),
        type: AppSnackType.warning,
      );
      return;
    }
    await LocalNotificationService.instance.init();
    final granted = await LocalNotificationService.instance.requestPermissions();
    final enabled = await LocalNotificationService.instance.areNotificationsEnabled();
    if (!mounted) return;
    setState(() => _enabledAtSystem = enabled);
    if (!granted && !enabled) {
      showAppSnackBar(
        context,
        reminderText(strings, 'rem_permission_denied'),
        type: AppSnackType.warning,
      );
      await _persist(_settings.copyWith(systemNotifications: false), reschedule: false);
      return;
    }
    showAppSnackBar(
      context,
      reminderText(strings, 'rem_permission_granted'),
      type: AppSnackType.success,
    );
    await _persist(_settings.copyWith(systemNotifications: true));
  }

  Future<void> _toggleType(ReminderType type, bool value) async {
    await _persist(_settings.withTypeEnabled(type, value));
  }

  Future<void> _pickQuiet({required bool start}) async {
    final current = start ? _settings.quietStartMinute : _settings.quietEndMinute;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
    );
    if (picked == null) return;
    final minute = picked.hour * 60 + picked.minute;
    await _persist(
      start
          ? _settings.copyWith(quietStartMinute: minute)
          : _settings.copyWith(quietEndMinute: minute),
    );
  }

  Future<void> _pickDailyCheck() async {
    final current = _settings.dailyCheckMinute;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
    );
    if (picked == null) return;
    await _persist(_settings.copyWith(dailyCheckMinute: picked.hour * 60 + picked.minute));
  }

  Future<void> _rescheduleNow() async {
    final strings = context.s;
    setState(() => _busy = true);
    var count = 0;
    try {
      await ReminderSettingsStore.instance.load();
      count = await ReminderScheduler(_database).reschedule();
      AppEvents.instance.notifyDataChanged('reminders');
    } catch (_) {}
    if (!mounted) return;
    setState(() => _busy = false);
    showAppSnackBar(
      context,
      reminderFormat(strings, 'rem_rescheduled', <String, Object>{'count': count}),
      type: AppSnackType.success,
    );
  }

  Future<void> _sendTest() async {
    final strings = context.s;
    final granted = await LocalNotificationService.instance.requestPermissions();
    final enabled = await LocalNotificationService.instance.areNotificationsEnabled();
    if (!mounted) return;
    setState(() => _enabledAtSystem = enabled);
    if (!granted && !enabled) {
      showAppSnackBar(
        context,
        reminderText(strings, 'rem_permission_denied'),
        type: AppSnackType.warning,
      );
      return;
    }
    await LocalNotificationService.instance.showNow(
      title: reminderText(strings, 'rem_test_title'),
      body: reminderText(strings, 'rem_test_body'),
      payload: 'reminders',
    );
  }

  String _formatMinute(int minute) {
    final h = (minute ~/ 60).toString().padLeft(2, '0');
    final m = (minute % 60).toString().padLeft(2, '0');
    return '$h:$m';
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    if (_loading) return LoadingState(message: strings.t('loading'));
    final quietHint = TextStyle(color: colors.muted, fontSize: 12.5);
    return ListView(
      padding: AppSpacing.pagePadding,
      children: <Widget>[
        SectionHeader(
          title: reminderText(strings, 'rem_settings_title'),
          icon: Icons.notifications_active_outlined,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: Icon(
            _enabledAtSystem ? Icons.notifications_active_outlined : Icons.notifications_off_outlined,
            color: _enabledAtSystem ? colors.success : colors.warning,
          ),
          title: Text(reminderText(strings, 'rem_system_enabled')),
          subtitle: Text(
            _enabledAtSystem
                ? reminderText(strings, 'rem_system_enabled_desc')
                : reminderText(strings, 'rem_permission_denied'),
          ),
          value: _settings.systemNotifications,
          onChanged: _toggleSystem,
        ),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: <Widget>[
            OutlinedButton.icon(
              icon: const Icon(Icons.send_outlined),
              label: Text(reminderText(strings, 'rem_test_notification')),
              onPressed: _sendTest,
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.refresh),
              label: Text(reminderText(strings, 'rem_reschedule_now')),
              onPressed: _busy ? null : _rescheduleNow,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        SectionHeader(
          title: reminderText(strings, 'rem_daily_check'),
          icon: Icons.today_outlined,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(reminderText(strings, 'rem_daily_check')),
          subtitle: Text(reminderText(strings, 'rem_daily_check_desc')),
          value: _settings.dailyCheckEnabled,
          onChanged: (value) => _persist(_settings.copyWith(dailyCheckEnabled: value)),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.schedule_outlined),
          title: Text(reminderText(strings, 'rem_daily_check_time')),
          trailing: Text(
            _formatMinute(_settings.dailyCheckMinute),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          onTap: _pickDailyCheck,
        ),
        const Divider(),
        SectionHeader(
          title: reminderText(strings, 'rem_types_title'),
          icon: Icons.tune_outlined,
        ),
        for (final type in ReminderType.values)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: Icon(reminderTypeIcon(type)),
            title: Text(reminderTypeLabel(strings, type)),
            value: _settings.isTypeEnabled(type),
            onChanged: (value) => _toggleType(type, value),
          ),
        const Divider(),
        SectionHeader(
          title: reminderText(strings, 'rem_lead_title'),
          icon: Icons.timer_outlined,
        ),
        DropdownButtonFormField<ReminderLeadMode>(
          value: _settings.lead.mode,
          decoration: InputDecoration(
            labelText: reminderText(strings, 'rem_lead_title'),
            prefixIcon: const Icon(Icons.notifications_paused_outlined),
          ),
          items: <DropdownMenuItem<ReminderLeadMode>>[
            DropdownMenuItem<ReminderLeadMode>(
              value: ReminderLeadMode.dayBefore,
              child: Text(reminderText(strings, 'rem_lead_day_before')),
            ),
            DropdownMenuItem<ReminderLeadMode>(
              value: ReminderLeadMode.sameDay,
              child: Text(reminderText(strings, 'rem_lead_same_day')),
            ),
            DropdownMenuItem<ReminderLeadMode>(
              value: ReminderLeadMode.hoursBefore,
              child: Text(reminderText(strings, 'rem_lead_hours_before')),
            ),
          ],
          onChanged: (mode) {
            if (mode == null) return;
            _persist(
              _settings.copyWith(
                lead: ReminderLead(mode: mode, hours: _settings.lead.hours),
              ),
            );
          },
        ),
        if (_settings.lead.mode == ReminderLeadMode.hoursBefore) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          DropdownButtonFormField<int>(
            value: _leadHourOptions.contains(_settings.lead.hours)
                ? _settings.lead.hours
                : _leadHourOptions.last,
            decoration: InputDecoration(
              labelText: reminderText(strings, 'rem_lead_hours'),
              prefixIcon: const Icon(Icons.hourglass_bottom_outlined),
            ),
            items: <DropdownMenuItem<int>>[
              for (final hours in _leadHourOptions)
                DropdownMenuItem<int>(value: hours, child: Text('$hours')),
            ],
            onChanged: (hours) {
              if (hours == null) return;
              _persist(
                _settings.copyWith(
                  lead: ReminderLead(mode: ReminderLeadMode.hoursBefore, hours: hours),
                ),
              );
            },
          ),
        ],
        const Divider(),
        SectionHeader(
          title: reminderText(strings, 'rem_quiet_title'),
          icon: Icons.nightlight_outlined,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(reminderText(strings, 'rem_quiet_enabled')),
          subtitle: Text(reminderText(strings, 'rem_quiet_hint')),
          value: _settings.quietHoursEnabled,
          onChanged: (value) => _persist(_settings.copyWith(quietHoursEnabled: value)),
        ),
        Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.bedtime_outlined),
                label: Text(
                  '${reminderText(strings, 'rem_quiet_from')}: '
                  '${_formatMinute(_settings.quietStartMinute)}',
                ),
                onPressed: () => _pickQuiet(start: true),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.wb_sunny_outlined),
                label: Text(
                  '${reminderText(strings, 'rem_quiet_to')}: '
                  '${_formatMinute(_settings.quietEndMinute)}',
                ),
                onPressed: () => _pickQuiet(start: false),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          reminderFormat(strings, 'rem_lead_value', <String, Object>{
            'value': _leadLabel(strings),
          }),
          style: quietHint,
        ),
        const SizedBox(height: AppSpacing.xl),
      ],
    );
  }

  String _leadLabel(AppStrings strings) {
    final lead = _settings.lead;
    switch (lead.mode) {
      case ReminderLeadMode.dayBefore:
        return reminderText(strings, 'rem_lead_day_before');
      case ReminderLeadMode.sameDay:
        return reminderText(strings, 'rem_lead_same_day');
      case ReminderLeadMode.hoursBefore:
        return '${lead.hours} ${reminderText(strings, 'rem_lead_hours')}';
    }
  }
}
