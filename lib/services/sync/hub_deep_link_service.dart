import 'dart:async';

import 'package:flutter/services.dart';

import 'hub_join_link.dart';

/// يستقبل روابط pallylm://hub?url=...&pin=... من أندرويد وآيفون
/// (التشغيل البارد عبر getInitialLink، والتشغيل الدافئ عبر onDeepLink).
class HubDeepLinkService {
  HubDeepLinkService._();

  static final HubDeepLinkService instance = HubDeepLinkService._();
  static const MethodChannel _channel = MethodChannel('pally/library_management/deep_link');

  final StreamController<HubJoinTarget> _controller = StreamController<HubJoinTarget>.broadcast();
  HubJoinTarget? _pending;
  bool _initialized = false;
  bool _uiReady = false;

  Stream<HubJoinTarget> get links => _controller.stream;
  bool get uiReady => _uiReady;

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onDeepLink') {
        final raw = call.arguments;
        if (raw is String && raw.isNotEmpty) _ingest(raw);
        try {
          await _channel.invokeMethod<void>('clearPending');
        } catch (_) {}
      }
      return null;
    });
    String? initial;
    for (var attempt = 0; attempt < 3 && initial == null; attempt++) {
      try {
        initial = await _channel.invokeMethod<String>('getInitialLink');
      } on MissingPluginException {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      } catch (_) {
        break;
      }
    }
    if (initial != null && initial.isNotEmpty) _ingest(initial);
  }

  void _ingest(String raw) {
    final target = parseHubJoinLink(raw);
    if (target == null) return;
    _pending = target;
    if (_controller.hasListener) {
      _controller.add(target);
    }
  }

  /// يأخذ آخر رابط ربط معلّق (مرة واحدة).
  HubJoinTarget? takePending() {
    final target = _pending;
    _pending = null;
    return target;
  }

  /// تتنادى بعد ما التطبيق يخلص شاشة البداية ويبقى جاهز يستقبل الشاشات.
  void markUiReady() {
    _uiReady = true;
  }
}
