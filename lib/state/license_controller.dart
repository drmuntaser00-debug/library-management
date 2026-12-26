import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../services/licensing/app_integrity.dart';
import '../services/licensing/device_fingerprint.dart';
import '../services/licensing/license_api.dart';
import '../services/licensing/license_plans.dart';
import '../services/licensing/license_token.dart';
import '../services/licensing/secure_kv.dart';
import '../services/licensing/trusted_clock.dart';

/// وضع الاشتراك على الجهاز ده.
enum LicenseAccess {
  /// نسخة اتبنت من غير مفتاح الاشتراكات (نسخة تطوير): مفيش قفل.
  unconfigured,

  /// لسه مفيش تجربة ولا اشتراك: محتاج كود أو تجربة مجانية.
  needsActivation,
  trial,
  active,

  /// الاشتراك أو التجربة خلصت: كل حاجة مقفولة لحد كود جديد.
  expired,

  /// ساعة الجهاز اترجعت لورا: مقفول لحد ما تتظبط.
  clockTampered,

  /// نسخة التطبيق دي متعدّل فيها (موقّعة بمفتاح غير مفتاحنا).
  appModified,
}

/// حالة الاشتراك: شهادة موقّعة من السيرفر ومربوطة بالجهاز، محفوظة في التخزين
/// الآمن، وبتتحسب بساعة محمية من الرجوع بالوقت، فبتقفل في ميعادها حتى أوفلاين.
class LicenseController extends ChangeNotifier {
  LicenseController({
    SecureKeyValue? store,
    LicenseVerifier? verifier,
    this.api,
    Future<String> Function()? deviceId,
    Future<bool> Function()? integrityCheck,
    DateTime Function()? now,
    this.tickInterval = const Duration(seconds: 30),
    this.relayMaxAge = const Duration(hours: 24),
  })  : _store = store ?? FlutterSecureKeyValue(),
        _verifier = verifier ?? LicenseVerifier(),
        _integrityCheck = integrityCheck ?? appIntegrityOk,
        _now = now ?? DateTime.now {
    _clock = TrustedClock(_store, now: _now);
    _deviceId = deviceId ?? DeviceFingerprint(_store).get;
  }

  static const String kToken = 'token';
  static const String kRelayedToken = 'relayed_token';
  static const String kRelayedAt = 'relayed_at';

  final SecureKeyValue _store;
  final LicenseVerifier _verifier;
  final DateTime Function() _now;
  final Future<bool> Function() _integrityCheck;
  bool _integrityOk = true;
  late final TrustedClock _clock;
  late final Future<String> Function() _deviceId;
  final Duration tickInterval;
  final Duration relayMaxAge;

  /// نداء دالة الاشتراكات (بيتحط بعد تجهيز Appwrite).
  LicenseApi? api;

  /// المحل في السحابة (لو صاحب المحل داخل)، عشان الاشتراك يتسجل باسمه.
  String? Function()? tenantProvider;

  LicenseToken? _own;
  LicenseToken? _relayed;
  DateTime? _relayedAt;
  String? _device;
  Timer? _ticker;
  Timer? _expiryTimer;
  bool _loaded = false;
  bool _busy = false;
  bool _trialTried = false;
  bool _disposed = false;
  Future<void> _queue = Future<void>.value();

  /// عمليات الشبكة بتمشي واحدة ورا التانية، عشان رد قديم ما يغطيش على أحدث.
  Future<T> _serial<T>(Future<T> Function() op) {
    final next = _queue.then((_) => op());
    _queue = next.then((_) {}, onError: (_) {});
    return next;
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  LicenseAccess access = LicenseAccess.needsActivation;
  LicenseState state = _locked(DateTime.now());

  bool get loaded => _loaded;
  bool get busy => _busy;
  bool get configured => _verifier.configured;
  String? get deviceId => _device;

  /// الشهادة اللي شغالين بيها دلوقتي (بتاعة الجهاز أو جاية من سيرفر المحل).
  LicenseToken? get token => _effective();
  bool get viaServer => _effective() != null && identical(_effective(), _relayed);

  bool get isLocked =>
      access == LicenseAccess.needsActivation ||
      access == LicenseAccess.expired ||
      access == LicenseAccess.clockTampered ||
      access == LicenseAccess.appModified;

  /// الشهادة اللي سيرفر الشبكة بيبعتها للأجهزة المتصلة بيه.
  String? get tokenForRelay {
    final own = _own;
    if (own == null || isLocked) return null;
    return own.raw;
  }

  static LicenseState _locked(DateTime now) => LicenseState(
        tier: LicenseTier.basic,
        plan: LicensePlans.basic,
        isTrial: false,
        activated: false,
        now: now,
      );

  Future<void> load() async {
    try {
      _integrityOk = await _integrityCheck();
    } catch (_) {
      _integrityOk = false;
    }
    try {
      await _clock.load();
      _device = await _deviceId();
      _own = await _readToken(kToken, requireDevice: true);
      _relayed = await _readToken(kRelayedToken, requireDevice: false);
      _relayedAt = DateTime.tryParse(await _store.read(kRelayedAt) ?? '');
      await _clock.tick();
    } catch (_) {
      // التخزين الآمن مش متاح: نفضل مقفولين لحد ما يتفعل.
    }
    _loaded = true;
    _evaluate();
    _ticker?.cancel();
    _ticker = Timer.periodic(tickInterval, (_) => _onTick());
    unawaited(refreshOnline());
  }

  Future<LicenseToken?> _readToken(String key, {required bool requireDevice}) async {
    final raw = await _store.read(key);
    if (raw == null || raw.isEmpty) return null;
    final token = await _verifier.verify(raw);
    if (token == null) return null;
    if (requireDevice && token.device != _device) return null;
    return token;
  }

  Future<void> _onTick() async {
    await _clock.tick();
    _evaluate();
  }

  LicenseToken? _effective() {
    final now = _clock.now;
    final relayed = _relayed;
    final relayedAt = _relayedAt;
    final relayFresh = relayed != null &&
        relayedAt != null &&
        now.difference(relayedAt) <= relayMaxAge &&
        !relayed.isExpiredAt(now);
    final own = _own;
    if (own != null && !own.isExpiredAt(now)) {
      // اشتراك الجهاز نفسه أولى، إلا لو تجربة وسيرفر المحل عنده اشتراك مدفوع.
      if (own.isTrial && relayFresh && !relayed.isTrial) return relayed;
      return own;
    }
    if (relayFresh) return relayed;
    return own ?? (relayed != null && relayedAt != null && now.difference(relayedAt) <= relayMaxAge ? relayed : null);
  }

  void _evaluate() {
    final before = access;
    final beforeExpiry = state.expiresAt;
    final now = _clock.now;
    if (!configured) {
      access = LicenseAccess.unconfigured;
      state = LicenseState(
        tier: LicenseTier.enterprise,
        plan: LicensePlans.enterprise,
        isTrial: false,
        activated: true,
        now: now,
      );
    } else if (!_integrityOk) {
      access = LicenseAccess.appModified;
      state = _locked(now);
    } else if (_clock.tampered) {
      access = LicenseAccess.clockTampered;
      state = _locked(now);
    } else {
      final token = _effective();
      if (token == null) {
        access = LicenseAccess.needsActivation;
        state = _locked(now);
      } else if (token.isExpiredAt(now)) {
        access = LicenseAccess.expired;
        state = LicenseState(
          tier: LicenseTier.basic,
          plan: LicensePlans.basic,
          isTrial: token.isTrial,
          activated: false,
          expiresAt: token.expiresAt?.toLocal(),
          now: now,
        );
      } else {
        access = token.isTrial ? LicenseAccess.trial : LicenseAccess.active;
        state = LicenseState(
          tier: token.tier,
          plan: LicensePlans.forTier(token.tier),
          isTrial: token.isTrial,
          activated: !token.isTrial,
          expiresAt: token.expiresAt?.toLocal(),
          now: now,
        );
      }
    }
    _scheduleExpiry();
    if (before != access || beforeExpiry != state.expiresAt) notifyListeners();
  }

  /// قفل في نفس لحظة الانتهاء، مش بعدها بدورة كاملة.
  void _scheduleExpiry() {
    _expiryTimer?.cancel();
    final end = _effective()?.expiresAt;
    if (end == null || isLocked) return;
    final wait = end.difference(_clock.now);
    if (wait.isNegative || wait > const Duration(days: 20)) return;
    _expiryTimer = Timer(wait + const Duration(milliseconds: 200), _evaluate);
  }

  String _nonce() {
    final rnd = Random.secure();
    return List<int>.generate(16, (_) => rnd.nextInt(256)).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  Future<LicenseApiResult?> _call(String action, Map<String, Object?> body) async {
    final client = api;
    if (client == null) throw const LicenseApiException('NETWORK');
    final nonce = _nonce();
    final result = await client.call(action, <String, Object?>{...body, 'nonce': nonce});
    final time = result.body['time'];
    if (time is String) {
      final server = await _verifier.verifyServerTime(time, nonce);
      if (server != null) await _clock.applyServerTime(server);
    }
    return result;
  }

  Future<String?> _acceptOwn(LicenseApiResult result) async {
    if (!result.ok) return result.error ?? 'SERVER_ERROR';
    final raw = result.body['token'];
    if (raw is! String) return 'SERVER_ERROR';
    final token = await _verifier.verify(raw);
    if (token == null) return 'BAD_SIGNATURE';
    if (token.device != _device) return 'DEVICE_MISMATCH';
    final current = _own;
    if (token.isTrial && current != null && !current.isTrial && !current.isExpiredAt(_clock.now)) {
      return null; // عنده اشتراك مدفوع: التجربة ما تغطيش عليه.
    }
    await _store.write(kToken, raw);
    _own = token;
    return null;
  }

  Future<String?> _guarded(Future<String?> Function() body) async {
    if (!configured) return 'NOT_CONFIGURED';
    return _serial(() => _guardedNow(body));
  }

  Future<String?> _guardedNow(Future<String?> Function() body) async {
    _busy = true;
    notifyListeners();
    try {
      _device ??= await _deviceId();
      return await body();
    } on LicenseApiException catch (e) {
      return e.code;
    } catch (_) {
      return 'SERVER_ERROR';
    } finally {
      _busy = false;
      _evaluate();
      notifyListeners();
    }
  }

  /// تفعيل كود: السيرفر بيحرق الكود ويرجّع شهادة للجهاز ده بس.
  /// بيرجّع null لو نجح، أو كود الخطأ.
  Future<String?> activate(String code) => _guarded(() async {
        final result = await _call('redeem', <String, Object?>{
          'code': code.trim(),
          'device': _device,
          'tenant': tenantProvider?.call(),
        });
        return _acceptOwn(result!);
      });

  /// تجربة مجانية مرة واحدة لكل جهاز (السيرفر فاكرها حتى لو التطبيق اتمسح).
  Future<String?> startTrial() => _guarded(() async {
        _trialTried = true;
        final result = await _call('trial', <String, Object?>{'device': _device});
        return _acceptOwn(result!);
      });

  /// لما يبقى فيه إنترنت: وقت السيرفر الموقّع، وآخر اشتراك للجهاز (لو اتجدد
  /// أو اتلغى أو التطبيق اتمسح واتنزل تاني).
  Future<void> refreshOnline() async {
    if (!configured || api == null) return;
    return _serial(_refreshNow);
  }

  Future<void> _refreshNow() async {
    try {
      _device ??= await _deviceId();
      final result = await _call('status', <String, Object?>{'device': _device});
      if (result == null || !result.ok) return;
      final raw = result.body['token'];
      if (raw is String) {
        final token = await _verifier.verify(raw);
        final current = _own;
        final newer = current == null ||
            token?.id == current.id ||
            (token != null && !token.issuedAt.isBefore(current.issuedAt));
        if (token != null && token.device == _device && token.raw != current?.raw && newer) {
          await _store.write(kToken, raw);
          _own = token;
        }
      } else if (raw == null && result.body.containsKey('token') && _own != null) {
        // السيرفر مالوش اشتراك للجهاز ده: الاشتراك اتلغى.
        await _store.delete(kToken);
        _own = null;
      }
      if (_own == null && _effective() == null && !_trialTried) {
        _trialTried = true;
        final trial = await _call('trial', <String, Object?>{'device': _device});
        if (trial != null) await _acceptOwn(trial);
      }
    } catch (_) {
      // أوفلاين: بنكمل بالشهادة المحفوظة والساعة المحمية.
    } finally {
      _evaluate();
    }
  }

  /// شهادة جاية من سيرفر الشبكة (أجهزة الموظفين المتصلة بالمحل).
  Future<void> acceptRelayed(String? raw) async {
    if (!configured) return;
    if (raw == null || raw.isEmpty) return;
    final token = await _verifier.verify(raw);
    if (token == null) return;
    _relayed = token;
    _relayedAt = _clock.now;
    // نفتح الجهاز الأول، وبعدين نحفظ: لو التخزين الآمن فشل (زي Keychain جوه
    // LiveContainer على الآيفون) الجهاز يفضل شغال لحد ما يتقفل التطبيق.
    _evaluate();
    try {
      await _store.write(kRelayedToken, raw);
      await _store.write(kRelayedAt, _relayedAt!.toIso8601String());
    } catch (_) {}
  }

  /// الجهاز اتفصل عن سيرفر المحل.
  Future<void> clearRelayed() async {
    _relayed = null;
    _relayedAt = null;
    await _store.delete(kRelayedToken);
    await _store.delete(kRelayedAt);
    _evaluate();
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    _expiryTimer?.cancel();
    unawaited(_clock.flush());
    super.dispose();
  }
}
