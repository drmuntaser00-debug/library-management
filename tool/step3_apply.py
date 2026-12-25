#!/usr/bin/env python3
# Temp script: applies step3 patches to existing files (ran from temp workflow).
import pathlib

ROOT = pathlib.Path('.')


def patch(path, pairs):
    p = ROOT / path
    text = p.read_text(encoding='utf-8')
    for old, new in pairs:
        count = text.count(old)
        if count != 1:
            raise SystemExit(f'{path}: anchor count={count} for {old[:80]!r}')
        text = text.replace(old, new, 1)
    p.write_text(text, encoding='utf-8')


# A) LanSyncHub: network allowlist + manager device binding
patch('lib/services/sync/lan_sync_hub.dart', [
    ("""import '../lan/lan_order_server.dart';
import '../security/password_hasher.dart';
""",
     """import '../lan/lan_order_server.dart';
import '../network/network_access_policy.dart';
import '../security/password_hasher.dart';
import 'manager_device_binding.dart';
"""),
    ("""    final requested = deviceId.trim();
    if (requested.isEmpty) return true;
    return requested == _deviceId;
  }
""",
     """    final requested = deviceId.trim();
    if (requested.isEmpty) return true;
    return requested == _deviceId;
  }

  /// هل عنوان العميل مسموح بالوصول للسيرفر؟ (شبكة محلية خاصة افتراضياً،
  /// أو النطاقات المحددة في إعدادات «الأجهزة المسموحة»).
  Future<bool> isNetworkAllowed(String remoteAddress) async {
    try {
      final allowlist = await _settingsRepository.getString(
        NetworkAccessPolicy.settingKey,
        fallback: '',
      );
      return NetworkAccessPolicy.isAllowed(remoteAddress, allowlist: allowlist);
    } catch (_) {
      return NetworkAccessPolicy.isAllowed(remoteAddress);
    }
  }
"""),
    ("""  Future<void> _handle(HttpRequest request) async {
    try {
      final path = request.uri.path;
      if ((path == '/join' || path == '/join/') && request.method == 'GET') {
""",
     """  Future<void> _handle(HttpRequest request) async {
    try {
      final path = request.uri.path;
      final remoteIpCheck = request.connectionInfo?.remoteAddress.address ?? '';
      if (!await isNetworkAllowed(remoteIpCheck)) {
        await _audit(
          request,
          'rejected_network',
          'network not allowed ${SyncValidator.sanitizeText(remoteIpCheck)}',
        );
        await _writeJson(request, 403, <String, dynamic>{'error': 'NETWORK_NOT_ALLOWED'});
        return;
      }
      if ((path == '/join' || path == '/join/') && request.method == 'GET') {
"""),
    ("""    final verdict = HubAccessPolicy.decideForUser(
      username: trimmed,
      role: role,
      fromServerDevice: onServerDevice,
    );
    if (verdict != HubLoginVerdict.allowed) {
      throw HubLoginRejected(HubAccessPolicy.errorCode(verdict));
    }
    final hash = (row['password_hash'] as String?) ?? '';
    final salt = (row['password_salt'] as String?) ?? '';
    if (hash.isEmpty || !PasswordHasher.verify(password, salt, hash)) return null;
""",
     """    final hash = (row['password_hash'] as String?) ?? '';
    final salt = (row['password_salt'] as String?) ?? '';
    if (hash.isEmpty || !PasswordHasher.verify(password, salt, hash)) return null;
    // حسابات المدير (غير حساب السيرفر) تتقيد بجهاز واحد غير جهاز السيرفر:
    // أول دخول من جهاز يربط الجهاز، وأي جهاز تاني بيترفض.
    var managerDeviceAllowed = false;
    if (HubAccessPolicy.isManagerRole(role) &&
        !onServerDevice &&
        !HubServerAccount.isReservedUsername(trimmed)) {
      final decision = await ManagerDeviceBindingStore(_settingsRepository).checkAndBind(
        username: trimmed,
        deviceId: deviceId,
        deviceName: deviceName,
        now: now,
      );
      if (!decision.allowed) {
        throw HubLoginRejected(decision.code);
      }
      managerDeviceAllowed = true;
    }
    final verdict = HubAccessPolicy.decideForUser(
      username: trimmed,
      role: role,
      fromServerDevice: onServerDevice,
      managerDeviceAllowed: managerDeviceAllowed,
    );
    if (verdict != HubLoginVerdict.allowed) {
      throw HubLoginRejected(HubAccessPolicy.errorCode(verdict));
    }
"""),
])

# B) Relay server: network allowlist
patch('lib/services/relay/relay_server.dart', [
    ("""import '../lan/lan_order_server.dart';
import '../sync/hub_client_mode.dart';
""",
     """import '../lan/lan_order_server.dart';
import '../network/network_access_policy.dart';
import '../sync/hub_client_mode.dart';
"""),
    ("""  bool _deviceAllowed(_RelayAuth auth, String deviceId) {
    final session = auth.session;
    if (session == null || session.deviceId.isEmpty) return true;
    return deviceId.trim() == session.deviceId;
  }
""",
     """  bool _deviceAllowed(_RelayAuth auth, String deviceId) {
    final session = auth.session;
    if (session == null || session.deviceId.isEmpty) return true;
    return deviceId.trim() == session.deviceId;
  }

  Future<bool> _isNetworkAllowed(String remoteAddress) async {
    try {
      final allowlist = await _settingsRepository.getString(
        NetworkAccessPolicy.settingKey,
        fallback: '',
      );
      return NetworkAccessPolicy.isAllowed(remoteAddress, allowlist: allowlist);
    } catch (_) {
      return NetworkAccessPolicy.isAllowed(remoteAddress);
    }
  }
"""),
    ("""  Future<void> _handle(HttpRequest request) async {
    try {
      final path = request.uri.path;
      if (path == '/api/auth/login' && request.method == 'POST') {
""",
     """  Future<void> _handle(HttpRequest request) async {
    try {
      final path = request.uri.path;
      final remoteIpCheck = request.connectionInfo?.remoteAddress.address ?? '';
      if (!await _isNetworkAllowed(remoteIpCheck)) {
        await _writeJson(request, 403, <String, dynamic>{'error': 'NETWORK_NOT_ALLOWED'});
        return;
      }
      if (path == '/api/auth/login' && request.method == 'POST') {
"""),
])

# C) HubAccessPolicy: optional managerDeviceAllowed
patch('lib/services/sync/hub_access_policy.dart', [
    ("""  static HubLoginVerdict decide({
    required bool isServerAccount,
    required UserRole role,
    required bool fromServerDevice,
  }) {
    if (isServerAccount) {
      return fromServerDevice
          ? HubLoginVerdict.allowed
          : HubLoginVerdict.serverFromOtherDevice;
    }
    if (isManagerRole(role) && !fromServerDevice) {
      return HubLoginVerdict.managerFromOtherDevice;
    }
    return HubLoginVerdict.allowed;
  }

  static HubLoginVerdict decideForUser({
    required String? username,
    required UserRole role,
    required bool fromServerDevice,
  }) =>
      decide(
        isServerAccount: HubServerAccount.isReservedUsername(username),
        role: role,
        fromServerDevice: fromServerDevice,
      );
""",
     """  static HubLoginVerdict decide({
    required bool isServerAccount,
    required UserRole role,
    required bool fromServerDevice,
    bool managerDeviceAllowed = false,
  }) {
    if (isServerAccount) {
      return fromServerDevice
          ? HubLoginVerdict.allowed
          : HubLoginVerdict.serverFromOtherDevice;
    }
    if (isManagerRole(role) && !fromServerDevice && !managerDeviceAllowed) {
      return HubLoginVerdict.managerFromOtherDevice;
    }
    return HubLoginVerdict.allowed;
  }

  static HubLoginVerdict decideForUser({
    required String? username,
    required UserRole role,
    required bool fromServerDevice,
    bool managerDeviceAllowed = false,
  }) =>
      decide(
        isServerAccount: HubServerAccount.isReservedUsername(username),
        role: role,
        fromServerDevice: fromServerDevice,
        managerDeviceAllowed: managerDeviceAllowed,
      );
"""),
])

# D) HubSessionStore: revokeForUsername
patch('lib/services/sync/hub_session.dart', [
    ("""  int countForDevice(String deviceId) {
""",
     """  int revokeForUsername(String username) {
    final name = username.trim().toLowerCase();
    if (name.isEmpty) return 0;
    final tokens = _sessions.entries
        .where((entry) => entry.value.username.trim().toLowerCase() == name)
        .map((entry) => entry.key)
        .toList();
    for (final token in tokens) {
      _sessions.remove(token);
    }
    return tokens.length;
  }

  int countForDevice(String deviceId) {
"""),
])

# E) hub_login_flow error mapping
patch('lib/services/sync/hub_login_flow.dart', [
    ("""    case 'MANAGER_SERVER_DEVICE_ONLY':
      return 'hub_login_err_manager_server_device_only';
""",
     """    case 'MANAGER_SERVER_DEVICE_ONLY':
      return 'hub_login_err_manager_server_device_only';
    case 'MANAGER_DEVICE_MISMATCH':
      return 'hub_login_err_manager_device_mismatch';
    case 'MANAGER_DEVICE_ID_REQUIRED':
      return 'hub_login_err_manager_device_id_required';
"""),
])

# F) feature_strings: new login error messages
patch('lib/l10n/feature_strings.dart', [
    ("  'hub_login_err_manager_server_device_only': 'حساب المدير يدخل من جهاز السيرفر نفسه فقط. الموظفين يدخلوا من أي جهاز.',\n",
     "  'hub_login_err_manager_server_device_only': 'حساب المدير يدخل من جهاز السيرفر نفسه فقط. الموظفين يدخلوا من أي جهاز.',\n  'hub_login_err_manager_device_mismatch': 'حساب المدير ده مربوط بجهاز تاني. من شاشة «حساب المدير وربط الأجهزة» على تطبيق السيرفر اعمل «إعادة ربط» عشان تدخل من الجهاز ده.',\n  'hub_login_err_manager_device_id_required': 'تعذر التعرف على بصمة الجهاز — حدّث التطبيق وحاول تاني.',\n"),
    ("  'hub_login_err_manager_server_device_only': 'A manager account can only sign in on the server device itself. Staff sign in from any device.',\n",
     "  'hub_login_err_manager_server_device_only': 'A manager account can only sign in on the server device itself. Staff sign in from any device.',\n  'hub_login_err_manager_device_mismatch': 'This manager account is bound to another device. Use Rebind in the server app Manager account screen to sign in from this device.',\n  'hub_login_err_manager_device_id_required': 'Could not read this device fingerprint — update the app and try again.',\n"),
])

# G) server_home_screen: entries for multi-network and manager account
patch('lib/screens/server/server_home_screen.dart', [
    ("""import '../../l10n/app_strings.dart';
import '../../l10n/lan_strings.dart';
import '../../l10n/relay_strings.dart';
""",
     """import '../../l10n/app_strings.dart';
import '../../l10n/lan_strings.dart';
import '../../l10n/manager_account_strings.dart';
import '../../l10n/multi_network_strings.dart';
import '../../l10n/relay_strings.dart';
"""),
    ("import '../../widgets/lan_settings_card.dart';\n",
     "import '../../widgets/app_card.dart';\nimport '../../widgets/lan_settings_card.dart';\n"),
    ("import '../backup_center_screen.dart';\n",
     "import '../backup_center_screen.dart';\nimport 'manager_account_screen.dart';\nimport 'multi_network_screen.dart';\n"),
    ("""        const SizedBox(height: AppSpacing.sm),
        const LanSettingsCard(),
        const SizedBox(height: AppSpacing.xxl),
""",
     """        const SizedBox(height: AppSpacing.sm),
        const LanSettingsCard(),
        const SizedBox(height: AppSpacing.xl),
        SectionHeader(
          title: multiNetworkText(strings, 'mn_title'),
          icon: Icons.lan_outlined,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          child: Column(
            children: <Widget>[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.lan_outlined),
                title: Text(
                  multiNetworkText(strings, 'mn_title'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(multiNetworkText(strings, 'mn_entry_desc')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const MultiNetworkScreen()),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.manage_accounts_outlined),
                title: Text(
                  managerAccountText(strings, 'mgr_title'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(managerAccountText(strings, 'mgr_desc')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const ManagerAccountScreen()),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),
"""),
])

# H) user_management_screen: hide manager role on client devices
patch('lib/screens/user_management_screen.dart', [
    ("import '../models/models.dart';\n",
     "import '../models/models.dart';\nimport '../services/sync/hub_client_mode.dart';\n"),
    ("""class _UserManagementScreenState extends State<UserManagementScreen> {
  bool _loading = true;
  List<User> _users = <User>[];
  List<Branch> _branches = <Branch>[];

  @override
  void initState() {
    super.initState();
    _load();
  }
""",
     """class _UserManagementScreenState extends State<UserManagementScreen> {
  bool _loading = true;
  bool _clientDevice = false;
  List<User> _users = <User>[];
  List<Branch> _branches = <Branch>[];

  @override
  void initState() {
    super.initState();
    _loadDeviceMode();
    _load();
  }

  /// هل الجهاز ده عميل مربوط بسيرفر؟ لو اه، حسابات المدير العام مش بتتعمل
  /// من هنا — بتتعمل من تطبيق «سيرفر الشبكة» بس.
  Future<void> _loadDeviceMode() async {
    try {
      final config = await context.read<HubClientService>().loadConfig();
      if (!mounted) return;
      setState(() => _clientDevice = config.isClient && config.isConfigured);
    } catch (_) {}
  }
"""),
    ("""    final unique = <UserRole>[];
    for (final role in roles) {
      if (!unique.contains(role)) unique.add(role);
    }
    return unique;
""",
     """    final unique = <UserRole>[];
    for (final role in roles) {
      if (_clientDevice && role.isGeneralManager) continue;
      if (!unique.contains(role)) unique.add(role);
    }
    return unique;
"""),
    ("""    return Column(
      children: <Widget>[
        Padding(
          padding: AppSpacing.pagePadding,
""",
     """    return Column(
      children: <Widget>[
        if (_clientDevice)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: colors.infoSurface.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              ),
              child: Text(
                'حسابات المدير العام تُنشأ من تطبيق «سيرفر الشبكة» — هنا للموظفين ومديري الفروع فقط.',
                style: TextStyle(color: colors.muted, fontSize: 12),
              ),
            ),
          ),
        Padding(
          padding: AppSpacing.pagePadding,
"""),
])

# I) hub_access_policy_test: managerDeviceAllowed
patch('test/hub_access_policy_test.dart', [
    ("    test('error codes are stable', () {\n",
     """    test('a manager bound to this device is allowed off the server device', () {
      expect(
        HubAccessPolicy.decide(
          isServerAccount: false,
          role: UserRole.admin,
          fromServerDevice: false,
          managerDeviceAllowed: true,
        ),
        HubLoginVerdict.allowed,
      );
      expect(
        HubAccessPolicy.decide(
          isServerAccount: true,
          role: UserRole.superAdmin,
          fromServerDevice: false,
          managerDeviceAllowed: true,
        ),
        HubLoginVerdict.serverFromOtherDevice,
      );
    });

    test('error codes are stable', () {
"""),
])

# J) hub_server_account_test: manager device binding flow
patch('test/hub_server_account_test.dart', [
    ("    test('manager accounts are blocked from other devices, staff are not', () async {\n",
     "    test('manager accounts bind one device, staff are not restricted', () async {\n"),
    ("""      await expectLater(
        hub.verifyLogin(
          username: 'boss',
          password: 'secret123',
          deviceId: 'dev-phone',
          fromServerDevice: false,
        ),
        throwsA(
          isA<HubLoginRejected>().having(
            (e) => e.code,
            'code',
            'MANAGER_SERVER_DEVICE_ONLY',
          ),
        ),
      );
      final staff = await hub.verifyLogin(
""",
     """      final bound = await hub.verifyLogin(
        username: 'boss',
        password: 'secret123',
        deviceId: 'dev-phone',
        deviceName: 'iPhone Manager',
        fromServerDevice: false,
      );
      expect(bound, isNotNull);
      expect(bound!.deviceId, 'dev-phone');
      await expectLater(
        hub.verifyLogin(
          username: 'boss',
          password: 'secret123',
          deviceId: 'dev-other',
          fromServerDevice: false,
        ),
        throwsA(
          isA<HubLoginRejected>().having(
            (e) => e.code,
            'code',
            'MANAGER_DEVICE_MISMATCH',
          ),
        ),
      );
      await expectLater(
        hub.verifyLogin(
          username: 'boss',
          password: 'secret123',
          deviceId: '',
          fromServerDevice: false,
        ),
        throwsA(
          isA<HubLoginRejected>().having(
            (e) => e.code,
            'code',
            'MANAGER_DEVICE_ID_REQUIRED',
          ),
        ),
      );
      final staff = await hub.verifyLogin(
"""),
])

print('step3 patch applied')
