import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/database/app_database.dart';
import '../../data/repositories/settings_repository.dart';
import '../../state/app_events.dart';
import '../backup/public_backup_service.dart';
import '../notifications/local_notification_service.dart';
import 'reminder_scheduler.dart';
import 'reminder_settings_store.dart';

/// يدير الفحص اليومي للتذكيرات: عند فتح التطبيق، وعند العودة إليه،
/// وعند تغير البيانات، وعلى مؤقت دوري كل 6 ساعات.
class ReminderCoordinator with WidgetsBindingObserver {
  ReminderCoordinator(this._database);

  final AppDatabase _database;

  static const String _permissionPromptedKey = 'reminder_permission_prompted';

  ReminderScheduler? _scheduler;
  Timer? _timer;
  Timer? _debounce;
  bool _busy = false;
  bool _notifying = false;

  ReminderScheduler get scheduler => _scheduler ??= ReminderScheduler(_database);

  void start() {
    WidgetsBinding.instance.addObserver(this);
    AppEvents.instance.addListener(_onDataChanged);
    _run();
    _timer = Timer.periodic(const Duration(hours: 6), (_) => _run());
  }

  void _onDataChanged() {
    if (_notifying) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 3), _run);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _run();
  }

  Future<void> _run() async {
    if (_busy) return;
    _busy = true;
    try {
      await ReminderSettingsStore.instance.load();
      final settings = ReminderSettingsStore.instance.current;
      await LocalNotificationService.instance.init();
      if (settings.systemNotifications) {
        final prefs = await SharedPreferences.getInstance();
        final prompted = prefs.getBool(_permissionPromptedKey) ?? false;
        if (!prompted) {
          await prefs.setBool(_permissionPromptedKey, true);
          await LocalNotificationService.instance.requestPermissions();
        }
      }
      await scheduler.reschedule();
      try {
        await PublicBackupService(
          appDatabase: _database,
          settingsRepository: SettingsRepository(_database),
        ).autoBackupIfDue();
      } catch (_) {}
      _notifying = true;
      AppEvents.instance.notifyDataChanged('reminders');
      _notifying = false;
    } catch (_) {
      _notifying = false;
    } finally {
      _busy = false;
    }
  }

  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppEvents.instance.removeListener(_onDataChanged);
    _timer?.cancel();
    _debounce?.cancel();
  }
}
