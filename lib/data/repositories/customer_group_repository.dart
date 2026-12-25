import 'package:sqflite/sqflite.dart';

import '../../models/customer_group.dart';
import '../../utils/type_parsers.dart';
import '../data_exception.dart';
import '../database/app_database.dart';
import '../../services/security/current_actor.dart';

/// مجموعات العملاء والوسوم والحملات التسويقية.
class CustomerGroupRepository {
  CustomerGroupRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.db;

  Future<List<CustomerGroup>> listGroups() async {
    final rows = await _db.query(
      'customer_groups',
      where: 'deleted_at IS NULL',
      orderBy: 'name COLLATE NOCASE ASC',
    );
    return rows.map(CustomerGroup.fromMap).toList();
  }

  Future<CustomerGroup> saveGroup(CustomerGroup group) async {
    if (group.name.trim().isEmpty) throw const DataException('err_group_name_required');
    final now = DateTime.now();
    final updated = group.copyWith(updatedAt: now);
    if (updated.id == null) {
      final data = updated.toMap()..remove('id');
      data['user_id'] = CurrentActor.userId;
      data['user_name'] = CurrentActor.userName;
      final id = await _db.insert('customer_groups', data);
      return CustomerGroup.fromMap(<String, dynamic>{
        'id': id,
        'name': updated.name,
        'color': updated.color,
        'discount_percent': updated.discountPercent,
        'notes': updated.notes,
        'created_at': updated.createdAt.toIso8601String(),
        'updated_at': updated.updatedAt.toIso8601String(),
      });
    }
    final data = updated.toMap()
      ..remove('id')
      ..remove('created_at');
    await _db.update('customer_groups', data, where: 'id = ?', whereArgs: <Object?>[updated.id]);
    return updated;
  }

  Future<void> deleteGroup(int id) async {
    final now = isoNow();
    await _db.transaction((txn) async {
      await txn.update(
        'customer_groups',
        <String, Object?>{'deleted_at': now, 'updated_at': now},
        where: 'id = ?',
        whereArgs: <Object?>[id],
      );
      await txn.update(
        'subscribers',
        <String, Object?>{'group_id': null, 'updated_at': now},
        where: 'group_id = ?',
        whereArgs: <Object?>[id],
      );
    });
  }

  Future<List<CustomerContact>> membersOf(int groupId) async {
    final rows = await _db.query(
      'subscribers',
      columns: <String>['id', 'name', 'phone'],
      where: 'deleted_at IS NULL AND group_id = ?',
      whereArgs: <Object?>[groupId],
      orderBy: 'name COLLATE NOCASE ASC',
    );
    return rows
        .map(
          (row) => CustomerContact(
            id: parseInteger(row['id']),
            name: (row['name'] as String?) ?? '',
            phone: row['phone'] as String?,
          ),
        )
        .toList();
  }

  Future<Map<int, int>> groupCounts() async {
    final rows = await _db.rawQuery(
      'SELECT group_id, COUNT(*) AS total FROM subscribers WHERE deleted_at IS NULL AND group_id IS NOT NULL GROUP BY group_id',
    );
    return <int, int>{
      for (final row in rows) parseInteger(row['group_id']): parseInteger(row['total']),
    };
  }

  Future<void> setMemberGroup(int subscriberId, int? groupId) async {
    await _db.update(
      'subscribers',
      <String, Object?>{'group_id': groupId, 'updated_at': isoNow()},
      where: 'id = ?',
      whereArgs: <Object?>[subscriberId],
    );
  }

  Future<List<CampaignMessage>> listCampaigns() async {
    final rows = await _db.query('campaign_messages', orderBy: 'created_at DESC');
    return rows.map(CampaignMessage.fromMap).toList();
  }

  Future<CampaignMessage> saveCampaign(CampaignMessage campaign) async {
    if (campaign.name.trim().isEmpty) throw const DataException('err_campaign_name_required');
    if (campaign.message.trim().isEmpty) throw const DataException('err_message_required');
    final now = DateTime.now();
    final updated = campaign.copyWith(updatedAt: now);
    if (updated.id == null) {
      final data = updated.toMap()..remove('id');
      final id = await _db.insert('campaign_messages', data);
      return CampaginFactory.fromMap(id, updated, updated.updatedAt);
    }
    final data = updated.toMap()
      ..remove('id')
      ..remove('created_at');
    await _db.update('campaign_messages', data, where: 'id = ?', whereArgs: <Object?>[updated.id]);
    return updated;
  }

  Future<void> markCampaignSent(int id) async {
    await _db.update(
      'campaign_messages',
      <String, Object?>{'status': 'sent', 'updated_at': isoNow()},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> deleteCampaign(int id) async {
    await _db.delete('campaign_messages', where: 'id = ?', whereArgs: <Object?>[id]);
  }

  /// مستقبلو الحملة: أعضاء المجموعة، أو كل العملاء النشطين لو المجموعة غير محددة.
  Future<List<CustomerContact>> recipientsFor({int? groupId}) async {
    if (groupId != null) return membersOf(groupId);
    final rows = await _db.query(
      'subscribers',
      columns: <String>['id', 'name', 'phone'],
      where: 'deleted_at IS NULL',
      orderBy: 'name COLLATE NOCASE ASC',
    );
    return rows
        .map(
          (row) => CustomerContact(
            id: parseInteger(row['id']),
            name: (row['name'] as String?) ?? '',
            phone: row['phone'] as String?,
          ),
        )
        .toList();
  }
}

class CampaginFactory {
  CampaginFactory._();

  static CampaignMessage fromMap(int id, CampaignMessage campaign, DateTime updatedAt) {
    return CampaignMessage(
      id: id,
      name: campaign.name,
      groupId: campaign.groupId,
      message: campaign.message,
      channel: campaign.channel,
      status: campaign.status,
      createdAt: campaign.createdAt,
      updatedAt: updatedAt,
    );
  }
}
