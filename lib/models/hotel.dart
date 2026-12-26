import '../utils/type_parsers.dart';

class RoomStatus {
  RoomStatus._();
  static const String available = 'available';
  static const String outOfService = 'out_of_service';
}

class BookingStatus {
  BookingStatus._();
  static const String booked = 'booked';
  static const String checkedIn = 'checked_in';
  static const String checkedOut = 'checked_out';
  static const String cancelled = 'cancelled';
  static const String noShow = 'no_show';

  static const List<String> all = <String>[booked, checkedIn, checkedOut, cancelled, noShow];

  /// الحالات اللي بتحجز الغرفة (تمنع حجزًا متقاطعًا).
  static const Set<String> holding = <String>{booked, checkedIn, checkedOut};
}

class HotelRoom {
  const HotelRoom({
    this.id,
    this.branchId,
    required this.number,
    this.roomType,
    this.rate = 0,
    this.capacity = 2,
    this.status = RoomStatus.available,
    this.notes,
  });

  final int? id;
  final int? branchId;
  final String number;
  final String? roomType;
  final double rate;
  final int capacity;
  final String status;
  final String? notes;

  bool get inService => status != RoomStatus.outOfService;

  factory HotelRoom.fromMap(Map<String, dynamic> map) => HotelRoom(
        id: parseIntOrNull(map['id']),
        branchId: parseIntOrNull(map['branch_id']),
        number: (map['number'] as String?) ?? '',
        roomType: map['room_type'] as String?,
        rate: ((map['rate'] as num?) ?? 0).toDouble(),
        capacity: parseIntOrNull(map['capacity']) ?? 2,
        status: (map['status'] as String?) ?? RoomStatus.available,
        notes: map['notes'] as String?,
      );
}

class RoomBooking {
  const RoomBooking({
    this.id,
    this.branchId,
    required this.roomId,
    this.roomNumber,
    this.subscriberId,
    required this.guestName,
    this.guestPhone,
    this.guests = 1,
    required this.checkIn,
    required this.checkOut,
    this.rate = 0,
    this.status = BookingStatus.booked,
    this.source = 'phone',
    this.saleId,
    this.notes,
  });

  final int? id;
  final int? branchId;
  final int roomId;
  final String? roomNumber;
  final int? subscriberId;
  final String guestName;
  final String? guestPhone;
  final int guests;

  /// تاريخ الوصول والمغادرة (أول اليوم). عدد الليالي = الفرق بالأيام.
  final DateTime checkIn;
  final DateTime checkOut;
  final double rate;
  final String status;
  final String source;
  final int? saleId;
  final String? notes;

  int get nights {
    final n = DateTime(checkOut.year, checkOut.month, checkOut.day)
        .difference(DateTime(checkIn.year, checkIn.month, checkIn.day))
        .inDays;
    return n < 1 ? 1 : n;
  }

  double get total => nights * rate;
  bool get isOpen => status == BookingStatus.booked || status == BookingStatus.checkedIn;

  factory RoomBooking.fromMap(Map<String, dynamic> map) => RoomBooking(
        id: parseIntOrNull(map['id']),
        branchId: parseIntOrNull(map['branch_id']),
        roomId: parseIntOrNull(map['room_id']) ?? 0,
        roomNumber: map['room_number'] as String?,
        subscriberId: parseIntOrNull(map['subscriber_id']),
        guestName: (map['guest_name'] as String?) ?? '',
        guestPhone: map['guest_phone'] as String?,
        guests: parseIntOrNull(map['guests']) ?? 1,
        checkIn: parseDate(map['check_in']) ?? DateTime.now(),
        checkOut: parseDate(map['check_out']) ?? DateTime.now(),
        rate: ((map['rate'] as num?) ?? 0).toDouble(),
        status: (map['status'] as String?) ?? BookingStatus.booked,
        source: (map['source'] as String?) ?? 'phone',
        saleId: parseIntOrNull(map['sale_id']),
        notes: map['notes'] as String?,
      );
}
