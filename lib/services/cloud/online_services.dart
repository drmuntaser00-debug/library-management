import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../data/repositories/settings_repository.dart';

/// الخدمات اللي محتاجة نت. السيرفر المحلي هو الأصل: الحسابات والدخول وكل
/// السجلات والبيع والعيادة شغالين من غير نت، ودي بس اللي بتقف لو النت قطع
/// وبترجع لوحدها.
class OnlineServices {
  OnlineServices._();

  /// الربط بالسحابة: نسخة احتياطية أونلاين ومزامنة الفروع. مقفول افتراضيًا.
  static const String kCloudSync = 'online_cloud_sync';

  /// بيتغير لما المدير يشغّل أو يقفل خدمة.
  static final ValueNotifier<int> changed = ValueNotifier<int>(0);

  static Future<bool> cloudSyncOn(SettingsRepository settings) => settings.getBool(kCloudSync, fallback: false);

  static Future<void> setCloudSync(SettingsRepository settings, bool on) async {
    await settings.setValue(kCloudSync, on ? 'true' : 'false');
    changed.value++;
  }

  /// فيه نت دلوقتي؟ (سؤال سريع من غير ما يأثر على الشغل).
  static Future<bool> internetAvailable({Duration timeout = const Duration(seconds: 3)}) async {
    try {
      final result = await InternetAddress.lookup('cloud.appwrite.io').timeout(timeout);
      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }
}
