import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../l10n/reminder_strings.dart';
import '../l10n/saas_strings.dart';
import 'notifications/alerts_tab.dart';
import 'reminders/reminder_settings_tab.dart';
import 'reminders/reminders_tab.dart';

/// مركز الإشعارات: التنبيهات الذكية + التذكيرات المجدولة + الإعدادات.
class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final index = initialTab < 0 ? 0 : (initialTab > 2 ? 2 : initialTab);
    return DefaultTabController(
      length: 3,
      initialIndex: index,
      child: Scaffold(
        appBar: AppBar(
          title: Text(saasText(strings, 'notifications_title')),
          bottom: TabBar(
            tabs: <Widget>[
              Tab(text: reminderText(strings, 'rem_tab_alerts')),
              Tab(text: reminderText(strings, 'rem_tab_reminders')),
              Tab(text: reminderText(strings, 'rem_tab_settings')),
            ],
          ),
        ),
        body: const TabBarView(
          children: <Widget>[
            AlertsTab(),
            RemindersTab(),
            ReminderSettingsTab(),
          ],
        ),
      ),
    );
  }
}
