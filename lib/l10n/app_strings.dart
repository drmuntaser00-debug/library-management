import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'activity_strings.dart';
import 'nav_strings.dart';
import 'role_strings.dart';
import 'strings_ar.dart';
import 'strings_en.dart';

export 'strings_en.dart' show AppStringsEn;

/// كل نصوص الواجهة مجمعة هنا. لإضافة لغة جديدة: أضف ملف خريطة جديد
/// (مثل strings_fr.dart) وأضفه إلى supportedLocales وforLocale.
class AppStrings {
  const AppStrings(this._values);

  final Map<String, String> _values;

  /// نص المفتاح، أو المفتاح نفسه إذا لم يكن معرّفاً.
  String t(String key) =>
      _values[key] ??
      roleString(key, english: identical(this, AppStringsEn)) ??
      (identical(this, AppStringsEn) ? kNavStringsEn[key] : kNavStringsAr[key]) ??
      (identical(this, AppStringsEn) ? kActivityStringsEn[key] : kActivityStringsAr[key]) ??
      key;

  /// نص مع استبدال المتغيرات: f('hello', {'name': 'Ali'}) مع مفتاح "hello": "مرحباً {name}".
  String f(String key, [Map<String, Object> args = const <String, Object>{}]) {
    var text = t(key);
    args.forEach((name, value) {
      text = text.replaceAll('{$name}', '$value');
    });
    return text;
  }

  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en'),
  ];

  static String languageName(String code) => code == 'en' ? 'English' : 'العربية';
}

/// ربط [AppStrings] بنظام الترجمة في Flutter.
class AppLocalizations {
  AppLocalizations._();

  static const LocalizationsDelegate<AppStrings> delegate =
      _AppStringsDelegate();

  static AppStrings of(BuildContext context) =>
      Localizations.of<AppStrings>(context, AppStrings) ?? AppStringsAr;

  static AppStrings forLocale(Locale? locale) =>
      locale?.languageCode == 'en' ? AppStringsEn : AppStringsAr;
}

class _AppStringsDelegate extends LocalizationsDelegate<AppStrings> {
  const _AppStringsDelegate();

  @override
  bool isSupported(Locale locale) =>
      locale.languageCode == 'ar' || locale.languageCode == 'en';

  @override
  Future<AppStrings> load(Locale locale) =>
      SynchronousFuture<AppStrings>(AppLocalizations.forLocale(locale));

  @override
  bool shouldReload(LocalizationsDelegate<AppStrings> old) => false;
}

extension AppStringsX on BuildContext {
  AppStrings get s => AppLocalizations.of(this);
}
