import 'dart:convert';
import 'dart:io';

import 'package:sqflite/sqflite.dart';

import '../../data/database/app_database.dart';
import '../../data/repositories/settings_repository.dart';
import 'lan_sync_merge.dart';
import 'sync_tables.dart';
import 'sync_validation.dart';

/// نتيجة محاولة مزامنة جهاز مع مركز الشبكة المحلية.
class LanSyncClientResult {
  int pushed = 0;
  int pulled = 0;
  int applied = 0;
  int skipped = 0;
  int conflicts = 0;
  DateTime? serverTime;
  String? error;

  bool get ok => error == null;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'ok': ok,
        'pushed': pushed,
        'pulled': pulled,
        'applied': applied,
        'skipped': skipped,
        'conflicts': conflicts,
        'serverTime': serverTime?.toIso8601String(),
        'error': error,
      };
}

/// عميل المزامنة المحلية: يدفع صفوف هذا الجهاز المتغيرة للمركز ثم يسحب
/// تغييرات باقي الأجهزة ويطبقها محلياً (آخر تعديل يفوز، ونسخة المركز تفوز
/// عند التعارض).
class LanSyncClient {
  LanSyncClient._();

  static const String kLastSyncKey = 'lan_sync_last_at';

  static Future<LanSyncClientResult> sync({
    required String hubUrl,
    required String token,
    required String deviceId,
    required String deviceName,
    required AppDatabase appDatabase,
    required SettingsRepository settingsRepository,
    Duration timeout = const Duration(seconds: 12),
  }) async {
    final result = LanSyncClientResult();
    final base = Uri.tryParse(hubUrl.trim());
    if (base == null || !base.hasScheme || hubUrl.trim().isEmpty) {
      result.error = 'HUB_URL_INVALID';
      return result;
    }
    final previousRaw = await settingsRepository.getString(kLastSyncKey, fallback: '');
    final previous = DateTime.tryParse(previousRaw);
    // نرجع دقيقتين للخلف لتغطية فروق الساعات بين الأجهزة.
    final since = (previous ?? DateTime.fromMillisecondsSinceEpoch(0))
        .subtract(const Duration(minutes: 2));
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final localChanges = await _collectLocalChanges(appDatabase, since);
      final pushUri = _buildUri(base, '/api/sync/push', token: token);
      final pushRequest = await client.postUrl(pushUri);
      pushRequest.headers.contentType = ContentType.json;
      pushRequest.headers.set('x-sync-token', token);
      pushRequest.write(jsonEncode(<String, dynamic>{
        'deviceId': deviceId,
        'deviceName': deviceName,
        'changes': localChanges,
      }));
      final pushResponse = await pushRequest.close().timeout(timeout);
      final pushBody = await utf8.decoder.bind(pushResponse).join();
      if (pushResponse.statusCode != 200) {
        result.error = 'PUSH_${pushResponse.statusCode}';
        return result;
      }
      final pushJson = _asMap(pushBody);
      final stats = pushJson['stats'];
      if (stats is Map) {
        result.pushed = (stats['applied'] as num?)?.toInt() ?? 0;
        result.conflicts += (stats['conflicts'] as num?)?.toInt() ?? 0;
      }

      final pullUri = _buildUri(base, '/api/sync/pull', token: token, extra: <String, String>{
        'since': since.toIso8601String(),
        'device': deviceId,
        'name': deviceName,
      });
      final pullRequest = await client.getUrl(pullUri);
      pullRequest.headers.set('x-sync-token', token);
      final pullResponse = await pullRequest.close().timeout(timeout);
      final pullBody = await utf8.decoder.bind(pullResponse).join();
      if (pullResponse.statusCode != 200) {
        result.error = 'PULL_${pullResponse.statusCode}';
        return result;
      }
      final pullJson = _asMap(pullBody);
      final changes = pullJson['changes'];
      if (changes is List) {
        result.pulled = changes.length;
        final applied = await _applyRemoteChanges(appDatabase, changes);
        result.applied = applied.applied;
        result.skipped = applied.skipped;
        result.conflicts += applied.conflicts;
      }
      final serverTime = DateTime.tryParse(pullJson['serverTime']?.toString() ?? '');
      result.serverTime = serverTime ?? DateTime.now();
      await settingsRepository.setValue(kLastSyncKey, result.serverTime!.toIso8601String());
    } catch (error) {
      result.error = '$error';
    } finally {
      client.close(force: true);
    }
    return result;
  }

  static Uri _buildUri(Uri base, String path, {String token = '', Map<String, String>? extra}) {
    final query = <String, String>{
      if (token.isNotEmpty && base.path.isEmpty) 'k': token,
      ...?extra,
    };
    return base.replace(
      path: '${base.path.replaceAll(RegExp(r'/+$'), '')}$path',
      queryParameters: query.isEmpty ? null : query,
    );
  }

  static Map<String, dynamic> _asMap(String body) {
    final decoded = jsonDecode(body);
    return decoded is Map ? Map<String, dynamic>.from(decoded) : <String, dynamic>{};
  }

  static Future<List<Map<String, dynamic>>> _collectLocalChanges(
    AppDatabase appDatabase,
    DateTime since,
  ) async {
    final db = appDatabase.db;
    final changes = <Map<String, dynamic>>[];
    for (final table in SyncTables.entities) {
      try {
        final rows = await db.query(
          table,
          where: 'updated_at > ?',
          whereArgs: <Object?>[since.toIso8601String()],
        );
        for (final row in rows) {
          changes.add(<String, dynamic>{'table': table, 'row': Map<String, dynamic>.from(row)});
        }
      } catch (_) {}
    }
    return changes;
  }

  /// يطبق تغييرات المركز محلياً: تغيير أحدث يفوز، وعند التعادل يفوز المركز.
  static Future<LanSyncPushStats> _applyRemoteChanges(
    AppDatabase appDatabase,
    List<dynamic> changes,
  ) async {
    final stats = LanSyncPushStats();
    final db = appDatabase.db;
    for (final raw in changes) {
      if (raw is! Map) {
        stats.rejected++;
        continue;
      }
      final table = raw['table']?.toString() ?? '';
      final rowRaw = raw['row'];
      if (!SyncTables.entities.contains(table) || rowRaw is! Map) {
        stats.rejected++;
        continue;
      }
      final row = SyncValidator.sanitizeIncomingRow(table, Map<String, dynamic>.from(rowRaw));
      final id = row['id'];
      if (id == null) {
        stats.rejected++;
        continue;
      }
      final incomingUpdated = LanSyncMerge.updatedAtOf(row);
      if (incomingUpdated == null) {
        stats.rejected++;
        continue;
      }
      try {
        final existing =
            await db.query(table, where: 'id = ?', whereArgs: <Object?>[id], limit: 1);
        final localUpdated = existing.isEmpty
            ? null
            : LanSyncMerge.updatedAtOf(Map<String, dynamic>.from(existing.first));
        final apply = LanSyncMerge.shouldApplyIncoming(
          localUpdatedAt: localUpdated,
          incomingUpdatedAt: incomingUpdated,
          preferIncomingOnTie: true,
        );
        if (localUpdated != null && !apply) {
          stats.conflicts++;
          stats.skipped++;
          continue;
        }
        if (!apply) {
          stats.skipped++;
          continue;
        }
        if (existing.isEmpty) {
          if (table == 'users') {
            // صف مستخدم من السيرفر بيوصل من غير كلمة السر (زي دليل الأطباء):
            // قيمة فاضية بتخلّي الدخول المحلي بيه مستحيل.
            row.putIfAbsent('password_hash', () => '');
            row.putIfAbsent('password_salt', () => '');
          }
          await db.insert(table, row, conflictAlgorithm: ConflictAlgorithm.abort);
        } else {
          await db.update(table, row, where: 'id = ?', whereArgs: <Object?>[id]);
        }
        stats.applied++;
      } catch (_) {
        stats.rejected++;
      }
    }
    return stats;
  }
}
