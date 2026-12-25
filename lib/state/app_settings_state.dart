import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/verticals/business_template.dart';
import '../l10n/app_strings.dart';
import '../l10n/strings_en.dart';
import '../theme/app_palette.dart';

/// إعدادات العرض العامة: اللغة، نمط الثيم، لوحة الألوان، نوع النشاط.
/// تُحفظ في SharedPreferences وتُطبّق فوراً على كامل التطبيق.
class AppSettingsState extends ChangeNotifier {
  AppSettingsState(this._prefs);

  final SharedPreferences _prefs;

  static const String _kLocale = 'app_locale';
  static const String _kThemeMode = 'app_theme_mode';
  static const String _kPalette = 'app_palette';
  static const String _kBusiness = 'app_business_type';

  Locale _locale = const Locale('ar');
  ThemeMode _themeMode = ThemeMode.system;
  AppPalette _palette = AppPalette.indigo;
  BusinessTemplate _business = BusinessTemplate.library;
  bool _ready = false;

  Locale get locale => _locale;
  ThemeMode get themeMode => _themeMode;
  AppPalette get palette => _palette;
  BusinessTemplate get business => _business;
  bool get ready => _ready;
  String get languageCode => _locale.languageCode;

  void load() {
    _locale = Locale(_prefs.getString(_kLocale) ?? 'ar');
    _themeMode = _themeModeFromString(_prefs.getString(_kThemeMode));
    _palette = AppPalette.byId(_prefs.getString(_kPalette));
    _business = BusinessTemplate.byId(_prefs.getString(_kBusiness));
    _ready = true;
  }

  Future<void> setLocale(String languageCode) async {
    if (_locale.languageCode == languageCode) return;
    _locale = Locale(languageCode);
    await _prefs.setString(_kLocale, languageCode);
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    await _prefs.setString(_kThemeMode, _themeModeToString(mode));
    notifyListeners();
  }

  Future<void> setPalette(String paletteId) async {
    _palette = AppPalette.byId(paletteId);
    await _prefs.setString(_kPalette, _palette.id);
    notifyListeners();
  }

  Future<void> setBusiness(String businessId) async {
    _business = BusinessTemplate.byId(businessId);
    await _prefs.setString(_kBusiness, _business.id);
    notifyListeners();
  }

  /// نص مترجم مع مراعاة مصطلحات نوع النشاط المختار.
  String term(AppStrings strings, String key) {
    final override = identical(strings, AppStringsEn)
        ? _business.termOverridesEn[key]
        : _business.termOverrides[key];
    if (override != null) return override;
    return strings.t(key);
  }

  static ThemeMode _themeModeFromString(String? value) {
    switch (value) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  static String _themeModeToString(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'light';
      case ThemeMode.dark:
        return 'dark';
      case ThemeMode.system:
        return 'system';
    }
  }
}
