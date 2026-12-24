import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/data_exception.dart';
import '../data/repositories/auth_repository.dart';
import '../models/user.dart';

/// حالة تسجيل الدخول محلياً (الجلسة محفوظة في SharedPreferences).
class AuthState extends ChangeNotifier {
  AuthState(this._repository);

  final AuthRepository _repository;

  static const String _sessionKey = 'session_user_id';

  User? currentUser;
  bool isRestoring = false;

  /// يُنادى عند تغيّر المستخدم الحالي حتى يضبط BranchState نطاق الفروع.
  void Function(User? user)? onUserChanged;

  void _notifyUserChanged() {
    onUserChanged?.call(currentUser);
  }

  Future<void> restoreSession() async {
    isRestoring = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      final id = prefs.getInt(_sessionKey);
      if (id != null) {
        final user = await _repository.getById(id);
        if (user != null && user.isActive) {
          currentUser = user;
        }
      }
    } catch (_) {
      currentUser = null;
    } finally {
      isRestoring = false;
      _notifyUserChanged();
      notifyListeners();
    }
  }

  Future<User> login(String username, String password) async {
    final user = await _repository.authenticate(username, password);
    if (user == null) {
      throw const DataException('اسم المستخدم أو كلمة المرور غير صحيحة، أو الحساب موقوف');
    }
    currentUser = user;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_sessionKey, user.id!);
    _notifyUserChanged();
    notifyListeners();
    return user;
  }

  /// أول مستخدم يُنشئ حساباً يصبح مسؤولاً عاماً، وما بعده مديرون.
  Future<User> register({
    required String username,
    required String password,
    String? email,
    String? fullName,
  }) async {
    final count = await _repository.countUsers();
    final role = count == 0 ? UserRole.superAdmin : UserRole.admin;
    final user = await _repository.createUser(
      username: username,
      password: password,
      email: email,
      fullName: fullName,
      role: role,
    );
    currentUser = user;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_sessionKey, user.id!);
    _notifyUserChanged();
    notifyListeners();
    return user;
  }

  /// تسجيل دخول مستخدم أعده المركز/المزامنة (وضع الموظف) بدون التحقق المحلي
  /// لأن كلمة المرور اتحققت على السيرفر.
  Future<void> signInWithUser(User user) async {
    currentUser = user;
    final prefs = await SharedPreferences.getInstance();
    if (user.id != null) await prefs.setInt(_sessionKey, user.id!);
    _notifyUserChanged();
    notifyListeners();
  }

  Future<void> logout() async {
    currentUser = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionKey);
    _notifyUserChanged();
    notifyListeners();
  }

  /// تحديث بيانات المستخدم الحالي بعد أي تعديل من شاشة الإدارة.
  Future<void> refreshCurrentUser() async {
    final id = currentUser?.id;
    if (id == null) return;
    final user = await _repository.getById(id);
    if (user != null) {
      currentUser = user;
      _notifyUserChanged();
      notifyListeners();
    }
  }
}
