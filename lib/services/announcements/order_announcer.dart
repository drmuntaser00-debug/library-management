import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import '../../l10n/ui_strings.dart';

/// إعلان أرقام الطلبات بصوت المسؤول (TTS) على سماعة الجهاز.
/// محمي بالكامل: أي خطأ في محرك الصوت لا يؤثر على البيع.
class OrderAnnouncer {
  OrderAnnouncer._();

  static final OrderAnnouncer instance = OrderAnnouncer._();

  final FlutterTts _tts = FlutterTts();
  bool _ready = false;
  bool _speaking = false;

  Future<void> _ensureReady() async {
    if (_ready) return;
    try {
      await _tts.setLanguage('ar-EG');
      await _tts.setSpeechRate(0.48);
      await _tts.setVolume(1.0);
      await _tts.awaitSpeakCompletion(true);
      _ready = true;
    } catch (_) {
      _ready = false;
    }
  }

  /// ينطق نصاً حراً (رسالة أو رقم طلب).
  Future<void> announce(String text) async {
    final clean = text.trim();
    if (clean.isEmpty || _speaking) return;
    await _ensureReady();
    if (!_ready) return;
    _speaking = true;
    try {
      await _tts.stop();
      await _tts.speak(clean);
    } catch (e) {
      if (kDebugMode) debugPrint('TTS failed: $e');
    } finally {
      _speaking = false;
    }
  }

  /// إعلان جاهزية طلب: «الطلب رقم INV-... جاهز».
  Future<void> announceOrderReady(String invoiceNumber) =>
      announce(tr('ann_ready', <String, Object>{'n': _spoken(invoiceNumber)}));

  /// إعلان طلب جديد في المطبخ.
  Future<void> announceNewOrder(String invoiceNumber) =>
      announce(tr('ann_new', <String, Object>{'n': _spoken(invoiceNumber)}));

  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }

  String _spoken(String invoice) =>
      invoice.replaceAll('-', ' ').replaceAll('INV ', '').replaceAll('ORD ', '').trim();
}
