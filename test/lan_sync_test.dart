import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/repositories/settings_repository.dart';
import 'package:library_management/services/sync/lan_sync_hub.dart';
import 'package:library_management/services/sync/lan_sync_merge.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Map<String, dynamic> _productRow({
  required int id,
  required String name,
  required String updatedAt,
  double stock = 0,
}) =>
    <String, dynamic>{
      'id': id,
      'name': name,
      'buy_price': 10.0,
      'sell_price': 15.0,
      'stock': stock,
      'min_stock': 1.0,
      'unit': 'قطعة',
      'created_at': '2026-01-01T00:00:00.000',
      'updated_at': updatedAt,
    };

void main() {
  sqfliteFfiInit();

  group('LanSyncMerge (قاعدة التعارض)', () {
    final older = DateTime.parse('2026-06-01T10:00:00.000');
    final newer = DateTime.parse('2026-06-01T10:05:00.000');

    test('صف جديد يُٷبّق دائماً', () {
      expect(
        LanSyncMerge.shouldApplyIncoming(
          localUpdatedAt: null,
          incomingUpdatedAt: older,
          preferIncomingOnTie: false,
        ),
        isTrue,
      );
    });

    test('آخر تعديل يفوز: الأحدث يُٷبّق والأقدم يُتجاهل', () {
      expect(
        LanSyncMerge.shouldApplyIncoming(
          localUpdatedAt: older,
          incomingUpdatedAt: newer,
          preferIncomingOnTie: false,
        ),
        isTrue,
      );
      expect(
        LanSyncMerge.shouldApplyIncoming(
          localUpdatedAt: newer,
          incomingUpdatedAt: older,
          preferIncomingOnTie: true,
        ),
        isFalse,
      );
    });

    test('عند تساوي الوقت: المركز يفوز على العميل والعميل يقبل نسخة المركز', () {
      // المركز (preferIncomingOnTie=false) يحتفظ بنسخته.
      expect(
        LanSyncMerge.shouldApplyIncoming(
          localUpdatedAt: newer,
          incomingUpdatedAt: newer,
          preferIncomingOnTie: false,
        ),
        isFalse,
      );
      // العميل (preferIncomingOnTie=true) يعتمد نسخة المركز.
      expect(
        LanSyncMerge.shouldApplyIncoming(
          localUpdatedAt: newer,
          incomingUpdatedAt: newer,
          preferIncomingOnTie: true,
        ),
        isTrue,
      );
    });

    test('صف بلا updated_at يُرفض', () {
      expect(
        LanSyncMerge.shouldApplyIncoming(
          localUpdatedAt: null,
          incomingUpdatedAt: null,
          preferIncomingOnTie: true,
        ),
        isFalse,
      );
    });
  });

  group('LanSyncHub (دفع وسحب بدون شبكة)', () {
    late AppDatabase hubDb;
    late AppDatabase deviceDb;
    late LanSyncHub hub;
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('lan_sync_test_');
      hubDb = await AppDatabase.open(
        path: p.join(tempDir.path, 'hub.db'),
        factory: databaseFactoryFfi,
      );
      deviceDb = await AppDatabase.open(
        path: p.join(tempDir.path, 'device.db'),
        factory: databaseFactoryFfi,
      );
      hub = LanSyncHub(appDatabase: hubDb, settingsRepository: SettingsRepository(hubDb));
      await hub.ensureDeviceId();
      await hubDb.db.insert('branches', <String, Object?>{
        'id': 1,
        'name': 'الفرع الرئيسي',
        'created_at': '2026-01-01T00:00:00.000',
        'updated_at': '2026-01-01T00:00:00.000',
      });
    });

    tearDown(() async {
      await hub.dispose();
      await hubDb.close();
      await deviceDb.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('دفع صف جديد من جهاز يظهر في قاعدة المركز', () async {
      final stats = await hub.applyPushChanges(<dynamic>[
        <String, dynamic>{'table': 'products', 'row': _productRow(id: 1, name: 'قلم', updatedAt: '2026-06-01T10:00:00.000', stock: 5)},
      ], deviceId: 'dev-a', deviceName: 'كاشير');
      expect(stats.applied, 1);
      expect(stats.skipped, 0);
      final rows = await hubDb.db.query('products', where: 'id = ?', whereArgs: <Object?>[1]);
      expect(rows.single['name'], 'قلم');
      expect(rows.single['stock'], 5);
    });

    test('تحديث أحدث يفوز وتحديث أقدم يُتجاهل ويُحسب تعارضاً', () async {
      await hub.applyPushChanges(<dynamic>[
        <String, dynamic>{'table': 'products', 'row': _productRow(id: 2, name: 'نسخة أولى', updatedAt: '2026-06-01T10:00:00.000')},
        <String, dynamic>{'table': 'products', 'row': _productRow(id: 2, name: 'نسخة جديدة', updatedAt: '2026-06-01T10:10:00.000')},
      ], deviceId: 'dev-a');
      final newer = await hub.applyPushChanges(<dynamic>[
        <String, dynamic>{'table': 'products', 'row': _productRow(id: 2, name: 'نسخة أحدث', updatedAt: '2026-06-01T10:20:00.000')},
      ], deviceId: 'dev-b');
      expect(newer.applied, 1);
      final older = await hub.applyPushChanges(<dynamic>[
        <String, dynamic>{'table': 'products', 'row': _productRow(id: 2, name: 'نسخة قديمة', updatedAt: '2026-06-01T09:00:00.000')},
      ], deviceId: 'dev-c');
      expect(older.applied, 0);
      expect(older.skipped, 1);
      expect(older.conflicts, 1);
      final rows = await hubDb.db.query('products', where: 'id = ?', whereArgs: <Object?>[2]);
      expect(rows.single['name'], 'نسخة أحدث');
    });

    test('عند نفس الطابع الزمني تبقى نسخة المركز', () async {
      await hub.applyPushChanges(<dynamic>[
        <String, dynamic>{'table': 'products', 'row': _productRow(id: 3, name: 'نسخة المركز', updatedAt: '2026-06-01T10:00:00.000')},
      ], deviceId: 'dev-a');
      final tie = await hub.applyPushChanges(<dynamic>[
        <String, dynamic>{'table': 'products', 'row': _productRow(id: 3, name: 'نسخة الجهاز', updatedAt: '2026-06-01T10:00:00.000')},
      ], deviceId: 'dev-b');
      expect(tie.applied, 0);
      final rows = await hubDb.db.query('products', where: 'id = ?', whereArgs: <Object?>[3]);
      expect(rows.single['name'], 'نسخة المركز');
    });

    test('السحب يرجع فقط الصفوف المتغيرة بعد التاريخ المطلوب', () async {
      await hub.applyPushChanges(<dynamic>[
        <String, dynamic>{'table': 'products', 'row': _productRow(id: 4, name: 'قديم', updatedAt: '2026-06-01T08:00:00.000')},
        <String, dynamic>{'table': 'products', 'row': _productRow(id: 5, name: 'جديد', updatedAt: '2026-06-01T12:00:00.000')},
      ], deviceId: 'dev-a');
      final changes = await hub.collectChangesSince(DateTime.parse('2026-06-01T10:00:00.000'));
      final productChanges = changes.where((c) => c['table'] == 'products').toList();
      expect(productChanges.length, 1);
      expect((productChanges.single['row'] as Map)['id'], 5);
    });

    test('جدول غير مسموح أو صف بلا id يُرفض', () async {
      final stats = await hub.applyPushChanges(<dynamic>[
        <String, dynamic>{'table': 'settings', 'row': <String, dynamic>{'key': 'x', 'value': 'y', 'updated_at': '2026-06-01T10:00:00.000'}},
        <String, dynamic>{'table': 'products', 'row': <String, dynamic>{'name': 'بلا id', 'updated_at': '2026-06-01T10:00:00.000'}},
      ], deviceId: 'dev-a');
      expect(stats.rejected, 2);
      expect(stats.applied, 0);
    });

    test('نبضة الجهاز تُسجّله في قائمة الأجهزة', () async {
      hub.registerDevice('dev-x', 'ويتر');
      final device = hub.devices.firstWhere((d) => d['deviceId'] == 'dev-x');
      expect(device['name'], 'ويتر');
      expect(device['lastSeen'], isNotEmpty);
      expect(device['pushedRows'], 0);
    });
  });
}
