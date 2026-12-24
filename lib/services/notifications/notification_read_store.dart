import 'package:shared_preferences/shared_preferences.dart';

/// تخزين محلي لمعرّفات التنبيهات التي رآها المستخدم لحساب شارة غير المقروء.
class NotificationReadStore {
  NotificationReadStore._();

  static final NotificationReadStore instance = NotificationReadStore._();
  static const String _key = 'notifications_seen_ids_v1';
  static const int _maxIds = 200;

  Set<String> _seen = <String>{};
  bool _loaded = false;

  Future<void> _ensure() async {
    if (_loaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _seen = (prefs.getStringList(_key) ?? const <String>[]).toSet();
    } catch (_) {
      _seen = <String>{};
    }
    _loaded = true;
  }

  Future<Set<String>> seenIds() async {
    await _ensure();
    return Set<String>.from(_seen);
  }

  Future<void> markSeen(Iterable<String> ids) async {
    await _ensure();
    final before = _seen.length;
    _seen.addAll(ids);
    if (_seen.length > _maxIds) {
      final list = _seen.toList();
      _seen = list.sublist(list.length - _maxIds).toSet();
    }
    if (_seen.length == before) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_key, _seen.toList());
    } catch (_) {}
  }
}
