import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// إشعارات النظام المحلية (أندرويد/آيفون) لطلب جديد أو نقص مخزون.
class LocalNotificationService {
  LocalNotificationService._();

  static final LocalNotificationService instance = LocalNotificationService._();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  int _nextId = 1000;

  bool get isSupported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  Future<void> init() async {
    if (_ready || !isSupported) return;
    try {
      const android = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwin = DarwinInitializationSettings();
      await _plugin.initialize(
        const InitializationSettings(android: android, iOS: darwin),
      );
      _ready = true;
    } catch (_) {
      _ready = false;
    }
  }

  Future<void> _requestPermission() async {
    try {
      if (Platform.isAndroid) {
        final android = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        await android?.requestNotificationsPermission();
      } else if (Platform.isIOS) {
        final ios = _plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        await ios?.requestPermissions(alert: true, badge: true, sound: true);
      }
    } catch (_) {}
  }

  Future<void> showNewOrder({required String title, required String body}) =>
      _show(title, body, high: true);

  Future<void> showLowStock({required String title, required String body}) =>
      _show(title, body, high: false);

  Future<void> _show(String title, String body, {required bool high}) async {
    if (!_ready) {
      await init();
      if (!_ready) return;
    }
    try {
      await _requestPermission();
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          'erp_alerts',
          'ERP alerts',
          channelDescription: 'New orders and stock alerts',
          importance: high ? Importance.high : Importance.defaultImportance,
          priority: high ? Priority.high : Priority.defaultPriority,
        ),
        iOS: const DarwinNotificationDetails(),
      );
      await _plugin.show(_nextId++, title, body, details);
    } catch (_) {}
  }
}
