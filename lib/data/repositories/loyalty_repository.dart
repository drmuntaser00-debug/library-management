import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';

import '../../models/loyalty_transaction.dart';
import '../../models/subscriber.dart';
import '../../utils/type_parsers.dart';
import '../data_exception.dart';
import '../database/app_database.dart';

/// نقاط ولاء العملاء: الرصيد في subscribers.loyalty_points وكل حركة في loyalty_transactions.
class LoyaltyRepository {
  LoyaltyRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.db;

  Future<double> pointsFor(int subscriberId) async {
    final rows = await _db.query(
      'subscribers',
      columns: <String>['loyalty_points'],
      where: 'id = ?',
      whereArgs: <Object?>[subscriberId],
      limit: 1,
    );
    if (rows.isEmpty) return 0;
    return parseDouble(rows.first['loyalty_points']);
  }

  Future<double> addPoints({
    required int subscriberId,
    required double points,
    int? saleId,
    String type = 'earn',
    String? notes,
  }) async {
    if (points == 0) return pointsFor(subscriberId);
    return _db.transaction<double>((txn) async {
      final rows = await txn.query(
        'subscribers',
        columns: <String>['loyalty_points'],
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[subscriberId],
        limit: 1,
      );
      if (rows.isEmpty) throw const DataException('المشترك غير موجود');
      final current = parseDouble(rows.first['loyalty_points']);
      final updated = math.max(0.0, current + points);
      final applied = updated - current;
      final now = isoNow();
      await txn.update(
        'subscribers',
        <String, Object?>{'loyalty_points': updated, 'updated_at': now},
        where: 'id = ?',
        whereArgs: <Object?>[subscriberId],
      );
      if (applied != 0) {
        await txn.insert('loyalty_transactions', <String, Object?>{
          'subscriber_id': subscriberId,
          'sale_id': saleId,
          'type': type,
          'points': applied,
          'notes': notes?.trim(),
          'created_at': now,
        });
      }
      return updated;
    });
  }

  Future<double> redeemPoints({
    required int subscriberId,
    required int points,
    int? saleId,
    String? notes,
  }) {
    if (points <= 0) throw const DataException('عدد النقاط يجب أن يكون أكبر من صفر');
    return addPoints(
      subscriberId: subscriberId,
      points: -points.toDouble(),
      saleId: saleId,
      type: 'redeem',
      notes: notes,
    );
  }

  Future<double> adjustPoints({
    required int subscriberId,
    required double delta,
    String? notes,
  }) {
    return addPoints(
      subscriberId: subscriberId,
      points: delta,
      type: 'adjust',
      notes: notes,
    );
  }

  Future<List<LoyaltyTransaction>> history(int subscriberId, {int limit = 50}) async {
    final rows = await _db.query(
      'loyalty_transactions',
      where: 'subscriber_id = ?',
      whereArgs: <Object?>[subscriberId],
      orderBy: 'id DESC',
      limit: limit,
    );
    return rows.map(LoyaltyTransaction.fromMap).toList();
  }

  Future<List<Subscriber>> topCustomers({int limit = 10}) async {
    final rows = await _db.query(
      'subscribers',
      where: 'deleted_at IS NULL AND loyalty_points > 0',
      orderBy: 'loyalty_points DESC',
      limit: limit,
    );
    return rows.map(Subscriber.fromMap).toList();
  }
}
