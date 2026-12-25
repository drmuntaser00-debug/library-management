import 'package:flutter/foundation.dart'
    show TargetPlatform, ValueNotifier, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';

/// اختصار «تسجيل الحضور» من برّه التطبيق (اختصار الشاشة الرئيسية على أندرويد).
/// MainActivity تبعت الأمر من ناحية أندرويد، والصفحة الرئيسية تستنّاه وتستهلكه مرة واحدة.
class AttendanceShortcut {
  AttendanceShortcut._();

  static const MethodChannel _channel =
      MethodChannel('pally/library_management/quick_actions');

  static const String actionAttendance = 'attendance';

  /// آخر أمر وصل من الاختصار ولسه ما اتستهلكش.
  static final ValueNotifier<String?> pendingAction = ValueNotifier<String?>(null);

  static bool _initialized = false;

  static Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    _channel.setMethodCallHandler((MethodCall call) async {
      if (call.method == 'onShortcut') {
        final action = call.arguments;
        if (action is String && action.isNotEmpty) {
          pendingAction.value = action;
        }
      }
      return null;
    });
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final action = await _channel.invokeMethod<String>('takeInitialAction');
      if (action != null && action.isNotEmpty && pendingAction.value == null) {
        pendingAction.value = action;
      }
    } catch (_) {
      // المنصة مش أندرويد أو مفيش اختصار — مفيش حاجة تتعمل.
    }
  }

  /// ياخد الأمر المعلّق مرة واحدة (أو null لو مفيش).
  static String? takePending() {
    final action = pendingAction.value;
    if (action != null) pendingAction.value = null;
    return action;
  }
}
