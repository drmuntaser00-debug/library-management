import 'package:sqflite/sqflite.dart';

import '../../models/study_cafe_models.dart';
import '../../services/study_cafe/study_cafe_rules.dart';
import '../../utils/type_parsers.dart';
import '../data_exception.dart';
import '../database/app_database.dart';
import 'order_repository.dart';
import 'product_repository.dart';
import '../../services/security/current_actor.dart';
import '../../l10n/ui_strings.dart';

/// يرمى عند محاولة تسجيل خروج وعليه تاب مفتوح غير مسدد.
class StudyOpenTabException implements Exception {
  StudyOpenTabException(this.tabId, this.total)
      : message = tr('sc_open_tab', <String, Object>{'total': total.toStringAsFixed(2)});

  final int tabId;
  final double total;
  final String message;

  @override
  String toString() => message;
}

/// مستودع مكتبة المذاكرة: الكراسي، الزيارات، التاب/البوفيه، الكاميرات، الإعدادات.
class StudyCafeRepository {
  StudyCafeRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.db;

  // مفاتيح الإعدادات المخزنة في جدول settings.
  static const String kHourlyRate = 'study_hourly_rate';
  static const String kDailyRate = 'study_daily_rate';
  static const String kMonthlyRate = 'study_monthly_rate';
  static const String kDailyThreshold = 'study_daily_threshold_minutes';
  static const String kServerUrl = 'study_server_url';
  static const String kAiProvider = 'study_ai_provider';
  static const String kAiBaseUrl = 'study_ai_base_url';
  static const String kAiModel = 'study_ai_model';
  static const String kAiPrompt = 'study_ai_prompt';

  Future<String> _setting(String key, String fallback) async {
    final rows = await _db.query(
      'settings',
      columns: <String>['value'],
      where: 'key = ?',
      whereArgs: <Object?>[key],
      limit: 1,
    );
    if (rows.isEmpty) return fallback;
    final value = rows.first['value'];
    return value is String ? value : fallback;
  }

  /// قراءة إعداد عام من جدول settings (للاستخدام من الشاشات).
  Future<String> getSetting(String key, String fallback) => _setting(key, fallback);

  Future<void> setSetting(String key, String value) async {
    await _db.insert(
      'settings',
      <String, Object?>{'key': key, 'value': value, 'updated_at': isoNow()},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<StudyRates> loadRates() async {
    return StudyRates(
      hourlyRate: double.tryParse(await _setting(kHourlyRate, '20')) ?? 20,
      dailyRate: double.tryParse(await _setting(kDailyRate, '60')) ?? 60,
      monthlyRate: double.tryParse(await _setting(kMonthlyRate, '400')) ?? 400,
      dailyThresholdMinutes: int.tryParse(await _setting(kDailyThreshold, '120')) ?? 120,
    );
  }

  Future<void> saveRates(StudyRates rates) async {
    await setSetting(kHourlyRate, rates.hourlyRate.toString());
    await setSetting(kDailyRate, rates.dailyRate.toString());
    await setSetting(kMonthlyRate, rates.monthlyRate.toString());
    await setSetting(kDailyThreshold, rates.dailyThresholdMinutes.toString());
  }

  Future<int> _branchOrDefault(int? branchId) async {
    if (branchId != null) return branchId;
    return ProductRepository.defaultBranchId(_db);
  }

  // -------------------- الكراسي --------------------

  Future<List<StudySeat>> listSeats({int? branchId}) async {
    final where = <String>['s.deleted_at IS NULL'];
    final args = <Object?>[];
    if (branchId != null) {
      where.add('(s.branch_id = ? OR s.branch_id IS NULL)');
      args.add(branchId);
    }
    final rows = await _db.rawQuery('''
      SELECT s.*, m.name AS current_member_name
      FROM study_seats s
      LEFT JOIN subscribers m ON m.id = s.current_member_id
      WHERE ${where.join(' AND ')}
      ORDER BY s.sort_order ASC, s.id ASC
    ''', args);
    return rows.map(StudySeat.fromMap).toList();
  }

  Future<StudySeat> createSeat({
    required String code,
    String? name,
    String kind = 'seat',
    int? branchId,
    int sortOrder = 0,
  }) async {
    final trimmed = code.trim();
    if (trimmed.isEmpty) throw const DataException('err_seat_code_required');
    final now = DateTime.now();
    final targetBranch = await _branchOrDefault(branchId);
    final id = await _db.insert('study_seats', <String, Object?>{
      'branch_id': targetBranch,
      'code': trimmed,
      'name': (name == null || name.trim().isEmpty) ? null : name.trim(),
      'kind': kind,
      'status': 'free',
      'sort_order': sortOrder,
      'created_at': now.toIso8601String(),
      'updated_at': now.toIso8601String(),
    });
    return StudySeat(
      id: id,
      branchId: targetBranch,
      code: trimmed,
      name: (name == null || name.trim().isEmpty) ? null : name.trim(),
      kind: kind,
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<void> deleteSeat(int seatId) async {
    await _db.update(
      'study_seats',
      <String, Object?>{'deleted_at': isoNow(), 'updated_at': isoNow()},
      where: 'id = ?',
      whereArgs: <Object?>[seatId],
    );
  }

  Future<void> _setSeatState(int seatId, {required int? memberId, required int? visitId}) async {
    await _db.update(
      'study_seats',
      <String, Object?>{
        'status': memberId == null ? 'free' : 'occupied',
        'current_member_id': memberId,
        'current_visit_id': visitId,
        'updated_at': isoNow(),
      },
      where: 'id = ?',
      whereArgs: <Object?>[seatId],
    );
  }

  // -------------------- الزيارات --------------------

  Future<List<StudyVisit>> listOpenVisits({int? branchId}) async {
    final where = <String>["v.status = 'open'"];
    final args = <Object?>[];
    if (branchId != null) {
      where.add('(v.branch_id = ? OR v.branch_id IS NULL)');
      args.add(branchId);
    }
    final rows = await _db.rawQuery('''
      SELECT v.*, m.name AS member_name, m.phone AS member_phone,
             m.end_date AS member_end_date, s.code AS seat_code
      FROM study_visits v
      LEFT JOIN subscribers m ON m.id = v.member_id
      LEFT JOIN study_seats s ON s.id = v.seat_id
      WHERE ${where.join(' AND ')}
      ORDER BY v.check_in_at DESC
    ''', args);
    return rows.map(StudyVisit.fromMap).toList();
  }

  Future<List<StudyVisit>> listRecentVisits({int? branchId, int limit = 50}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (branchId != null) {
      where.add('(v.branch_id = ? OR v.branch_id IS NULL)');
      args.add(branchId);
    }
    final rows = await _db.rawQuery('''
      SELECT v.*, m.name AS member_name, m.phone AS member_phone,
             m.end_date AS member_end_date, s.code AS seat_code
      FROM study_visits v
      LEFT JOIN subscribers m ON m.id = v.member_id
      LEFT JOIN study_seats s ON s.id = v.seat_id
      ${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}'}
      ORDER BY v.check_in_at DESC
      LIMIT ?
    ''', <Object?>[...args, limit]);
    return rows.map(StudyVisit.fromMap).toList();
  }

  /// تسجيل دخول/حضور مشترك وبدء زيارة (معsit اختياري).
  Future<StudyVisit> checkIn({
    required int memberId,
    int? seatId,
    int? branchId,
    DateTime? at,
  }) async {
    final memberRows = await _db.query(
      'subscribers',
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[memberId],
      limit: 1,
    );
    if (memberRows.isEmpty) throw const DataException('err_subscriber_not_found');
    final now = at ?? DateTime.now();
    final nowIso = now.toIso8601String();
    final targetBranch = await _branchOrDefault(branchId);
    final open = await _db.query(
      'study_visits',
      where: "member_id = ? AND status = 'open'",
      whereArgs: <Object?>[memberId],
      limit: 1,
    );
    if (open.isNotEmpty) {
      return StudyVisit.fromMap(open.first);
    }
    final id = await _db.insert('study_visits', <String, Object?>{
      'branch_id': targetBranch,
      'member_id': memberId,
      'seat_id': seatId,
      'check_in_at': nowIso,
      'status': 'open',
      'billing_type': 'hourly',
      'amount': 0,
      'charged_to_account': 0,
      'settled': 0,
      'created_at': nowIso,
      'updated_at': nowIso,
    });
    if (seatId != null) {
      await _setSeatState(seatId, memberId: memberId, visitId: id);
    }
    final member = SubscriberRow.fromMap(memberRows.first);
    return StudyVisit(
      id: id,
      branchId: targetBranch,
      memberId: memberId,
      seatId: seatId,
      checkInAt: now,
      createdAt: now,
      updatedAt: now,
      memberName: member.name,
      memberPhone: member.phone,
      memberSubscriptionEnd: member.endDate,
    );
  }

  /// إسناد مشترك لكرسي (يسجل زيارة إن لم تكن له زيارة مفتوحة).
  Future<StudyVisit> assignSeat({
    required int seatId,
    required int memberId,
    int? branchId,
    DateTime? at,
  }) async {
    final visit = await checkIn(memberId: memberId, seatId: seatId, branchId: branchId, at: at);
    await _setSeatState(seatId, memberId: memberId, visitId: visit.id);
    return visit;
  }

  /// تسجيل خروج: يحسب الفاتورة، يحول لليومي إن تجاوز الحد، ويمنع الخروج بتاب مفتوح.
  Future<StudyVisit> checkOut({
    required int visitId,
    DateTime? at,
    bool markTabOnCredit = false,
  }) async {
    final rows = await _db.query(
      'study_visits',
      where: 'id = ?',
      whereArgs: <Object?>[visitId],
      limit: 1,
    );
    if (rows.isEmpty) throw const DataException('err_visit_not_found');
    final visit = StudyVisit.fromMap(rows.first);
    if (!visit.isOpen) return visit;
    final now = at ?? DateTime.now();

    final openTabRows = await _db.query(
      'study_tabs',
      where: "member_id = ? AND status = 'open'",
      whereArgs: <Object?>[visit.memberId],
      limit: 1,
    );
    if (openTabRows.isNotEmpty) {
      final tab = StudyTab.fromMap(openTabRows.first);
      if (isTabBlockingExit(tab.total)) {
        if (!markTabOnCredit) {
          throw StudyOpenTabException(tab.id ?? 0, tab.total);
        }
        await _db.update(
          'study_tabs',
          <String, Object?>{
            'status': 'credit',
            'payment_method': 'credit',
            'settled_at': now.toIso8601String(),
            'updated_at': now.toIso8601String(),
          },
          where: 'id = ?',
          whereArgs: <Object?>[tab.id],
        );
        await _addMemberDebt(
          memberId: visit.memberId,
          amount: tab.total,
          notes: tr('note_study_tab_credit'),
          at: now,
        );
      }
    }

    final rates = await loadRates();
    final durationMinutes = now.difference(visit.checkInAt).inMinutes;
    final billing = calculateVisitBilling(
      durationMinutes: durationMinutes,
      hourlyRate: rates.hourlyRate,
      dailyRate: rates.dailyRate,
      dailyThresholdMinutes: rates.dailyThresholdMinutes,
    );
    final nowIso = now.toIso8601String();
    await _db.update(
      'study_visits',
      <String, Object?>{
        'check_out_at': nowIso,
        'status': 'closed',
        'billing_type': billing.billingType,
        'amount': billing.amount,
        'charged_to_account': billing.convertedToDaily ? 1 : 0,
        'updated_at': nowIso,
      },
      where: 'id = ?',
      whereArgs: <Object?>[visitId],
    );
    if (billing.convertedToDaily) {
      await _addMemberDebt(
        memberId: visit.memberId,
        amount: billing.amount,
        notes: tr('note_study_visit_to_day'),
        at: now,
      );
    }
    if (visit.seatId != null) {
      await _setSeatState(visit.seatId!, memberId: null, visitId: null);
    }
    final updated = await _db.query(
      'study_visits',
      where: 'id = ?',
      whereArgs: <Object?>[visitId],
      limit: 1,
    );
    return StudyVisit.fromMap(updated.first);
  }

  Future<void> _addMemberDebt({
    required int memberId,
    required double amount,
    required String notes,
    required DateTime at,
  }) async {
    if (amount <= 0) return;
    final rows = await _db.query(
      'subscribers',
      columns: <String>['debts'],
      where: 'id = ?',
      whereArgs: <Object?>[memberId],
      limit: 1,
    );
    if (rows.isEmpty) return;
    final oldDebt = parseDouble(rows.first['debts']);
    final newDebt = oldDebt + amount;
    final nowIso = at.toIso8601String();
    await _db.update(
      'subscribers',
      <String, Object?>{'debts': newDebt, 'updated_at': nowIso},
      where: 'id = ?',
      whereArgs: <Object?>[memberId],
    );
    await _db.insert('payments', <String, Object?>{
      ...CurrentActor.columns,
      'subscriber_id': memberId,
      'type': 'debt_charge',
      'amount': amount,
      'previous_debt': oldDebt,
      'new_debt': newDebt,
      'notes': notes,
      'paid_at': nowIso,
      'created_at': nowIso,
    });
    await _db.insert('debts', <String, Object?>{
      ...CurrentActor.columns,
      'subscriber_id': memberId,
      'type': 'charge',
      'amount': amount,
      'balance_after': newDebt,
      'notes': notes,
      'created_at': nowIso,
      'updated_at': nowIso,
    });
  }

  // -------------------- التاب / البوفيه --------------------

  Future<StudyTab?> getOpenTab(int memberId) async {
    final rows = await _db.rawQuery('''
      SELECT t.*, m.name AS member_name
      FROM study_tabs t
      LEFT JOIN subscribers m ON m.id = t.member_id
      WHERE t.member_id = ? AND t.status = 'open'
      ORDER BY t.id DESC LIMIT 1
    ''', <Object?>[memberId]);
    if (rows.isEmpty) return null;
    return StudyTab.fromMap(rows.first);
  }

  Future<StudyTab> openOrCreateTab({
    required int memberId,
    int? visitId,
    int? branchId,
  }) async {
    final existing = await getOpenTab(memberId);
    if (existing != null) return existing;
    final now = DateTime.now();
    final nowIso = now.toIso8601String();
    final targetBranch = await _branchOrDefault(branchId);
    final id = await _db.insert('study_tabs', <String, Object?>{
      'branch_id': targetBranch,
      'member_id': memberId,
      'visit_id': visitId,
      'status': 'open',
      'total': 0,
      'opened_at': nowIso,
      'created_at': nowIso,
      'updated_at': nowIso,
    });
    return StudyTab(
      id: id,
      branchId: targetBranch,
      memberId: memberId,
      visitId: visitId,
      openedAt: now,
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<StudyTabItem> addTabItem({
    required int memberId,
    required String productName,
    int? productId,
    String? barcode,
    double unitPrice = 0,
    double quantity = 1,
    int? visitId,
    int? branchId,
    String? kitchenNote,
  }) async {
    if (quantity <= 0) throw const DataException('err_qty_positive');
    final tab = await openOrCreateTab(memberId: memberId, visitId: visitId, branchId: branchId);
    final now = DateTime.now();
    final total = (unitPrice * quantity * 100).roundToDouble() / 100;
    final itemId = await _db.insert('study_tab_items', <String, Object?>{
      'tab_id': tab.id,
      'product_id': productId,
      'product_name': productName,
      'barcode': barcode,
      'quantity': quantity,
      'unit_price': unitPrice,
      'total': total,
      'created_at': now.toIso8601String(),
    });
    await _db.rawUpdate(
      'UPDATE study_tabs SET total = total + ?, updated_at = ? WHERE id = ?',
      <Object?>[total, now.toIso8601String(), tab.id],
    );
    // المشروبات والفطار بتروح للمطبخ كتذكرة (الحساب على تاب الطالب).
    if (productId != null) {
      await _sendToKitchen(memberId: memberId, productId: productId, quantity: quantity, note: kitchenNote, branchId: tab.branchId);
    }
    return StudyTabItem(
      id: itemId,
      tabId: tab.id!,
      productId: productId,
      productName: productName,
      barcode: barcode,
      quantity: quantity,
      unitPrice: unitPrice,
      total: total,
      createdAt: now,
    );
  }

  /// أنواع الخدمات اللي بتتحضر في المطبخ.
  static const Set<String> kitchenServiceKinds = <String>{'drinks', 'breakfast'};

  Future<void> _sendToKitchen({required int memberId, required int productId, required double quantity, String? note, int? branchId}) async {
    final rows = await _db.query('products',
        columns: <String>['service_kind', 'kitchen_station'], where: 'id = ? AND deleted_at IS NULL', whereArgs: <Object?>[productId], limit: 1);
    if (rows.isEmpty) return;
    final kind = rows.first['service_kind'] as String?;
    final station = (rows.first['kitchen_station'] as String?)?.trim() ?? '';
    if (!kitchenServiceKinds.contains(kind) && station.isEmpty) return;
    final member = await _db.query('subscribers', columns: <String>['name'], where: 'id = ?', whereArgs: <Object?>[memberId], limit: 1);
    final seat = await _db.rawQuery(
      "SELECT COALESCE(s.name, s.code) AS label FROM study_seats s JOIN study_visits v ON v.seat_id = s.id WHERE v.member_id = ? AND v.status = 'open' ORDER BY v.id DESC LIMIT 1",
      <Object?>[memberId],
    ).catchError((_) => <Map<String, Object?>>[]);
    final seatLabel = seat.isEmpty ? null : seat.first['label'] as String?;
    await OrderRepository(_appDatabase).createCustomerOrder(
      branchId: branchId,
      customerName: <String>[if (member.isNotEmpty) '${member.first['name']}', if (seatLabel != null) seatLabel].join(' · '),
      items: <OrderItemInput>[OrderItemInput(productId: productId, quantity: quantity, note: note)],
      orderType: 'study',
      subscriberId: memberId,
      kitchenTicketOnly: true,
    );
  }

  Future<List<StudyTabItem>> tabItems(int tabId) async {
    final rows = await _db.query(
      'study_tab_items',
      where: 'tab_id = ?',
      whereArgs: <Object?>[tabId],
      orderBy: 'id ASC',
    );
    return rows.map(StudyTabItem.fromMap).toList();
  }

  Future<void> removeTabItem(int itemId) async {
    final rows = await _db.query(
      'study_tab_items',
      where: 'id = ?',
      whereArgs: <Object?>[itemId],
      limit: 1,
    );
    if (rows.isEmpty) return;
    final item = StudyTabItem.fromMap(rows.first);
    await _db.delete('study_tab_items', where: 'id = ?', whereArgs: <Object?>[itemId]);
    await _db.rawUpdate(
      'UPDATE study_tabs SET total = MAX(0, total - ?), updated_at = ? WHERE id = ?',
      <Object?>[item.total, isoNow(), item.tabId],
    );
  }

  /// تسوية التاب: نقدي/تحويل/آجل (تُسجّل فاتورة بيع) أو آجل (دين على المشترك).
  Future<void> settleTab({
    required int tabId,
    required String paymentMethod,
    int? branchId,
  }) async {
    final rows = await _db.query(
      'study_tabs',
      where: 'id = ?',
      whereArgs: <Object?>[tabId],
      limit: 1,
    );
    if (rows.isEmpty) throw const DataException('err_tab_not_found');
    final tab = StudyTab.fromMap(rows.first);
    if (!tab.isOpen) return;
    final now = DateTime.now();
    final nowIso = now.toIso8601String();
    final items = await tabItems(tabId);
    if (paymentMethod == 'credit') {
      await _addMemberDebt(
        memberId: tab.memberId,
        amount: tab.total,
        notes: tr('note_study_tab_credit'),
        at: now,
      );
    } else if (tab.total > 0) {
      final invoice = 'ST-${tab.id}-${now.millisecondsSinceEpoch}';
      final saleId = await _db.insert('sales', <String, Object?>{
        ...CurrentActor.columns,
        'invoice_number': invoice,
        'subscriber_id': tab.memberId,
        'customer_name': tab.memberName,
        'subtotal': tab.total,
        'total_amount': tab.total,
        'paid_amount': tab.total,
        'remaining_amount': 0,
        'payment_method': paymentMethod,
        'status': 'completed',
        'order_type': 'takeaway',
        'notes': tr('note_study_tab'),
        'sale_date': nowIso,
        'branch_id': tab.branchId ?? branchId,
        'created_at': nowIso,
        'updated_at': nowIso,
      });
      for (final item in items) {
        await _db.insert('sale_items', <String, Object?>{
          'sale_id': saleId,
          'product_id': item.productId,
          'product_name': item.productName,
          'quantity': item.quantity,
          'unit_price': item.unitPrice,
          'total': item.total,
          'created_at': nowIso,
        });
      }
    }
    await _db.update(
      'study_tabs',
      <String, Object?>{
        'status': 'settled',
        'payment_method': paymentMethod,
        'settled_at': nowIso,
        'updated_at': nowIso,
      },
      where: 'id = ?',
      whereArgs: <Object?>[tabId],
    );
  }

  Future<List<StudyTab>> listOpenTabs({int? branchId}) async {
    final where = <String>["t.status = 'open'"];
    final args = <Object?>[];
    if (branchId != null) {
      where.add('(t.branch_id = ? OR t.branch_id IS NULL)');
      args.add(branchId);
    }
    final rows = await _db.rawQuery('''
      SELECT t.*, m.name AS member_name
      FROM study_tabs t
      LEFT JOIN subscribers m ON m.id = t.member_id
      WHERE ${where.join(' AND ')}
      ORDER BY t.opened_at DESC
    ''', args);
    return rows.map(StudyTab.fromMap).toList();
  }

  // -------------------- الكاميرات --------------------

  Future<List<StudyCamera>> listCameras({int? branchId}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (branchId != null) {
      where.add('(branch_id = ? OR branch_id IS NULL)');
      args.add(branchId);
    }
    final rows = await _db.query(
      'study_cameras',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'id ASC',
    );
    return rows.map(StudyCamera.fromMap).toList();
  }

  Future<StudyCamera> saveCamera({
    int? id,
    required String name,
    required String rtspUrl,
    String? hlsUrl,
    String? username,
    String? password,
    bool enabled = true,
    int? branchId,
  }) async {
    final trimmedName = name.trim();
    final trimmedUrl = rtspUrl.trim();
    if (trimmedName.isEmpty) throw const DataException('err_camera_name_required');
    if (trimmedUrl.isEmpty) throw const DataException('err_rtsp_required');
    final now = DateTime.now();
    final nowIso = now.toIso8601String();
    final data = <String, Object?>{
      'branch_id': branchId ?? await _branchOrDefault(branchId),
      'name': trimmedName,
      'rtsp_url': trimmedUrl,
      'hls_url': (hlsUrl == null || hlsUrl.trim().isEmpty) ? null : hlsUrl.trim(),
      'username': (username == null || username.trim().isEmpty) ? null : username.trim(),
      'password': (password == null || password.isEmpty) ? null : password,
      'enabled': enabled ? 1 : 0,
      'updated_at': nowIso,
    };
    int? cameraId = id;
    if (id == null) {
      data['created_at'] = nowIso;
      cameraId = await _db.insert('study_cameras', data);
    } else {
      await _db.update('study_cameras', data, where: 'id = ?', whereArgs: <Object?>[id]);
    }
    return StudyCamera(
      id: cameraId,
      branchId: data['branch_id'] as int?,
      name: trimmedName,
      rtspUrl: trimmedUrl,
      hlsUrl: data['hls_url'] as String?,
      username: data['username'] as String?,
      password: data['password'] as String?,
      enabled: enabled,
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<void> deleteCamera(int id) async {
    await _db.delete('study_cameras', where: 'id = ?', whereArgs: <Object?>[id]);
  }

  // -------------------- التقارير --------------------

  Future<StudyStats> loadStats({int? branchId, DateTime? now}) async {
    final current = now ?? DateTime.now();
    final since = current.subtract(const Duration(days: 30)).toIso8601String();
    final branchWhere = branchId == null ? '' : ' AND (branch_id = ? OR branch_id IS NULL)';
    final branchArgs = branchId == null ? <Object?>[] : <Object?>[branchId];

    final visitRows = await _db.rawQuery(
      'SELECT check_in_at, check_out_at, billing_type, status FROM study_visits '
      'WHERE check_in_at >= ?$branchWhere',
      <Object?>[since, ...branchArgs],
    );
    final peak = <int, int>{};
    var totalVisits = 0;
    var converted = 0;
    var stayMinutes = 0.0;
    var closedWithStay = 0;
    var openVisits = 0;
    for (final row in visitRows) {
      totalVisits++;
      final inAt = parseDate(row['check_in_at']);
      final outAt = parseDate(row['check_out_at']);
      if (inAt != null) peak[inAt.hour] = (peak[inAt.hour] ?? 0) + 1;
      if ((row['status'] as String?) == 'open') openVisits++;
      if ((row['billing_type'] as String?) == 'daily') converted++;
      if (inAt != null && outAt != null) {
        stayMinutes += outAt.difference(inAt).inMinutes;
        closedWithStay++;
      }
    }

    final itemRows = await _db.rawQuery('''
      SELECT i.product_name AS name, SUM(i.quantity) AS qty
      FROM study_tab_items i
      JOIN study_tabs t ON t.id = i.tab_id
      WHERE i.created_at >= ?${branchId == null ? '' : ' AND (t.branch_id = ? OR t.branch_id IS NULL)'}
      GROUP BY i.product_name
      ORDER BY qty DESC
      LIMIT 10
    ''', <Object?>[since, ...branchArgs]);
    final topItems = <MapEntry<String, double>>[
      for (final row in itemRows)
        MapEntry<String, double>(
          (row['name'] as String?) ?? '',
          parseDouble(row['qty']),
        ),
    ];

    final openTabRows = await _db.rawQuery(
      "SELECT COUNT(*) AS c, COALESCE(SUM(total), 0) AS s FROM study_tabs "
      "WHERE status = 'open'$branchWhere",
      branchArgs,
    );
    final openTabsCount = parseInteger(openTabRows.first['c']);
    final openTabsTotal = parseDouble(openTabRows.first['s']);

    final creditRows = await _db.rawQuery(
      "SELECT COUNT(*) AS c, COALESCE(SUM(total), 0) AS s FROM study_tabs "
      "WHERE status = 'credit'$branchWhere",
      branchArgs,
    );
    final unpaidCount = parseInteger(creditRows.first['c']);
    final unpaidTotal = parseDouble(creditRows.first['s']);

    final seatRows = await _db.rawQuery(
      'SELECT COUNT(*) AS total, SUM(CASE WHEN status = \'occupied\' THEN 1 ELSE 0 END) AS busy '
      'FROM study_seats WHERE deleted_at IS NULL'
      '${branchId == null ? '' : ' AND (branch_id = ? OR branch_id IS NULL)'}',
      branchArgs,
    );
    final seatTotal = parseInteger(seatRows.first['total']);
    final seatBusy = parseInteger(seatRows.first['busy']);
    final occupancy = seatTotal == 0 ? 0.0 : (seatBusy / seatTotal) * 100;

    return StudyStats(
      peakHours: peak,
      averageStayMinutes: closedWithStay == 0 ? 0 : stayMinutes / closedWithStay,
      totalVisits: totalVisits,
      convertedVisits: converted,
      topItems: topItems,
      openTabsCount: openTabsCount,
      openTabsTotal: openTabsTotal,
      unpaidExitsCount: unpaidCount,
      unpaidExitsTotal: unpaidTotal,
      openVisitsCount: openVisits,
      occupancyRate: occupancy,
    );
  }
}

/// صف مشترك مختصر للاستخدام الداخلي.
class SubscriberRow {
  const SubscriberRow({this.name, this.phone, this.endDate});

  final String? name;
  final String? phone;
  final DateTime? endDate;

  factory SubscriberRow.fromMap(Map<String, dynamic> map) => SubscriberRow(
        name: map['name'] as String?,
        phone: map['phone'] as String?,
        endDate: parseDate(map['end_date']),
      );
}
