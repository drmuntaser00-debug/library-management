import 'package:shared_preferences/shared_preferences.dart';

import 'reminder_models.dart';

/// تخزين إعدادات التذكيرات محلياً في SharedPreferences مع ذاكرة مؤقتة.
class ReminderSettingsStore {
  ReminderSettingsStore._();

  static final ReminderSettingsStore instance = ReminderSettingsStore._();

  static const String storageKey = 'reminder_settings_v1';

  ReminderSettings _cache = const ReminderSettings();
  bool _loaded = false;

  ReminderSettings get current => _cache;
  bool get loaded => _loaded;

  Future<ReminderSettings> load({bool force = false}) async {
    if (_loaded && !force) return _cache;
    try {
      final prefs = await SharedPreferences.getInstance();
      _cache = ReminderSettings.decode(prefs.getString(storageKey));
    } catch (_) {
      _cache = const ReminderSettings();
    }
    _loaded = true;
    return _cache;
  }

  Future<ReminderSettings> save(ReminderSettings settings) async {
    _cache = settings;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(storageKey, settings.encode());
    } catch (_) {}
    return _cache;
  }
}
