import '../l10n/data_error_strings.dart';

/// خطأ في البيانات بيظهر للمستخدم. [code] مفتاح ترجمة (أو نص قديم)، والرسالة
/// بتطلع باللغة الحالية للتطبيق.
class DataException implements Exception {
  const DataException(this.code, [this.args = const <String, Object>{}]);

  final String code;
  final Map<String, Object> args;

  String get message => dataErrorText(code, args);

  @override
  String toString() => message;
}
