import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;

/// هل التطبيق شغّال على كمبيوتر مكتبي (ويندوز/لينكس/ماك)؟
bool get isDesktopPlatform =>
    !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

/// هل التطبيق نسخة ويندوز المكتبية (وضع السيرفر: شريط النظام + النافذة)؟
bool get isWindowsDesktopPlatform => !kIsWeb && Platform.isWindows;

/// هل الجهاز يدعم البصمة/الوجه (موبايل فقط)؟
bool get supportsBiometricAuth =>
    !kIsWeb && (Platform.isAndroid || Platform.isIOS);

/// هل ماسح الكاميرا (QR/باركود) متاح داخل التطبيق (موبايل فقط)؟
bool get supportsCameraScanner =>
    !kIsWeb && (Platform.isAndroid || Platform.isIOS);
