import 'app_strings.dart';
import 'strings_ar.dart';
import 'strings_en.dart';

/// اللغة الحالية للأماكن اللي مافيهاش BuildContext (رسائل الأخطاء، أسماء
/// الأدوار، الملاحظات اللي بتتسجل). بتتحدث من MaterialApp لما المستخدم يغيّر اللغة.
class CurrentStrings {
  CurrentStrings._();

  static AppStrings value = AppStringsAr;

  static bool get isEnglish => identical(value, AppStringsEn);

  /// يختار النص حسب اللغة الحالية من خريطتين (عربي/إنجليزي) بنفس المفاتيح.
  static String pick(Map<String, String> ar, Map<String, String> en, String key,
      [Map<String, Object> args = const <String, Object>{}]) {
    var text = (isEnglish ? en[key] : ar[key]) ?? ar[key] ?? key;
    args.forEach((name, v) => text = text.replaceAll('{$name}', '$v'));
    return text;
  }
}
