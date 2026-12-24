import 'package:flutter/material.dart';

import '../../l10n/app_strings.dart';
import '../../l10n/reminder_strings.dart';
import '../../services/reminders/reminder_models.dart';

/// أيقونة موحدة لكل نوع تذكير.
IconData reminderTypeIcon(ReminderType type) {
  switch (type) {
    case ReminderType.debts:
      return Icons.account_balance_wallet_outlined;
    case ReminderType.installments:
      return Icons.event_note_outlined;
    case ReminderType.cheques:
      return Icons.request_quote_outlined;
    case ReminderType.batches:
      return Icons.event_busy_outlined;
    case ReminderType.stock:
      return Icons.inventory_2_outlined;
    case ReminderType.backup:
      return Icons.backup_outlined;
    case ReminderType.subscription:
      return Icons.workspace_premium_outlined;
    case ReminderType.licenses:
      return Icons.verified_outlined;
    case ReminderType.memberships:
      return Icons.people_alt_outlined;
    case ReminderType.shifts:
      return Icons.event_available_outlined;
    case ReminderType.custom:
      return Icons.alarm_outlined;
    case ReminderType.orders:
      return Icons.soup_kitchen_outlined;
  }
}

/// اسم نوع التذكير بحسب اللغة الحالية.
String reminderTypeLabel(AppStrings strings, ReminderType type) =>
    reminderText(strings, 'rem_type_${type.name}');

/// اسم نمط التكرار المحفوظ (none/daily/weekly/monthly).
String reminderRepeatLabel(AppStrings strings, String repeat) {
  switch (repeat) {
    case 'daily':
      return reminderText(strings, 'rem_repeat_daily');
    case 'weekly':
      return reminderText(strings, 'rem_repeat_weekly');
    case 'monthly':
      return reminderText(strings, 'rem_repeat_monthly');
    default:
      return reminderText(strings, 'rem_repeat_none');
  }
}

/// اسم [ReminderTarget] المحفوظ في السجل.
String? _targetFromName(String? name) {
  if (name == null) return null;
  for (final target in ReminderTarget.values) {
    if (target.name == name) return target.name;
  }
  return null;
}

/// يحوّل اسم وجهة محفوظاً في السجل إلى قيمة معتمدة.
String resolveHistoryTarget(String? name) => _targetFromName(name) ?? 'reminders';
