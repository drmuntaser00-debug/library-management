import '../../models/user.dart';
import 'hub_client_mode.dart';

/// منفذ سيرفر الشبكة الافتراضي.
const int kDefaultHubPort = 8090;

String normalizeHubUrl(String? raw) {
  var text = (raw ?? '').trim();
  if (text.isEmpty) return '';
  final typedScheme = text.contains('://');
  if (!typedScheme) text = 'http://$text';
  var uri = Uri.tryParse(text);
  if (uri == null || uri.host.isEmpty) return '';
  // اللي كتب العنوان بس (زي 192.168.1.20) يقصد منفذ السيرفر الافتراضي 8090،
  // مش منفذ 80 بتاع المتصفح.
  if (!typedScheme && !uri.hasPort) uri = uri.replace(port: kDefaultHubPort);
  if (uri.scheme != 'http' && uri.scheme != 'https') return '';
  var path = uri.path.replaceAll(RegExp(r'/+$'), '');
  // لو المستخدم لصق رابط صفحة الربط /join?pin=... ناخد عنوان السيرفر بس.
  if (path.endsWith('/join')) {
    path = path.substring(0, path.length - '/join'.length);
    if (path == '/') path = '';
  }
  final base = Uri(
    scheme: uri.scheme,
    userInfo: uri.userInfo.isEmpty ? null : uri.userInfo,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: path,
  );
  return base.toString().replaceAll(RegExp(r'/+$'), '');
}

String hubLoginErrorKey(String? code) {
  switch ((code ?? '').trim()) {
    case 'HUB_URL_INVALID':
      return 'hub_login_err_invalid_url';
    case 'HUB_USERNAME_REQUIRED':
      return 'hub_login_missing_username';
    case 'HUB_PASSWORD_REQUIRED':
      return 'hub_login_missing_password';
    case 'HUB_AUTH_INVALID':
    case 'HUB_AUTH_401':
    case 'HUB_AUTH_403':
      return 'hub_login_err_wrong_credentials';
    case 'HUB_UNREACHABLE':
      return 'hub_login_err_unreachable';
    case 'MANAGER_SERVER_DEVICE_ONLY':
      return 'hub_login_err_manager_server_device_only';
    case 'MANAGER_DEVICE_MISMATCH':
      return 'hub_login_err_manager_device_mismatch';
    case 'MANAGER_DEVICE_ID_REQUIRED':
      return 'hub_login_err_manager_device_id_required';
    case 'SERVER_ACCOUNT_SERVER_DEVICE_ONLY':
      return 'hub_login_err_server_account_device_only';
    case 'RATE_LIMITED':
      return 'hub_login_err_rate_limited';
    case 'HUB_AUTH_BAD_RESPONSE':
    case 'HUB_AUTH_NO_TOKEN':
      return 'hub_login_err_bad_response';
    default:
      return 'hub_login_err_generic';
  }
}

class HubLoginOutcome {
  const HubLoginOutcome._({this.session, this.errorCode});

  const HubLoginOutcome.success(HubClientSession session) : this._(session: session);
  const HubLoginOutcome.failure(String code) : this._(errorCode: code);

  final HubClientSession? session;
  final String? errorCode;

  bool get isSuccess => session != null;
  String get errorKey => hubLoginErrorKey(errorCode);
}

typedef HubLoginCall = Future<HubClientSession> Function({
  required String hubUrl,
  required String username,
  required String password,
});

Future<HubLoginOutcome> attemptHubLogin({
  required String hubUrl,
  required String username,
  required String password,
  required HubLoginCall login,
}) async {
  final normalized = normalizeHubUrl(hubUrl);
  if (normalized.isEmpty) return const HubLoginOutcome.failure('HUB_URL_INVALID');
  final user = username.trim();
  if (user.isEmpty) return const HubLoginOutcome.failure('HUB_USERNAME_REQUIRED');
  if (password.isEmpty) return const HubLoginOutcome.failure('HUB_PASSWORD_REQUIRED');
  try {
    final session = await login(hubUrl: normalized, username: user, password: password);
    return HubLoginOutcome.success(session);
  } on HubAuthException catch (e) {
    return HubLoginOutcome.failure(e.message);
  } catch (_) {
    return const HubLoginOutcome.failure('HUB_UNREACHABLE');
  }
}

User userFromHubSession(HubClientSession session) {
  final now = DateTime.now();
  final jobTitle = session.jobTitle.trim();
  final fullName = session.displayName.trim();
  return User(
    id: null,
    username: session.username.trim(),
    fullName: fullName.isEmpty ? session.username.trim() : fullName,
    passwordHash: '',
    passwordSalt: '',
    role: UserRole.fromString(session.role),
    jobTitle: jobTitle.isEmpty ? null : jobTitle,
    branchId: session.branchId,
    allowedScreens: session.allowedScreens?.toSet(),
    isActive: true,
    createdAt: now,
    updatedAt: now,
  );
}

class LocalAuthPolicy {
  LocalAuthPolicy._();

  static bool allowLocalFirstAdmin({
    required bool hubClientConfigured,
    required int localUserCount,
  }) =>
      !hubClientConfigured && localUserCount == 0;

  static bool allowLocalSignup({
    required bool hubClientConfigured,
    required int localUserCount,
  }) =>
      allowLocalFirstAdmin(
        hubClientConfigured: hubClientConfigured,
        localUserCount: localUserCount,
      );

  static bool showLocalLogin({
    required bool hubClientConfigured,
    required int localUserCount,
  }) =>
      localUserCount > 0;
}
