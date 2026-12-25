import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../../data/database/app_database.dart';
import '../../data/repositories/settings_repository.dart';
import 'http_remote_data_source.dart';
import 'sync_config.dart';
import 'sync_service.dart';
import 'sync_tables.dart';

/// مزامنة كاملة تعتمد على جدول sync_outbox (الدفع) وسحب التغييرات من السيرفر
/// مع استراتيجية آخر تعديل يفوز (last-write-wins عن طريق updated_at).
///
/// لا يتصل بأي شبكة طالما المزامنة متوقفة أو العنوان فارغ.
class OutboxSyncService extends ChangeNotifier implements SyncService {
  OutboxSyncService(
    this._appDatabase,
    this._settingsRepository, {
    RemoteDataSource Function(SyncConfig config)? remoteFactory,
    this.cloudRemote,
  }) : _remoteFactory = remoteFactory ?? _defaultRemote;

  /// المزامنة السحابية (Appwrite) لما صاحب المحل يكون داخل بحسابه الأونلاين.
  /// لو رجعت مصدر، بتتقدم على أي عنوان مزامنة يدوي.
  RemoteDataSource? Function()? cloudRemote;

  static RemoteDataSource _defaultRemote(SyncConfig config) =>
      HttpRemoteDataSource(baseUrl: config.serverUrl, token: config.token);

  final AppDatabase _appDatabase;
  final SettingsRepository _settingsRepository;
  final RemoteDataSource Function(SyncConfig config) _remoteFactory;
  final StreamController<SyncState> _controller = StreamController<SyncState>.broadcast();

  static const String kEnabled = 'sync_enabled';
  static const String kServerUrl = 'sync_server_url';
  static const String kToken = 'sync_token';
  static const String kLastSync = 'sync_last_at';

  SyncConfig _config = const SyncConfig();
  SyncState _state = SyncState.disabled;
  int _pendingCount = 0;
  DateTime? _lastSyncAt;
  String? _lastError;

  SyncConfig get config => _config;
  int get pendingCount => _pendingCount;
  DateTime? get lastSyncAt => _lastSyncAt;
  String? get lastError => _lastError;

  @override
  bool get isEnabled => cloudRemote?.call() != null || _config.isConfigured;

  @override
  SyncState get state => _state;

  @override
  Stream<SyncState> get stateChanges => _controller.stream;

  Future<void> init() async {
    _config = await loadConfig();
    _lastSyncAt = DateTime.tryParse(await _settingsRepository.getString(kLastSync, fallback: ''));
    _pendingCount = await _countPending();
    _state = isEnabled ? SyncState.idle : SyncState.disabled;
    notifyListeners();
  }

  Future<SyncConfig> loadConfig() async {
    final enabled = await _settingsRepository.getBool(kEnabled, fallback: false);
    final url = await _settingsRepository.getString(kServerUrl, fallback: '');
    final token = await _settingsRepository.getString(kToken, fallback: '');
    return SyncConfig(enabled: enabled, serverUrl: url, token: token);
  }

  Future<void> saveConfig({
    required bool enabled,
    required String serverUrl,
    required String token,
  }) async {
    final cleanUrl = serverUrl.trim();
    final cleanToken = token.trim();
    await _settingsRepository.setValues(<String, String>{
      kEnabled: enabled ? '1' : '0',
      kServerUrl: cleanUrl,
      kToken: cleanToken,
    });
    _config = SyncConfig(enabled: enabled, serverUrl: cleanUrl, token: cleanToken);
    _lastError = null;
    _state = isEnabled ? SyncState.idle : SyncState.disabled;
    notifyListeners();
  }

  Future<int> refreshPendingCount() async {
    _pendingCount = await _countPending();
    notifyListeners();
    return _pendingCount;
  }

  Future<int> _countPending() async {
    final rows = await _appDatabase.db.rawQuery(
      'SELECT COUNT(*) AS c FROM sync_outbox WHERE synced_at IS NULL',
    );
    return (rows.first['c'] as int?) ?? 0;
  }

  @override
  Future<void> syncNow() async {
    if (_state == SyncState.syncing) return;
    if (!isEnabled) {
      _setState(SyncState.disabled);
      return;
    }
    _lastError = null;
    _setState(SyncState.syncing);
    try {
      final remote = cloudRemote?.call() ?? _remoteFactory(_config);
      await _push(remote);
      await _pull(remote);
      final now = DateTime.now();
      await _settingsRepository.setValue(kLastSync, now.toIso8601String());
      _lastSyncAt = now;
      _pendingCount = await _countPending();
      _setState(SyncState.done);
    } catch (error) {
      _lastError = error is SyncException ? error.message : '$error';
      _pendingCount = await _countPending();
      _setState(SyncState.error);
    }
  }

  void _setState(SyncState value) {
    _state = value;
    if (!_controller.isClosed) _controller.add(value);
    notifyListeners();
  }

  Future<void> _push(RemoteDataSource remote) async {
    final db = _appDatabase.db;
    while (true) {
      final rows = await db.query(
        'sync_outbox',
        where: 'synced_at IS NULL',
        orderBy: 'id ASC',
        limit: 200,
      );
      if (rows.isEmpty) break;
      final changes = <Map<String, dynamic>>[];
      for (final row in rows) {
        final change = await _buildChange(row);
        if (change != null) changes.add(change);
      }
      if (changes.isNotEmpty) await remote.pushChanges(changes);
      final now = DateTime.now().toIso8601String();
      await db.transaction((txn) async {
        for (final row in rows) {
          await txn.update(
            'sync_outbox',
            <String, Object?>{'synced_at': now},
            where: 'id = ?',
            whereArgs: <Object?>[row['id']],
          );
        }
      });
    }
  }

  Future<Map<String, dynamic>?> _buildChange(Map<String, Object?> row) async {
    final entity = row['entity'] as String?;
    final entityId = row['entity_id'] as String?;
    if (entity == null || !SyncTables.entities.contains(entity)) return null;
    final operation = (row['operation'] as String?) ?? 'upsert';
    Map<String, Object?> data = <String, Object?>{};
    if (operation != 'delete' && entityId != null) {
      final idValue = int.tryParse(entityId) ?? entityId;
      final existing = await _appDatabase.db.query(
        entity,
        where: 'id = ?',
        whereArgs: <Object?>[idValue],
        limit: 1,
      );
      if (existing.isNotEmpty) data = Map<String, Object?>.from(existing.first);
    }
    return <String, dynamic>{
      'entity': entity,
      'entityId': entityId,
      'operation': operation,
      'updatedAt': (data['updated_at'] as String?) ??
          (row['created_at'] as String?) ??
          DateTime.now().toIso8601String(),
      'data': data,
    };
  }

  Future<void> _pull(RemoteDataSource remote) async {
    final since = _lastSyncAt ?? DateTime.utc(2000);
    final changes = await remote.pullChanges(since: since);
    await _applyChanges(changes);
  }

  Future<void> _applyChanges(List<Map<String, dynamic>> changes) async {
    if (changes.isEmpty) return;
    final db = _appDatabase.db;
    final beforeRows = await db.rawQuery('SELECT COALESCE(MAX(id), 0) AS m FROM sync_outbox');
    final before = (beforeRows.first['m'] as int?) ?? 0;
    await db.transaction((txn) async {
      for (final change in changes) {
        final entity = change['entity'];
        if (entity is! String || !SyncTables.entities.contains(entity)) continue;
        final operation = (change['operation'] as String?) ?? 'upsert';
        if (operation == 'delete') {
          final rawId = change['entityId'];
          if (rawId == null) continue;
          final idValue = int.tryParse(rawId.toString()) ?? rawId;
          await txn.delete(entity, where: 'id = ?', whereArgs: <Object?>[idValue]);
          continue;
        }
        final dataRaw = change['data'];
        if (dataRaw is! Map) continue;
        final data = Map<String, Object?>.from(dataRaw);
        final id = data['id'];
        if (id == null) continue;
        final existing = await txn.query(
          entity,
          where: 'id = ?',
          whereArgs: <Object?>[id],
          limit: 1,
        );
        if (existing.isNotEmpty) {
          // الأعمدة اللي ما جاتش (زي كلمات السر اللي ما بتطلعش للسحابة) تفضل زي ما هي.
          final merged = <String, Object?>{...existing.first, ...data};
          data
            ..clear()
            ..addAll(merged);
          final localUpdated = existing.first['updated_at']?.toString();
          final remoteUpdated = (change['updatedAt'] ?? data['updated_at'])?.toString();
          // آخر تعديل يفوز: لو النسخة المحلية أحدث نتجاهل القادم من السيرفر.
          if (localUpdated != null &&
              remoteUpdated != null &&
              remoteUpdated.compareTo(localUpdated) < 0) {
            continue;
          }
        }
        if (existing.isEmpty && entity == 'users') {
          // حساب جاي من السحابة من غير كلمة سر (بتفضل على الجهاز اللي اتعملت عليه):
          // يتسجل من غير دخول لحد ما المدير يعيّن كلمة سر من إدارة المستخدمين.
          data.putIfAbsent('password_hash', () => '');
          data.putIfAbsent('password_salt', () => '');
        }
        await txn.insert(entity, data, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
    // التغييرات اللي نزلت من السيرفر مش محتاجة تترجع ترفع تاني؛ امسح صفوف
    // الـ outbox اللي اتعملت بسبب التطبيق داخل معاملة السحب.
    await db.delete('sync_outbox', where: 'id > ?', whereArgs: <Object?>[before]);
  }

  @override
  void dispose() {
    _controller.close();
    super.dispose();
  }
}
