import 'dart:async';

import 'package:flutter/widgets.dart';

import 'app_events.dart';

/// خلط للشاشات: يعيد تحميل البيانات بعد أي تغيير بـ debounce قصير
/// ويلغي المؤقت والمستمع عند التدمير (بدون تسريب ذاكرة).
mixin LiveRefresh<T extends StatefulWidget> on State<T> {
  Timer? _liveDebounce;

  void onLiveDataChanged();

  void startLiveRefresh() {
    AppEvents.instance.addListener(_handleLiveEvent);
  }

  void stopLiveRefresh() {
    AppEvents.instance.removeListener(_handleLiveEvent);
    _liveDebounce?.cancel();
    _liveDebounce = null;
  }

  void _handleLiveEvent() {
    _liveDebounce?.cancel();
    _liveDebounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) onLiveDataChanged();
    });
  }
}
