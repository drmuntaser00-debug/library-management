import 'package:sqflite/sqflite.dart';

import '../../l10n/hotel_strings.dart';
import '../../models/hotel.dart';
import '../../models/sale.dart';
import '../../services/security/branch_scope.dart';
import '../../services/security/current_actor.dart';
import '../../state/app_events.dart';
import '../data_exception.dart';
import '../database/app_database.dart';
import 'sales_repository.dart';

/// غرف الفندق وحجوزاتها: منع الحجز المتقاطع لنفس الغرفة، الوصول، والمغادرة
/// بفاتورة إقامة تدخل المبيعات.
class HotelRepository {
  HotelRepository(this._appDatabase, this._sales);

  final AppDatabase _appDatabase;
  final SalesRepository _sales;

  Database get _db => _appDatabase.db;

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  String _branchWhere(int? branchId, List<Object?> args, [String column = 'branch_id']) {
    final branch = BranchScope.effectiveBranchId(branchId);
    if (branch == null) return '';
    args.add(branch);
    return ' AND ($column IS NULL OR $column = ?)';
  }

  // ---------- الغرف ----------

  Future<List<HotelRoom>> rooms({int? branchId}) async {
    final args = <Object?>[];
    final b = _branchWhere(branchId, args);
    final rows = await _db.rawQuery(
      'SELECT * FROM hotel_rooms WHERE deleted_at IS NULL$b ORDER BY number COLLATE NOCASE',
      args,
    );
    return rows.map(HotelRoom.fromMap).toList();
  }

  Future<HotelRoom> saveRoom(HotelRoom room) async {
    if (room.number.trim().isEmpty) throw const DataException('err_room_number_required');
    if (room.rate < 0) throw const DataException('err_price_negative');
    final now = DateTime.now().toIso8601String();
    final dup = await _db.query(
      'hotel_rooms',
      where: 'deleted_at IS NULL AND number = ?${room.id == null ? '' : ' AND id <> ?'}',
      whereArgs: <Object?>[room.number.trim(), if (room.id != null) room.id],
      limit: 1,
    );
    if (dup.isNotEmpty) throw const DataException('err_room_number_taken');
    final values = <String, Object?>{
      'number': room.number.trim(),
      'room_type': (room.roomType ?? '').trim().isEmpty ? null : room.roomType!.trim(),
      'rate': room.rate,
      'capacity': room.capacity < 1 ? 1 : room.capacity,
      'status': room.status,
      'notes': room.notes,
      'updated_at': now,
    };
    int id;
    if (room.id == null) {
      id = await _db.insert('hotel_rooms', <String, Object?>{
        ...values,
        'branch_id': BranchScope.resolveWritableBranch(room.branchId),
        'created_at': now,
      });
    } else {
      id = room.id!;
      await _db.update('hotel_rooms', values, where: 'id = ?', whereArgs: <Object?>[id]);
    }
    AppEvents.instance.notifyDataChanged('hotel');
    final rows = await _db.query('hotel_rooms', where: 'id = ?', whereArgs: <Object?>[id], limit: 1);
    return HotelRoom.fromMap(rows.first);
  }

  Future<void> deleteRoom(int id) async {
    final open = await _db.query(
      'room_bookings',
      where: "deleted_at IS NULL AND room_id = ? AND status IN ('booked', 'checked_in')",
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (open.isNotEmpty) throw const DataException('err_room_has_bookings');
    await _db.update('hotel_rooms', <String, Object?>{'deleted_at': DateTime.now().toIso8601String()},
        where: 'id = ?', whereArgs: <Object?>[id]);
    AppEvents.instance.notifyDataChanged('hotel');
  }

  // ---------- الحجوزات ----------

  static const String _select =
      'SELECT b.*, r.number AS room_number FROM room_bookings b LEFT JOIN hotel_rooms r ON r.id = b.room_id ';

  /// الحجوزات اللي بتتقاطع مع الفترة [from, to).
  Future<List<RoomBooking>> bookings({required DateTime from, required DateTime to, int? branchId, bool openOnly = false}) async {
    final args = <Object?>[_day(to).toIso8601String(), _day(from).toIso8601String()];
    var where = 'b.deleted_at IS NULL AND b.check_in < ? AND b.check_out > ?';
    if (openOnly) where += " AND b.status IN ('booked', 'checked_in')";
    where += _branchWhere(branchId, args, 'b.branch_id');
    final rows = await _db.rawQuery('$_select WHERE $where ORDER BY b.check_in ASC, b.id ASC', args);
    return rows.map(RoomBooking.fromMap).toList();
  }

  Future<RoomBooking?> booking(int id) async {
    final rows = await _db.rawQuery('$_select WHERE b.id = ? AND b.deleted_at IS NULL', <Object?>[id]);
    return rows.isEmpty ? null : RoomBooking.fromMap(rows.first);
  }

  Future<RoomBooking?> findClash({required int roomId, required DateTime checkIn, required DateTime checkOut, int? ignoreId}) async {
    final marks = List<String>.filled(BookingStatus.holding.length, '?').join(',');
    final rows = await _db.rawQuery(
      '$_select WHERE b.deleted_at IS NULL AND b.room_id = ? AND b.status IN ($marks) '
      'AND b.check_in < ? AND b.check_out > ?${ignoreId == null ? '' : ' AND b.id <> ?'} LIMIT 1',
      <Object?>[
        roomId,
        ...BookingStatus.holding,
        _day(checkOut).toIso8601String(),
        _day(checkIn).toIso8601String(),
        if (ignoreId != null) ignoreId,
      ],
    );
    return rows.isEmpty ? null : RoomBooking.fromMap(rows.first);
  }

  Future<void> _checkDates(int roomId, DateTime checkIn, DateTime checkOut, {int? ignoreId}) async {
    if (!_day(checkOut).isAfter(_day(checkIn))) throw const DataException('err_booking_dates');
    final room = await _db.query('hotel_rooms', where: 'id = ? AND deleted_at IS NULL', whereArgs: <Object?>[roomId], limit: 1);
    if (room.isEmpty) throw const DataException('err_room_not_found');
    if (room.first['status'] == RoomStatus.outOfService) throw const DataException('err_room_out_of_service');
    final clash = await findClash(roomId: roomId, checkIn: checkIn, checkOut: checkOut, ignoreId: ignoreId);
    if (clash != null) {
      throw DataException('err_booking_clash', <String, Object>{'name': clash.guestName});
    }
  }

  Future<RoomBooking> book({
    required int roomId,
    required String guestName,
    String? guestPhone,
    int? subscriberId,
    int guests = 1,
    required DateTime checkIn,
    required DateTime checkOut,
    required double rate,
    String source = 'phone',
    String? notes,
    int? branchId,
  }) async {
    if (guestName.trim().isEmpty) throw const DataException('err_appt_customer_required');
    if (rate < 0) throw const DataException('err_price_negative');
    await _checkDates(roomId, checkIn, checkOut);
    final now = DateTime.now().toIso8601String();
    final id = await _db.insert('room_bookings', <String, Object?>{
      ...CurrentActor.columns,
      'branch_id': BranchScope.resolveWritableBranch(branchId),
      'room_id': roomId,
      'subscriber_id': subscriberId,
      'guest_name': guestName.trim(),
      'guest_phone': (guestPhone ?? '').trim().isEmpty ? null : guestPhone!.trim(),
      'guests': guests < 1 ? 1 : guests,
      'check_in': _day(checkIn).toIso8601String(),
      'check_out': _day(checkOut).toIso8601String(),
      'rate': rate,
      'status': BookingStatus.booked,
      'source': source,
      'notes': (notes ?? '').trim().isEmpty ? null : notes!.trim(),
      'created_at': now,
      'updated_at': now,
    });
    AppEvents.instance.notifyDataChanged('hotel');
    return (await booking(id))!;
  }

  Future<RoomBooking> _requireOpen(int id) async {
    final b = await booking(id);
    if (b == null) throw const DataException('err_booking_not_found');
    if (!b.isOpen) throw const DataException('err_booking_closed');
    return b;
  }

  /// تغيير التواريخ أو الغرفة لحجز مفتوح (تمديد أو تقصير الإقامة).
  Future<RoomBooking> changeDates(int id, {required DateTime checkIn, required DateTime checkOut, int? roomId}) async {
    final b = await _requireOpen(id);
    final room = roomId ?? b.roomId;
    await _checkDates(room, checkIn, checkOut, ignoreId: id);
    await _db.update(
      'room_bookings',
      <String, Object?>{
        'room_id': room,
        'check_in': _day(checkIn).toIso8601String(),
        'check_out': _day(checkOut).toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    AppEvents.instance.notifyDataChanged('hotel');
    return (await booking(id))!;
  }

  Future<RoomBooking> setStatus(int id, String status) async {
    if (status == BookingStatus.checkedOut || status == BookingStatus.booked || !BookingStatus.all.contains(status)) {
      throw const DataException('err_booking_bad_status');
    }
    final b = await _requireOpen(id);
    if (status == BookingStatus.noShow && b.status == BookingStatus.checkedIn) {
      throw const DataException('err_booking_bad_status');
    }
    await _db.update('room_bookings', <String, Object?>{'status': status, 'updated_at': DateTime.now().toIso8601String()},
        where: 'id = ?', whereArgs: <Object?>[id]);
    AppEvents.instance.notifyDataChanged('hotel');
    return (await booking(id))!;
  }

  /// المغادرة: فاتورة إقامة (عدد الليالي × سعر الليلة) وقفل الحجز.
  Future<RoomBooking> checkOut(int id, {String paymentMethod = 'cash', double? paidAmount, DateTime? at}) async {
    final b = await _requireOpen(id);
    int? saleId;
    if (b.total > 0) {
      final sale = await _sales.createSale(
        subscriberId: b.subscriberId,
        customerName: b.guestName,
        items: <SaleItemDraft>[
          SaleItemDraft.service(
            productName: hlt('hl_invoice_line', <String, Object>{'room': b.roomNumber ?? '${b.roomId}', 'n': b.nights}),
            quantity: b.nights.toDouble(),
            unitPrice: b.rate,
          ),
        ],
        paymentMethod: paymentMethod,
        paidAmount: paidAmount ?? b.total,
        branchId: b.branchId,
        orderType: 'room',
        saleDate: at,
        idempotencyKey: 'room-booking-$id',
      );
      saleId = sale.id;
    }
    await _db.update(
      'room_bookings',
      <String, Object?>{'status': BookingStatus.checkedOut, 'sale_id': saleId, 'updated_at': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    AppEvents.instance.notifyDataChanged('hotel');
    return (await booking(id))!;
  }
}
