import 'secure_kv.dart';

/// ساعة محمية من الرجوع بالوقت: بتحفظ أعلى وقت شافته (في التخزين الآمن)،
/// ولو ساعة الجهاز رجعت ورا عنه بأكتر من [tolerance] بنعتبر الوقت متلاعب فيه
/// والاشتراك بيقفل لحد ما الساعة تتظبط.
class TrustedClock {
  TrustedClock(this._store, {DateTime Function()? now, this.tolerance = const Duration(minutes: 10)})
      : _now = now ?? DateTime.now;

  static const String kFloor = 'clock_floor';

  final SecureKeyValue _store;
  final DateTime Function() _now;
  final Duration tolerance;
  DateTime? _floor;
  DateTime? _lastSaved;

  DateTime? get floor => _floor;

  Future<void> load() async {
    final raw = await _store.read(kFloor);
    final ms = int.tryParse(raw ?? '');
    _floor = ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }

  /// ساعة الجهاز رجعت ورا آخر وقت معروف؟
  bool get tampered {
    final f = _floor;
    if (f == null) return false;
    return _now().toUtc().isBefore(f.subtract(tolerance));
  }

  /// الوقت اللي بنحسب بيه الانتهاء: الأكبر بين ساعة الجهاز وآخر وقت معروف.
  DateTime get now {
    final local = _now().toUtc();
    final f = _floor;
    return f != null && f.isAfter(local) ? f : local;
  }

  /// بيرفع آخر وقت معروف لوقت الجهاز الحالي (لو مش متلاعب فيه).
  Future<void> tick() async {
    if (tampered) return;
    final local = _now().toUtc();
    if (_floor == null || local.isAfter(_floor!)) {
      _floor = local;
      final last = _lastSaved;
      if (last == null || local.difference(last) >= const Duration(minutes: 1)) {
        _lastSaved = local;
        await _store.write(kFloor, '${local.millisecondsSinceEpoch}');
      }
    }
  }

  /// وقت موقّع من السيرفر: هو المرجع. بيصلّح الحد حتى لو كان متقدم بالغلط.
  Future<void> applyServerTime(DateTime server) async {
    _floor = server.toUtc();
    _lastSaved = _floor;
    await _store.write(kFloor, '${_floor!.millisecondsSinceEpoch}');
  }

  /// بيحفظ آخر وقت قبل قفل التطبيق.
  Future<void> flush() async {
    final f = _floor;
    if (f != null) await _store.write(kFloor, '${f.millisecondsSinceEpoch}');
  }
}
