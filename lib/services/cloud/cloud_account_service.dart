import 'dart:async';
import 'dart:convert';

import 'package:appwrite/appwrite.dart';
import 'package:appwrite/models.dart' as models;
import 'package:flutter/foundation.dart';

import '../../data/repositories/settings_repository.dart';
import '../sync/sync_service.dart';
import 'cloud_config.dart';
import 'cloud_remote_data_source.dart';

/// حالة اشتراك المحل في المنصة.
class TenantPlan {
  const TenantPlan({
    required this.plan,
    required this.status,
    this.expiresAt,
    this.isTrial = false,
  });

  final String plan;
  final String status;
  final DateTime? expiresAt;
  final bool isTrial;

  bool get isActive {
    if (status != 'active' && status != 'trial') return false;
    final expires = expiresAt;
    return expires == null || expires.isAfter(DateTime.now());
  }

  int? get daysLeft {
    final expires = expiresAt;
    if (expires == null) return null;
    final days = expires.difference(DateTime.now()).inHours / 24;
    return days <= 0 ? 0 : days.ceil();
  }
}

/// مخزن الصفوف على Appwrite (جدول sync_rows).
class AppwriteRowStore implements CloudRowStore {
  AppwriteRowStore(this._tables);

  final TablesDB _tables;

  @override
  Future<void> upsert({
    required String cloudId,
    required String tenant,
    required String table,
    required String rowId,
    required String dataJson,
    required bool deleted,
    required String changedAt,
  }) async {
    await _tables.upsertRow(
      databaseId: CloudConfig.databaseId,
      tableId: CloudConfig.syncTable,
      rowId: cloudId,
      data: <String, dynamic>{
        'tenant': tenant,
        'tbl': table,
        'row_id': rowId,
        'data': dataJson,
        'deleted': deleted,
        'changed_at': changedAt,
      },
      permissions: <String>[
        Permission.read(Role.team(tenant)),
        Permission.update(Role.team(tenant)),
        Permission.delete(Role.team(tenant, 'owner')),
      ],
    );
  }

  @override
  Future<CloudRowPage> listChanged({
    required String tenant,
    required String since,
    String? cursor,
    int limit = 100,
  }) async {
    final result = await _tables.listRows(
      databaseId: CloudConfig.databaseId,
      tableId: CloudConfig.syncTable,
      queries: <String>[
        Query.equal('tenant', tenant),
        Query.greaterThanEqual(r'$updatedAt', since),
        Query.orderAsc(r'$updatedAt'),
        Query.orderAsc(r'$id'),
        Query.limit(limit),
        if (cursor != null) Query.cursorAfter(cursor),
      ],
    );
    final rows = <CloudRow>[];
    for (final row in result.rows) {
      final data = row.data;
      Map<String, dynamic> decoded = <String, dynamic>{};
      try {
        final parsed = jsonDecode('${data['data'] ?? '{}'}');
        if (parsed is Map) decoded = Map<String, dynamic>.from(parsed);
      } catch (_) {}
      rows.add(CloudRow(
        id: row.$id,
        table: '${data['tbl'] ?? ''}',
        rowId: '${data['row_id'] ?? ''}',
        data: decoded,
        deleted: data['deleted'] == true,
        changedAt: '${data['changed_at'] ?? row.$updatedAt}',
        serverUpdatedAt: row.$updatedAt,
      ));
    }
    return CloudRowPage(rows, hasMore: result.rows.length >= limit);
  }
}

/// حساب المحل الأونلاين: تسجيل/دخول صاحب المحل، فريق المحل (المستأجر)،
/// نوع النشاط، الاشتراك، ومصدر المزامنة السحابية.
class CloudAccountService extends ChangeNotifier {
  CloudAccountService({required SettingsRepository settingsRepository, Client? client})
      : _settings = settingsRepository,
        _client = client ??
            (Client()
              ..setEndpoint(CloudConfig.endpoint)
              ..setProject(CloudConfig.projectId)) {
    _account = Account(_client);
    _teams = Teams(_client);
    _tables = TablesDB(_client);
  }

  static const String kTeamId = 'cloud_team_id';
  static const String kTeamName = 'cloud_team_name';
  static const String kEmail = 'cloud_email';

  final SettingsRepository _settings;
  final Client _client;
  late final Account _account;
  late final Teams _teams;
  late final TablesDB _tables;

  models.User? _user;
  String _teamId = '';
  String _teamName = '';
  String _business = '';
  DateTime? _teamCreatedAt;
  TenantPlan? _plan;
  bool _busy = false;
  String? _lastError;
  Timer? _autoSync;

  models.User? get user => _user;
  bool get isSignedIn => _user != null && _teamId.isNotEmpty;
  String get teamId => _teamId;
  String get teamName => _teamName;
  String get business => _business;
  TenantPlan? get plan => _plan;
  bool get busy => _busy;
  String? get lastError => _lastError;

  /// مصدر المزامنة السحابية لو صاحب المحل داخل، وإلا null.
  RemoteDataSource? remoteDataSource() {
    if (!isSignedIn) return null;
    return CloudRemoteDataSource(
      store: AppwriteRowStore(_tables),
      tenant: _teamId,
      settingsRepository: _settings,
    );
  }

  /// استرجاع الجلسة المحفوظة عند فتح التطبيق (من غير إنترنت ما بيعملش حاجة).
  Future<void> restore() async {
    _teamId = await _settings.getString(kTeamId, fallback: '');
    _teamName = await _settings.getString(kTeamName, fallback: '');
    try {
      _user = await _account.get();
      await _loadTeam();
    } catch (_) {
      // أوفلاين أو الجلسة خلصت: نفضل شغالين محلياً.
    }
    notifyListeners();
  }

  Future<void> signUp({
    required String storeName,
    required String business,
    required String name,
    required String email,
    required String password,
  }) async {
    await _run(() async {
      await _account.create(
        userId: ID.unique(),
        email: email.trim(),
        password: password,
        name: name.trim().isEmpty ? null : name.trim(),
      );
      await _account.createEmailPasswordSession(email: email.trim(), password: password);
      _user = await _account.get();
      final team = await _teams.create(
        teamId: ID.unique(),
        name: storeName.trim(),
        roles: <String>['owner'],
      );
      await _teams.updatePrefs(teamId: team.$id, prefs: <String, dynamic>{'business': business});
      await _settings.setValue(kEmail, email.trim());
      await _selectTeam(team);
      _business = business;
    });
  }

  Future<void> signIn({required String email, required String password}) async {
    await _run(() async {
      await _account.createEmailPasswordSession(email: email.trim(), password: password);
      _user = await _account.get();
      await _settings.setValue(kEmail, email.trim());
      await _loadTeam();
      if (_teamId.isEmpty) throw const CloudAccountException('NO_STORE');
    });
  }

  Future<void> signOut() async {
    await _run(() async {
      stopAutoSync();
      try {
        await _account.deleteSession(sessionId: 'current');
      } catch (_) {}
      _user = null;
      _teamId = '';
      _teamName = '';
      _plan = null;
      await _settings.setValues(<String, String>{kTeamId: '', kTeamName: ''});
    });
  }

  /// تغيير نوع النشاط للمحل كله (صاحب المحل بس).
  Future<void> updateBusiness(String business) async {
    if (!isSignedIn) return;
    try {
      await _teams.updatePrefs(teamId: _teamId, prefs: <String, dynamic>{'business': business});
      _business = business;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> refreshPlan() async {
    if (!isSignedIn) return;
    try {
      final row = await _tables.getRow(
        databaseId: CloudConfig.databaseId,
        tableId: CloudConfig.plansTable,
        rowId: _teamId,
      );
      _plan = TenantPlan(
        plan: '${row.data['plan'] ?? 'basic'}',
        status: '${row.data['status'] ?? 'active'}',
        expiresAt: DateTime.tryParse('${row.data['expires_at'] ?? ''}'),
      );
    } on AppwriteException catch (e) {
      if (e.code == 404) {
        // لسه ما اشتركش: تجربة مجانية من يوم إنشاء المحل.
        final start = _teamCreatedAt ?? DateTime.now();
        _plan = TenantPlan(
          plan: 'trial',
          status: 'trial',
          isTrial: true,
          expiresAt: start.add(const Duration(days: CloudConfig.trialDays)),
        );
      }
    } catch (_) {}
    notifyListeners();
  }

  /// مزامنة تلقائية كل شوية طول ما المحل داخل.
  void startAutoSync(Future<void> Function() sync) {
    stopAutoSync();
    if (!isSignedIn) return;
    _autoSync = Timer.periodic(CloudConfig.autoSyncInterval, (_) {
      if (isSignedIn) sync();
    });
  }

  void stopAutoSync() {
    _autoSync?.cancel();
    _autoSync = null;
  }

  Future<void> _loadTeam() async {
    final saved = _teamId;
    final list = await _teams.list();
    if (list.teams.isEmpty) {
      _teamId = '';
      return;
    }
    models.Team team = list.teams.first;
    for (final t in list.teams) {
      if (t.$id == saved) team = t;
    }
    await _selectTeam(team);
  }

  Future<void> _selectTeam(models.Team team) async {
    _teamId = team.$id;
    _teamName = team.name;
    _teamCreatedAt = DateTime.tryParse(team.$createdAt);
    final prefs = team.prefs.data;
    _business = '${prefs['business'] ?? ''}';
    await _settings.setValues(<String, String>{kTeamId: _teamId, kTeamName: _teamName});
    await refreshPlan();
  }

  Future<void> _run(Future<void> Function() body) async {
    _busy = true;
    _lastError = null;
    notifyListeners();
    try {
      await body();
    } on AppwriteException catch (e) {
      _lastError = cloudErrorCode(e);
      rethrow;
    } on CloudAccountException catch (e) {
      _lastError = e.code;
      rethrow;
    } catch (e) {
      _lastError = 'OFFLINE';
      rethrow;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    stopAutoSync();
    super.dispose();
  }
}

class CloudAccountException implements Exception {
  const CloudAccountException(this.code);
  final String code;
  @override
  String toString() => code;
}

/// كود مفهوم من خطأ Appwrite.
String cloudErrorCode(AppwriteException e) {
  switch (e.type) {
    case 'user_already_exists':
      return 'EMAIL_TAKEN';
    case 'user_invalid_credentials':
      return 'BAD_CREDENTIALS';
    case 'password_recently_used':
    case 'password_personal_data':
    case 'general_argument_invalid':
      return 'WEAK_PASSWORD';
    case 'general_rate_limit_exceeded':
      return 'RATE_LIMITED';
  }
  if (e.code == null || e.code == 0) return 'OFFLINE';
  if (e.code == 401) return 'BAD_CREDENTIALS';
  return 'CLOUD_ERROR';
}
