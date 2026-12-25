import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../reminders/reminder_models.dart';
import '../reminders/reminder_settings_store.dart';
import '../../l10n/ui_strings.dart';

/// إشعارات النظام المحلية (أندرويد/آيفون): إشعارات فورية وإشعارات مجدولة.
/// كل الإشعارات محلية بالكامل ولا تحتاج إنترنت أو خدمة دفع.
class LocalNotificationService {
  LocalNotificationService._();

  static final LocalNotificationService instance = LocalNotificationService._();

  static const String alertsChannelId = 'erp_alerts';
  static const String remindersChannelId = 'erp_reminders';
  static const String silentChannelId = 'erp_reminders_silent';

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  int _nextId = 9000;
  String? _pendingPayload;

  /// يُستدعى عند الضغط على إشعار (أو عند فتح التطبيق منه).
  void Function(String payload)? onNotificationTap;

  bool get isSupported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  Future<void> init() async {
    if (_ready || !isSupported) return;
    try {
      tzdata.initializeTimeZones();
      const android = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwin = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      await _plugin.initialize(
        const InitializationSettings(android: android, iOS: darwin),
        onDidReceiveNotificationResponse: _handleResponse,
      );
      await _ensureChannels();
      _ready = true;
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch != null && launch.didNotificationLaunchApp) {
        final payload = launch.notificationResponse?.payload;
        if (payload != null && payload.isNotEmpty) {
          _pendingPayload = payload;
        }
      }
    } catch (_) {
      _ready = false;
    }
  }

  void _handleResponse(NotificationResponse response) {
    final payload = response.payload;
    if (payload == null || payload.isEmpty) return;
    final callback = onNotificationTap;
    if (callback != null) {
      callback(payload);
    } else {
      _pendingPayload = payload;
    }
  }

  /// يحفظ حمولة إشعار لم يكن الملاح جاهزاً عند الضغط عليها.
  void rememberPendingPayload(String payload) {
    _pendingPayload = payload;
  }

  /// حمولة الإشعار الذي فتح التطبيق (إن وجدت) ثم تُمسح.
  String? takePendingPayload() {
    final payload = _pendingPayload;
    _pendingPayload = null;
    return payload;
  }

  Future<void> _ensureChannels() async {
    if (!Platform.isAndroid) return;
    final android = _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return;
    await android.createNotificationChannel(
      AndroidNotificationChannel(
        alertsChannelId,
        'ERP alerts',
        description: 'New orders and stock alerts',
        importance: Importance.high,
      ),
    );
    await android.createNotificationChannel(
      AndroidNotificationChannel(
        remindersChannelId,
        tr('notif_reminders'),
        description: 'Scheduled reminders',
        importance: Importance.high,
      ),
    );
    await android.createNotificationChannel(
      AndroidNotificationChannel(
        silentChannelId,
        tr('notif_silent'),
        description: 'Reminders during quiet hours',
        importance: Importance.defaultImportance,
        playSound: false,
        enableVibration: false,
      ),
    );
  }

  /// يطلب صلاحية الإشعارات من النظام ويرجع هل تم منحها.
  Future<bool> requestPermissions() async {
    if (!_ready) await init();
    if (!_ready) return false;
    try {
      if (Platform.isAndroid) {
        final android = _plugin
            .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
        final granted = await android?.requestNotificationsPermission();
        return granted ?? true;
      }
      if (Platform.isIOS) {
        final ios = _plugin
            .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
        final granted = await ios?.requestPermissions(alert: true, badge: true, sound: true);
        return granted ?? false;
      }
    } catch (_) {}
    return false;
  }

  /// هل الإشعارات مفعّلة حالياً على مستوى النظام؟
  Future<bool> areNotificationsEnabled() async {
    if (!_ready) await init();
    if (!_ready) return false;
    try {
      if (Platform.isAndroid) {
        final android = _plugin
            .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
        return await android?.areNotificationsEnabled() ?? false;
      }
      if (Platform.isIOS) return true;
    } catch (_) {}
    return false;
  }

  NotificationDetails _details({required bool silent, required bool high}) {
    if (silent) {
      return NotificationDetails(
        android: AndroidNotificationDetails(
          silentChannelId,
          tr('notif_silent'),
          channelDescription: 'Reminders during quiet hours',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          playSound: false,
          enableVibration: false,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: false,
        ),
      );
    }
    return NotificationDetails(
      android: AndroidNotificationDetails(
        remindersChannelId,
        tr('notif_reminders'),
        channelDescription: 'Scheduled reminders',
        importance: high ? Importance.high : Importance.defaultImportance,
        priority: high ? Priority.high : Priority.defaultPriority,
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );
  }

  /// يجدول إشعاراً لوقت محدد مسبقاً (مرة واحدة).
  Future<bool> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime fireAt,
    String? payload,
    bool silent = false,
    bool high = true,
  }) async {
    if (!_ready) await init();
    if (!_ready) return false;
    try {
      final when = tz.TZDateTime.from(fireAt.toUtc(), tz.UTC);
      await _plugin.zonedSchedule(
        id,
        title,
        body,
        when,
        _details(silent: silent, high: high),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: payload,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> cancel(int id) async {
    if (!_ready) await init();
    if (!_ready) return;
    try {
      await _plugin.cancel(id);
    } catch (_) {}
  }

  /// يعرض إشعاراً فورياً.
  Future<void> showNow({
    required String title,
    required String body,
    String? payload,
    bool high = true,
  }) async {
    if (!_ready) await init();
    if (!_ready) return;
    try {
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          alertsChannelId,
          'ERP alerts',
          channelDescription: 'New orders and stock alerts',
          importance: high ? Importance.high : Importance.defaultImportance,
          priority: high ? Priority.high : Priority.defaultPriority,
        ),
        iOS: const DarwinNotificationDetails(),
      );
      await _plugin.show(_nextId++, title, body, details, payload: payload);
    } catch (_) {}
  }

  Future<void> showNewOrder({required String title, required String body}) async {
    if (!ReminderSettingsStore.instance.current.isTypeEnabled(ReminderType.orders)) return;
    await showNow(title: title, body: body, payload: 'kitchen');
  }

  Future<void> showLowStock({required String title, required String body}) =>
      showNow(title: title, body: body, payload: 'inventory', high: false);
}
