import '../../data/repositories/settings_repository.dart';

/// مفاتيح إعدادات النسخة المكتبية (ويندوز): وضع السيرفر وشريط النظام.
class DesktopSettings {
  DesktopSettings(this._repository);

  final SettingsRepository _repository;

  static const String kStartWithWindows = 'desktop_start_with_windows';
  static const String kCloseToTray = 'desktop_close_to_tray';
  static const String kKeepWindowOpen = 'desktop_keep_window_open';

  Future<bool> startWithWindows() =>
      _repository.getBool(kStartWithWindows, fallback: false);
  Future<bool> closeToTray() =>
      _repository.getBool(kCloseToTray, fallback: true);
  Future<bool> keepWindowOpen() =>
      _repository.getBool(kKeepWindowOpen, fallback: true);

  Future<void> setStartWithWindows(bool value) =>
      _repository.setValue(kStartWithWindows, value ? '1' : '0');
  Future<void> setCloseToTray(bool value) =>
      _repository.setValue(kCloseToTray, value ? '1' : '0');
  Future<void> setKeepWindowOpen(bool value) =>
      _repository.setValue(kKeepWindowOpen, value ? '1' : '0');
}
