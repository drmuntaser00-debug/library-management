import 'dart:io';

import 'package:package_info_plus/package_info_plus.dart';

/// بصمة شهادة التوقيع الأصلية (SHA-256)، بتتحط وقت البناء في CI.
/// لو حد فك ملف APK وعدّل فيه ووقّعه بمفتاح تاني، البصمة بتختلف والتطبيق بيقفل.
const String kExpectedAppSignature = String.fromEnvironment('APP_SIGNATURE_SHA256');

Future<bool> appIntegrityOk() async {
  if (!Platform.isAndroid || kExpectedAppSignature.trim().isEmpty) return true;
  try {
    final info = await PackageInfo.fromPlatform();
    final actual = info.buildSignature.replaceAll(':', '').trim().toUpperCase();
    return actual == kExpectedAppSignature.replaceAll(':', '').trim().toUpperCase();
  } catch (_) {
    return false;
  }
}
