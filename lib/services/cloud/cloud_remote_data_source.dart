import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../data/repositories/settings_repository.dart';
import '../sync/sync_service.dart';
import '../sync/sync_tables.dart';

/// صف سحابي واحد بعد قراءته من الجدول.
class CloudRow {
  const CloudRow({
    required this.id,
    required this.table,
    required this.rowId,
    required this.data,
    required this.deleted,
    required this.changedAt,
    required this.serverUpdatedAt,
  });

  final String id;
  final String table;
  final String rowId;
  final Map<String, dynamic> data;
  final bool deleted;
  final String changedAt;
  final String serverUpdatedAt;
}

/// صفحة من الصفوف السحابية.
class CloudRowPage {
  const CloudRowPage(this.rows, {this.hasMore = false});
  final List<CloudRow> rows;
  final bool hasMore;
}

/// مخزن الصفوف السحابي (Appwrite في التطبيق، ونسخة وهمية في الاختبارات).
abstract class CloudRowStore {
  Future<void> upsert({
    required String cloudId,
    required String tenant,
    required String table,
    required String rowId,
    required String dataJson,
    required bool deleted,
    required String changedAt,
  });

  /// صفوف المحل اللي اتعدلت على السيرفر من [since] (أو بعد [cursor] في نفس الجولة).
  Future<CloudRowPage> listChanged({
    required String tenant,
    required String since,
    String? cursor,
    int limit = 100,
  });
}

/// مصدر المزامنة السحابي: كل صف في الجداول اللي بتتزامن بيتحفظ كصف JSON
/// خاص بالمحل في جدول واحد (sync_rows)، والصلاحيات لأعضاء فريق المحل بس.
class CloudRemoteDataSource implements RemoteDataSource {
  CloudRemoteDataSource({
    required this.store,
    required this.tenant,
    required SettingsRepository settingsRepository,
  }) : _settings = settingsRepository;

  final CloudRowStore store;
  final String tenant;
  final SettingsRepository _settings;

  static String cursorKey(String tenant) => 'cloud_pull_after_$tenant';

  /// الأعمدة اللي ما بتطلعش من الجهاز أبداً.
  static const Map<String, Set<String>> secretColumns = <String, Set<String>>{
    'users': <String>{'password_hash', 'password_salt'},
  };

  /// رقم ثابت للصف في السحابة (محل + جدول + رقم الصف)، بحروف مسموحة في Appwrite.
  static String cloudIdFor(String tenant, String table, String rowId) {
    final digest = sha1.convert(utf8.encode('$tenant|$table|$rowId')).toString();
    return 'r${digest.substring(0, 35)}';
  }

  @override
  Future<void> pushChanges(List<Map<String, dynamic>> changes) async {
    for (final change in changes) {
      final table = '${change['entity'] ?? ''}';
      final rowId = '${change['entityId'] ?? ''}';
      if (table.isEmpty || rowId.isEmpty) continue;
      if (SyncTables.localNetworkOnly.contains(table)) continue;
      final deleted = change['operation'] == 'delete';
      final raw = change['data'];
      final data = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
      for (final column in secretColumns[table] ?? const <String>{}) {
        data.remove(column);
      }
      await store.upsert(
        cloudId: cloudIdFor(tenant, table, rowId),
        tenant: tenant,
        table: table,
        rowId: rowId,
        dataJson: deleted ? '{}' : jsonEncode(data),
        deleted: deleted,
        changedAt: '${change['updatedAt'] ?? DateTime.now().toIso8601String()}',
      );
    }
  }

  @override
  Future<List<Map<String, dynamic>>> pullChanges({required DateTime since}) async {
    final saved = await _settings.getString(cursorKey(tenant), fallback: '');
    final from = saved.isNotEmpty ? saved : DateTime.utc(2000).toIso8601String();
    final changes = <Map<String, dynamic>>[];
    var latest = from;
    String? cursor;
    while (true) {
      final page = await store.listChanged(tenant: tenant, since: from, cursor: cursor);
      for (final row in page.rows) {
        if (row.serverUpdatedAt.compareTo(latest) > 0) latest = row.serverUpdatedAt;
        if (SyncTables.localNetworkOnly.contains(row.table)) continue;
        changes.add(<String, dynamic>{
          'entity': row.table,
          'entityId': row.rowId,
          'operation': row.deleted ? 'delete' : 'upsert',
          'updatedAt': row.changedAt,
          'data': row.data,
        });
      }
      if (!page.hasMore || page.rows.isEmpty) break;
      cursor = page.rows.last.id;
    }
    if (latest != from) await _settings.setValue(cursorKey(tenant), latest);
    return changes;
  }
}
