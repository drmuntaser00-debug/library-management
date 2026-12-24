import 'package:flutter/foundation.dart';

/// ناقل تغييرات واحد: المستودعات تُشعر بعد أي كتابة، والشاشات تستمع وتحدّث
/// بياناتها فوراً دون سحب يدوي. نسخة واحدة مشتركة لكل التطبيق.
class AppEvents extends ChangeNotifier {
  AppEvents._();

  static final AppEvents instance = AppEvents._();

  int _revision = 0;
  int get revision => _revision;

  void notifyDataChanged([String? topic]) {
    _revision++;
    notifyListeners();
  }
}
