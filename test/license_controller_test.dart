import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/services/licensing/license_api.dart';
import 'package:library_management/services/licensing/license_plans.dart';
import 'package:library_management/services/licensing/license_token.dart';
import 'package:library_management/services/licensing/secure_kv.dart';
import 'package:library_management/state/license_controller.dart';

// Made by functions/licensing (Node) with a throwaway key, to prove both sides
// read the same format.
const String _nodePub = 'r98pkXX6ccrSX_oBg_X44yD7-I77VdCDtv_tOGuY9zo';
const String _nodeToken =
    'eyJ2IjoxLCJpZCI6ImFjdDEiLCJraW5kIjoicGFpZCIsInRpZXIiOiJwcm8iLCJwbGFuIjoieWVhcmx5IiwiZGV2IjoiYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYSIsInRlbmFudCI6InRlYW0xIiwiaWF0IjoxNzk2MDgzMjAwLCJleHAiOjE4Mjc2MTkyMDB9.FVV8qsEjF6HV_LNaJmdMeIOp_7BwJ7d9igx5foOfz_zJLMiCff0QeJ7B_xMRqee7UG2vWNDh0D-sCQwhpTm7Bw';
const String _nodeTime =
    'eyJ0IjoxNzk4NzYxNjAwLCJub25jZSI6IjAxMjM0NTY3ODlhYmNkZWYifQ.uvqciGNNn3MI3SGbUhG648p2d-6sYJkPxijFap2jiK5k_4nuHusD50DdpCnRU6B6mKaCGabYF-PAXXxOhzBXBw';

String _b64(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

/// Mirrors functions/licensing/src/main.js closely enough to drive the app side.
class FakeLicenseServer implements LicenseApi {
  FakeLicenseServer(this.keyPair, this.clock);

  final SimpleKeyPair keyPair;
  DateTime Function() clock;
  final Map<String, Map<String, Object?>> codes = <String, Map<String, Object?>>{};
  final List<Map<String, Object?>> activations = <Map<String, Object?>>[];
  bool offline = false;
  int _n = 0;

  Future<String> _sign(Map<String, Object?> payload) async {
    final body = _b64(utf8.encode(jsonEncode(payload)));
    final sig = await Ed25519().sign(utf8.encode(body), keyPair: keyPair);
    return '$body.${_b64(sig.bytes)}';
  }

  Future<String> _token(Map<String, Object?> a) => _sign(<String, Object?>{
        'v': 1,
        'id': a['id'],
        'kind': a['kind'],
        'tier': a['tier'],
        'plan': a['plan'],
        'dev': a['device'],
        'tenant': null,
        'iat': (a['iat']! as DateTime).millisecondsSinceEpoch ~/ 1000,
        'exp': a['exp'] == null ? null : (a['exp']! as DateTime).millisecondsSinceEpoch ~/ 1000,
      });

  @override
  Future<LicenseApiResult> call(String action, Map<String, Object?> body) async {
    if (offline) throw const LicenseApiException('NETWORK');
    final now = clock().toUtc();
    final out = <String, dynamic>{};
    out['time'] = await _sign(<String, Object?>{'t': now.millisecondsSinceEpoch ~/ 1000, 'nonce': body['nonce']});
    final device = body['device'] as String?;
    switch (action) {
      case 'trial':
        var trial = activations.where((a) => a['kind'] == 'trial' && a['device'] == device).firstOrNull;
        trial ??= () {
          final a = <String, Object?>{
            'id': 't${_n++}', 'kind': 'trial', 'tier': 'pro', 'plan': 'trial', 'device': device,
            'iat': now, 'exp': now.add(const Duration(days: 14)), 'revoked': false,
          };
          activations.add(a);
          return a;
        }();
        out['token'] = await _token(trial);
        return LicenseApiResult(status: 200, body: out);
      case 'redeem':
        final code = codes.remove((body['code'] as String).toUpperCase());
        if (code == null) return LicenseApiResult(status: 404, body: <String, dynamic>{...out, 'error': 'INVALID_CODE'});
        final days = code['days']! as int;
        final a = <String, Object?>{
          'id': 'a${_n++}', 'kind': 'paid', 'tier': code['tier'], 'plan': code['plan'], 'device': device,
          'iat': now, 'exp': days == 0 ? null : now.add(Duration(days: days)), 'revoked': false,
        };
        activations.add(a);
        out['token'] = await _token(a);
        return LicenseApiResult(status: 200, body: out);
      case 'status':
        final paid = activations.lastWhere(
          (a) => a['kind'] == 'paid' && a['device'] == device && a['revoked'] != true,
          orElse: () => <String, Object?>{},
        );
        final trial = activations.where((a) => a['kind'] == 'trial' && a['device'] == device).firstOrNull;
        if (paid.isNotEmpty) {
          out['token'] = await _token(paid);
        } else if (trial != null) {
          out['token'] = await _token(trial);
        } else {
          out['token'] = null;
        }
        return LicenseApiResult(status: 200, body: out);
    }
    return LicenseApiResult(status: 400, body: <String, dynamic>{...out, 'error': 'BAD_REQUEST'});
  }
}

void main() {
  late SimpleKeyPair keyPair;
  late String publicKey;
  late DateTime wallClock;
  late MemorySecureKeyValue store;
  late FakeLicenseServer server;
  const deviceA = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
  const deviceB = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

  setUp(() async {
    keyPair = await Ed25519().newKeyPair();
    publicKey = _b64((await keyPair.extractPublicKey()).bytes);
    wallClock = DateTime.utc(2026, 12, 1, 10);
    store = MemorySecureKeyValue();
    server = FakeLicenseServer(keyPair, () => wallClock);
  });

  LicenseController controller({String device = deviceA, MemorySecureKeyValue? on}) => LicenseController(
        store: on ?? store,
        verifier: LicenseVerifier(publicKey: publicKey),
        api: server,
        deviceId: () async => device,
        integrityCheck: () async => true,
        now: () => wallClock,
        tickInterval: const Duration(days: 1),
      );

  test('a token signed by the Node function verifies in the app', () async {
    final verifier = LicenseVerifier(publicKey: _nodePub);
    final token = await verifier.verify(_nodeToken);
    expect(token, isNotNull);
    expect(token!.tier, LicenseTier.pro);
    expect(token.plan, 'yearly');
    expect(token.expiresAt, DateTime.utc(2027, 12, 1));
    expect(await verifier.verifyServerTime(_nodeTime, '0123456789abcdef'), DateTime.utc(2027, 1, 1));
    expect(await verifier.verifyServerTime(_nodeTime, 'another-nonce-xx'), isNull);
    final parts = _nodeToken.split('.');
    final edited = utf8.decode(base64Url.decode(base64Url.normalize(parts[0]))).replaceAll('"pro"', '"enterprise"');
    expect(await verifier.verify('${_b64(utf8.encode(edited))}.${parts[1]}'), isNull);
  });

  test('first run online starts a 14-day trial, offline it stays locked', () async {
    server.offline = true;
    final c = controller();
    await c.load();
    await c.refreshOnline();
    expect(c.access, LicenseAccess.needsActivation);
    expect(c.isLocked, isTrue);

    server.offline = false;
    await c.refreshOnline();
    expect(c.access, LicenseAccess.trial);
    expect(c.state.tier, LicenseTier.pro);
    c.dispose();
  });

  test('a code works once, binds to the device and expires on time offline', () async {
    server.codes['CODE1'] = <String, Object?>{'tier': 'enterprise', 'plan': 'monthly', 'days': 30};
    final c = controller();
    await c.load();
    expect(await c.activate('code1'), isNull);
    expect(c.access, LicenseAccess.active);
    expect(c.state.hasFeature(LicenseFeature.multiBranch), isTrue);

    // Burned: a second device can't use it.
    final other = controller(device: deviceB, on: MemorySecureKeyValue());
    await other.load();
    expect(await other.activate('CODE1'), 'INVALID_CODE');

    // Copying the stored license to another device doesn't work.
    final copied = controller(device: deviceB, on: MemorySecureKeyValue()..values.addAll(store.values));
    server.offline = true;
    await copied.load();
    expect(copied.token?.id, isNot(c.token?.id));

    // Offline, 30 days later, it locks.
    wallClock = wallClock.add(const Duration(days: 30, minutes: 1));
    final later = controller();
    await later.load();
    expect(later.access, LicenseAccess.expired);
    expect(later.isLocked, isTrue);
    c.dispose();
    other.dispose();
    copied.dispose();
    later.dispose();
  });

  test('turning the clock back locks the app until the time is right', () async {
    server.codes['CODE2'] = <String, Object?>{'tier': 'pro', 'plan': 'monthly', 'days': 30};
    final c = controller();
    await c.load();
    await c.activate('CODE2');
    c.dispose();

    server.offline = true;
    wallClock = wallClock.add(const Duration(days: 29));
    final day29 = controller();
    await day29.load();
    expect(day29.access, LicenseAccess.active);
    day29.dispose();

    wallClock = wallClock.subtract(const Duration(days: 20));
    final rolledBack = controller();
    await rolledBack.load();
    expect(rolledBack.access, LicenseAccess.clockTampered);
    rolledBack.dispose();
  });

  test('lifetime never expires and a staff device follows the server', () async {
    server.codes['LIFE'] = <String, Object?>{'tier': 'enterprise', 'plan': 'lifetime', 'days': 0};
    final hub = controller();
    await hub.load();
    await hub.activate('LIFE');
    expect(hub.state.expiresAt, isNull);
    expect(hub.tokenForRelay, isNotNull);

    server.offline = true;
    final staffStore = MemorySecureKeyValue();
    final staff = controller(device: deviceB, on: staffStore);
    await staff.load();
    expect(staff.isLocked, isTrue);
    await staff.acceptRelayed(hub.tokenForRelay);
    expect(staff.access, LicenseAccess.active);
    expect(staff.viaServer, isTrue);

    // Away from the shop server for more than a day: locked again.
    wallClock = wallClock.add(const Duration(hours: 25));
    final staffLater = controller(device: deviceB, on: staffStore);
    await staffLater.load();
    expect(staffLater.isLocked, isTrue);
    hub.dispose();
    staff.dispose();
    staffLater.dispose();
  });

  test('a re-signed copy of the app is locked', () async {
    final c = LicenseController(
      store: store,
      verifier: LicenseVerifier(publicKey: publicKey),
      api: server,
      deviceId: () async => deviceA,
      integrityCheck: () async => false,
      now: () => wallClock,
    );
    await c.load();
    expect(c.access, LicenseAccess.appModified);
    expect(c.isLocked, isTrue);
    c.dispose();
  });

  test('a build without the public key is not locked', () async {
    final c = LicenseController(
      store: store,
      verifier: LicenseVerifier(publicKey: ''),
      deviceId: () async => deviceA,
      integrityCheck: () async => true,
      now: () => wallClock,
    );
    await c.load();
    expect(c.access, LicenseAccess.unconfigured);
    expect(c.isLocked, isFalse);
    c.dispose();
  });
}
