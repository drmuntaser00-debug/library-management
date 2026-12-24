import 'package:flutter/material.dart';

import '../../l10n/app_strings.dart';
import '../../l10n/reminder_strings.dart';
import '../../models/custom_reminder.dart';
import '../../theme/app_spacing.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_text_field.dart';
import 'reminder_ui.dart';

/// نتيجة حوار التذكير المخصص: حفظ أو حذف.
class CustomReminderEdit {
  const CustomReminderEdit.save(this.reminder) : delete = false;
  const CustomReminderEdit.delete()
      : reminder = null,
        delete = true;

  final CustomReminder? reminder;
  final bool delete;
}

/// يفتح حوار إنشاء/تعديل تذكير مخصص ويرجع النتيجة أو null عند الإلغاء.
Future<CustomReminderEdit?> showCustomReminderDialog(
  BuildContext context, {
  CustomReminder? existing,
}) {
  return showDialog<CustomReminderEdit>(
    context: context,
    builder: (_) => _CustomReminderDialog(existing: existing),
  );
}

class _CustomReminderDialog extends StatefulWidget {
  const _CustomReminderDialog({this.existing});

  final CustomReminder? existing;

  @override
  State<_CustomReminderDialog> createState() => _CustomReminderDialogState();
}

class _CustomReminderDialogState extends State<_CustomReminderDialog> {
  late final TextEditingController _titleController;
  late final TextEditingController _bodyController;
  late DateTime _remindAt;
  late String _repeat;
  String? _error;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _titleController = TextEditingController(text: existing?.title ?? '');
    _bodyController = TextEditingController(text: existing?.body ?? '');
    _remindAt = existing?.remindAt ?? _defaultTime();
    _repeat = existing?.repeat ?? 'none';
  }

  DateTime _defaultTime() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day, now.hour + 1, 0);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _remindAt,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() {
      _remindAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _remindAt.hour,
        _remindAt.minute,
      );
    });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _remindAt.hour, minute: _remindAt.minute),
    );
    if (picked == null) return;
    setState(() {
      _remindAt = DateTime(
        _remindAt.year,
        _remindAt.month,
        _remindAt.day,
        picked.hour,
        picked.minute,
      );
    });
  }

  void _save() {
    final strings = context.s;
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(() => _error = reminderText(strings, 'rem_title_required'));
      return;
    }
    final body = _bodyController.text.trim();
    final now = DateTime.now();
    final existing = widget.existing;
    final reminder = CustomReminder(
      id: existing?.id,
      title: title,
      body: body.isEmpty ? null : body,
      remindAt: _remindAt,
      repeat: _repeat,
      enabled: existing?.enabled ?? true,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
      deletedAt: existing?.deletedAt,
    );
    Navigator.pop(context, CustomReminderEdit.save(reminder));
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final existing = widget.existing;
    return AlertDialog(
      title: Text(
        reminderText(
          strings,
          existing == null ? 'rem_add' : 'rem_edit',
        ),
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              AppTextField(
                controller: _titleController,
                label: reminderText(strings, 'rem_title'),
                icon: Icons.title_outlined,
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                controller: _bodyController,
                label: reminderText(strings, 'rem_notes'),
                icon: Icons.notes_outlined,
                maxLines: 2,
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: <Widget>[
                  OutlinedButton.icon(
                    icon: const Icon(Icons.event_outlined),
                    label: Text(
                      '${reminderText(strings, 'rem_date')}: ${Formatters.date(_remindAt)}',
                    ),
                    onPressed: _pickDate,
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.schedule_outlined),
                    label: Text(
                      '${reminderText(strings, 'rem_time')}: '
                      '${_remindAt.hour.toString().padLeft(2, '0')}:'
                      '${_remindAt.minute.toString().padLeft(2, '0')}',
                    ),
                    onPressed: _pickTime,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<String>(
                value: _repeat,
                decoration: InputDecoration(
                  labelText: reminderText(strings, 'rem_repeat'),
                  prefixIcon: const Icon(Icons.repeat_outlined),
                ),
                items: <DropdownMenuItem<String>>[
                  for (final value in const <String>['none', 'daily', 'weekly', 'monthly'])
                    DropdownMenuItem<String>(
                      value: value,
                      child: Text(reminderRepeatLabel(strings, value)),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _repeat = value);
                },
              ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        if (existing != null)
          TextButton(
            onPressed: () => Navigator.pop(context, const CustomReminderEdit.delete()),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: Text(reminderText(strings, 'rem_delete')),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(strings.t('cancel')),
        ),
        ElevatedButton(
          onPressed: _save,
          child: Text(strings.t('save')),
        ),
      ],
    );
  }
}
