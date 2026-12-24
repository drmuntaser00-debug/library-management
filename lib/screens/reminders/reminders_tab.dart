import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/database/app_database.dart';
import '../../data/repositories/reminder_repository.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/reminder_strings.dart';
import '../../models/custom_reminder.dart';
import '../../services/notifications/notification_navigation.dart';
import '../../services/reminders/reminder_models.dart';
import '../../services/reminders/reminder_planner.dart';
import '../../services/reminders/reminder_scheduler.dart';
import '../../services/reminders/reminder_settings_store.dart';
import '../../state/app_events.dart';
import '../../state/live_refresh.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/loading_state.dart';
import '../../widgets/section_header.dart';
import 'custom_reminder_dialog.dart';
import 'reminder_ui.dart';

/// تبويب التذكيرات: القادمة، تذكيراتي المخصصة، وسجل الإشعارات.
class RemindersTab extends StatefulWidget {
  const RemindersTab({super.key});

  @override
  State<RemindersTab> createState() => _RemindersTabState();
}

class _RemindersTabState extends State<RemindersTab> with LiveRefresh<RemindersTab> {
  late final AppDatabase _database;
  bool _loading = true;
  bool _busy = false;
  ReminderPlan _plan = const ReminderPlan(
    upcoming: <ReminderEntry>[],
    past: <ReminderEntry>[],
  );
  List<NotificationHistoryEntry> _history = <NotificationHistoryEntry>[];
  List<CustomReminder> _custom = <CustomReminder>[];
  ReminderSettings _settings = const ReminderSettings();

  @override
  void initState() {
    super.initState();
    _database = context.read<AppDatabase>();
    startLiveRefresh();
    _load();
  }

  @override
  void dispose() {
    stopLiveRefresh();
    super.dispose();
  }

  @override
  void onLiveDataChanged() => _load(silent: true);

  Future<void> _load({bool silent = false, bool reschedule = false}) async {
    if (!mounted) return;
    if (!silent && !reschedule) setState(() => _loading = true);
    if (reschedule) setState(() => _busy = true);
    try {
      final scheduler = ReminderScheduler(_database);
      if (reschedule) await scheduler.reschedule();
      final plan = await scheduler.plan();
      final repository = ReminderRepository(_database);
      final history = await repository.listHistory(limit: 50);
      final custom = await repository.listCustomReminders();
      final settings = await ReminderSettingsStore.instance.load();
      if (!mounted) return;
      setState(() {
        _plan = plan;
        _history = history;
        _custom = custom;
        _settings = settings;
        _loading = false;
        _busy = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _busy = false;
        });
      }
    }
  }

  Future<void> _afterChange() async {
    final scheduler = ReminderScheduler(_database);
    await scheduler.reschedule();
    AppEvents.instance.notifyDataChanged('reminders');
    await _load(silent: true);
  }

  Future<void> _openCustomEditor([CustomReminder? existing]) async {
    final strings = context.s;
    final result = await showCustomReminderDialog(context, existing: existing);
    if (result == null || !mounted) return;
    final repository = ReminderRepository(_database);
    if (result.delete) {
      final id = existing?.id;
      if (id == null) return;
      await repository.deleteCustomReminder(id);
      if (!mounted) return;
      showAppSnackBar(context, reminderText(strings, 'rem_deleted'), type: AppSnackType.success);
    } else if (result.reminder != null) {
      await repository.saveCustomReminder(result.reminder!);
      if (!mounted) return;
      showAppSnackBar(context, reminderText(strings, 'rem_saved'), type: AppSnackType.success);
    }
    await _afterChange();
  }

  Future<void> _toggleCustom(CustomReminder reminder, bool value) async {
    final id = reminder.id;
    if (id == null) return;
    await ReminderRepository(_database).setCustomReminderEnabled(id, value);
    await _afterChange();
  }

  Future<void> _deleteCustom(CustomReminder reminder) async {
    final strings = context.s;
    final id = reminder.id;
    if (id == null) return;
    final confirmed = await showConfirmDialog(
      context,
      title: reminderText(strings, 'rem_delete'),
      message: reminderText(strings, 'rem_delete_confirm'),
      confirmLabel: strings.t('delete'),
      cancelLabel: strings.t('cancel'),
      danger: true,
    );
    if (!confirmed || !mounted) return;
    await ReminderRepository(_database).deleteCustomReminder(id);
    if (!mounted) return;
    showAppSnackBar(context, reminderText(strings, 'rem_deleted'), type: AppSnackType.success);
    await _afterChange();
  }

  Future<void> _markAllRead() async {
    await ReminderRepository(_database).markAllRead();
    AppEvents.instance.notifyDataChanged('reminders');
    await _load(silent: true);
  }

  Future<void> _openHistory(NotificationHistoryEntry entry) async {
    final id = entry.id;
    if (id != null && !entry.isRead) {
      await ReminderRepository(_database).markRead(id);
      AppEvents.instance.notifyDataChanged('reminders');
    }
    if (!mounted) return;
    await _load(silent: true);
    if (!mounted) return;
    await openReminderTarget(context, resolveHistoryTarget(entry.target));
  }

  Future<void> _markRead(NotificationHistoryEntry entry) async {
    final id = entry.id;
    if (id == null) return;
    await ReminderRepository(_database).markRead(id);
    AppEvents.instance.notifyDataChanged('reminders');
    await _load(silent: true);
  }

  String _entryTitle(ReminderEntry entry, AppStrings strings) {
    final custom = entry.customTitle;
    if (custom != null && custom.trim().isNotEmpty) return custom;
    return reminderText(strings, entry.titleKey);
  }

  String _entryBody(ReminderEntry entry, AppStrings strings) {
    if (entry.type == ReminderType.custom) return (entry.customBody ?? '').trim();
    return reminderFormat(strings, entry.bodyKey, entry.args);
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    if (_loading) return LoadingState(message: strings.t('loading'));
    return RefreshIndicator(
      onRefresh: () => _load(reschedule: true),
      child: ListView(
        padding: AppSpacing.pagePadding,
        children: <Widget>[
          SectionHeader(
            title: reminderText(strings, 'rem_custom_section'),
            icon: Icons.alarm_add_outlined,
            actionLabel: reminderText(strings, 'rem_add'),
            onAction: () => _openCustomEditor(),
          ),
          if (_custom.isEmpty)
            _hintText(context, reminderText(strings, 'rem_no_custom'))
          else
            for (final reminder in _custom)
              _customTile(context, reminder, colors),
          const SizedBox(height: AppSpacing.lg),
          SectionHeader(
            title: reminderText(strings, 'rem_upcoming'),
            icon: Icons.schedule_outlined,
            actionLabel: _busy ? null : reminderText(strings, 'rem_reschedule_now'),
            onAction: _busy ? null : () => _load(reschedule: true),
          ),
          if (!_settings.systemNotifications)
            _hintText(context, reminderText(strings, 'rem_system_enabled_desc'))
          else if (_plan.upcoming.isEmpty)
            _hintText(context, reminderText(strings, 'rem_no_upcoming'))
          else
            for (final entry in _plan.upcoming) _upcomingTile(context, entry, colors),
          const SizedBox(height: AppSpacing.lg),
          SectionHeader(
            title: reminderText(strings, 'rem_history'),
            icon: Icons.history,
            actionLabel: _history.any((h) => !h.isRead)
                ? reminderText(strings, 'rem_mark_all_read')
                : null,
            onAction: _history.any((h) => !h.isRead) ? _markAllRead : null,
          ),
          if (_history.isEmpty)
            _hintText(context, reminderText(strings, 'rem_no_history'))
          else
            for (final entry in _history) _historyTile(context, entry, colors),
        ],
      ),
    );
  }

  Widget _hintText(BuildContext context, String text) {
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Text(text, style: TextStyle(color: colors.muted, fontSize: 13)),
    );
  }

  Widget _customTile(BuildContext context, CustomReminder reminder, AppColors colors) {
    final strings = context.s;
    final repeatLabel = reminderRepeatLabel(strings, reminder.repeat);
    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.md),
      onTap: () => _openCustomEditor(reminder),
      child: Row(
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: colors.infoSurface,
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
            ),
            child: Icon(Icons.alarm_outlined, color: colors.info, size: 20),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  reminder.title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  '${Formatters.dateTime(reminder.remindAt)} • $repeatLabel',
                  style: TextStyle(color: colors.muted, fontSize: 12.5),
                ),
                if ((reminder.body ?? '').trim().isNotEmpty) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    reminder.body!.trim(),
                    style: TextStyle(color: colors.muted, fontSize: 12.5),
                  ),
                ],
              ],
            ),
          ),
          Switch(
            value: reminder.enabled,
            onChanged: (value) => _toggleCustom(reminder, value),
          ),
          IconButton(
            tooltip: reminderText(strings, 'rem_delete'),
            icon: Icon(Icons.delete_outline, color: colors.danger),
            onPressed: () => _deleteCustom(reminder),
          ),
        ],
      ),
    );
  }

  Widget _upcomingTile(BuildContext context, ReminderEntry entry, AppColors colors) {
    final strings = context.s;
    final body = _entryBody(entry, strings);
    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.md),
      onTap: () => openReminderTarget(context, entry.target.name),
      child: Row(
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: colors.infoSurface,
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
            ),
            child: Icon(reminderTypeIcon(entry.type), color: colors.info, size: 20),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  _entryTitle(entry, strings),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                if (body.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(body, style: TextStyle(color: colors.muted, fontSize: 12.5)),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(
            Formatters.dateTime(entry.fireAt),
            style: TextStyle(color: colors.muted, fontSize: 11.5),
          ),
        ],
      ),
    );
  }

  Widget _historyTile(BuildContext context, NotificationHistoryEntry entry, AppColors colors) {
    final strings = context.s;
    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.md),
      onTap: () => _openHistory(entry),
      child: Row(
        children: <Widget>[
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: entry.isRead ? colors.border : colors.danger,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  entry.title,
                  style: TextStyle(
                    fontWeight: entry.isRead ? FontWeight.w500 : FontWeight.w700,
                  ),
                ),
                if (entry.body.trim().isNotEmpty) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    entry.body,
                    style: TextStyle(color: colors.muted, fontSize: 12.5),
                  ),
                ],
                const SizedBox(height: 2),
                Text(
                  Formatters.dateTime(entry.scheduledAt),
                  style: TextStyle(color: colors.muted, fontSize: 11.5),
                ),
              ],
            ),
          ),
          if (!entry.isRead)
            IconButton(
              tooltip: reminderText(strings, 'rem_mark_read'),
              icon: Icon(Icons.done_all, color: colors.success),
              onPressed: () => _markRead(entry),
            ),
        ],
      ),
    );
  }
}
