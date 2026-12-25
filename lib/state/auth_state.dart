import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/data_exception.dart';
import '../data/repositories/auth_repository.dart';
import '../models/user.dart';
import '../services/sync/hub_client_mode.dart';
import '../services/sync/hub_login_flow.dart';

/// حالة تسجيل الدخول محلياً + جلسة موظف على سيرفر المدير.
class AuthState extends ChangeNotifier {
  AuthState(this._repository, {HubClientService? hubClientService})
      : _hubClientService = hubClientService;

  final AuthRepository _repository;
  final HubClientService? _hubClientService;

  static const String _sessionKey = 'session_user_id';
  static const String _sessionKindKey = 'session_kind';
  static const String _kindLocal = 'local';
  static const String _kindHub = 'hub';

  User? currentUser;
  bool isRestoring = false;
  bool isHubSession = false;

  void Function(User? user)? onUserChanged;

  void _notifyUserChanged() {
    onUserChanged?.call(currentUser);
  }

  Future<bool> isHubClientConfigured() async {
    final service = _hubClientService;
    if (service == null) return false;
    try {
      final config = await service.loadConfig();
      return config.isClient && config.isConfigured;
    } catch (_) {
      return false;
    }
  }

  Future<void> restoreSession() async {
    isRestoring = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      final kind = prefs.getString(_sessionKindKey);
      currentUser = null;
      isHubSession = false;
      if (kind == _kindHub) {
        final service = _hubClientService;
        final config = service == null ? null : await service.loadConfig();
        if (config != null && config.isClient && config.isConfigured) {
          currentUser = userFromHubSession(config.toSession());
          isHubSession = true;
        } else {
          await prefs.remove(_sessionKindKey);
        }
      }
      if (currentUser == null) {
        final id = prefs.getInt(_sessionKey);
        if (id != null) {
          final user = await _repository.getById(id);
          if (user != null && user.isActive) {
            currentUser = user;
            isHubSession = false;
          }
        }
      }
    } catch (_) {
      currentUser = null;
      isHubSession = false;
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
    isHubSession = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_sessionKey, user.id!);
    await prefs.setString(_sessionKindKey, _kindLocal);
    _notifyUserChanged();
    notifyListeners();
    return user;
  }

  Future<User> register({
    required String username,
    required String password,
    String? email,
    String? fullName,
  }) async {
    final hubConfigured = await isHubClientConfigured();
    if (hubConfigured) {
      throw const DataException('هذا الجهاز متصل بسيرفر المدير؛ سجّل الدخول بحساب من السيرفر');
    }
    final count = await _repository.countUsers();
    if (!LocalAuthPolicy.allowLocalFirstAdmin(
      hubClientConfigured: hubConfigured,
      localUserCount: count,
    )) {
      throw const DataException('التسجيل مغلق؛ الحسابات الجديدة تُضاف من شاشة إدارة المستخدمين');
    }
    final user = await _repository.createUser(
      username: username,
      password: password,
      email: email,
      fullName: fullName,
      role: UserRole.superAdmin,
    );
    currentUser = user;
    isHubSession = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_sessionKey, user.id!);
    await prefs.setString(_sessionKindKey, _kindLocal);
    _notifyUserChanged();
    notifyListeners();
    return user;
  }

  /// المدير غيّر الشاشات المسموحة للموظف ده من السيرفر: طبّقها فوراً.
  void applyHubAccess(List<String>? allowedScreens) {
    final user = currentUser;
    if (user == null || !isHubSession) return;
    currentUser = allowedScreens == null
        ? user.copyWith(clearAllowedScreens: true)
        : user.copyWith(allowedScreens: allowedScreens.toSet());
    _notifyUserChanged();
    notifyListeners();
  }

  /// إعادة قراءة المستخدم الحالي من القاعدة المحلية (بعد ما المدير يعدّل صلاحياته).
  Future<void> reloadLocalUser() async {
    final user = currentUser;
    final id = user?.id;
    if (user == null || isHubSession || id == null) return;
    final fresh = await _repository.getById(id);
    if (fresh == null) return;
    currentUser = fresh;
    _notifyUserChanged();
    notifyListeners();
  }

  Future<void> signInWithHubSession(HubClientSession session) async {
    final user = userFromHubSession(session);
    currentUser = user;
    isHubSession = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionKey);
    await prefs.setString(_sessionKindKey, _kindHub);
    _notifyUserChanged();
    notifyListeners();
  }

  Future<void> signInWithUser(User user) async {
    currentUser = user;
    isHubSession = false;
    final prefs = await SharedPreferences.getInstance();
    if (user.id != null) await prefs.setInt(_sessionKey, user.id!);
    await prefs.setString(_sessionKindKey, _kindLocal);
    _notifyUserChanged();
    notifyListeners();
  }

  Future<void> logout() async {
    currentUser = null;
    isHubSession = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionKey);
    await prefs.remove(_sessionKindKey);
    _notifyUserChanged();
    notifyListeners();
  }

  Future<void> refreshCurrentUser() async {
    if (isHubSession) return;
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
