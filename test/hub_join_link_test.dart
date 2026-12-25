import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/repositories/settings_repository.dart';
import 'package:library_management/services/sync/hub_client_mode.dart';
import 'package:library_management/services/sync/hub_join_html.dart';
import 'package:library_management/services/sync/hub_join_link.dart';
import 'package:library_management/services/sync/hub_login_flow.dart';
import 'package:library_management/services/sync/lan_sync_hub.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  group('join link parsing', () {
    test('builds the http join URL and the app deep link', () {
      expect(
        buildHubJoinUrl('http://192.168.1.94:8090/', '123456'),
        'http://192.168.1.94:8090/join?pin=123456',
      );
      expect(buildHubJoinUrl('http://192.168.1.94:8090', ''), 'http://192.168.1.94:8090/join');

      final deep = buildHubAppDeepLink('http://192.168.1.94:8090', '123456');
      expect(deep, startsWith('pallylm://hub?'));
      final parsed = parseHubJoinLink(deep);
      expect(parsed, isNotNull);
      expect(parsed!.hubUrl, 'http://192.168.1.94:8090');
      expect(parsed.pin, '123456');
    });

    test('parses an http /join link into server URL + pin', () {
      final parsed = parseHubJoinLink('http://192.168.1.94:8090/join?pin=abc123');
      expect(parsed, isNotNull);
      expect(parsed!.hubUrl, 'http://192.168.1.94:8090');
      expect(parsed.pin, 'abc123');
      expect(parseHubJoinLink('https://10.0.0.5:8090/join/?pin=99')!.pin, '99');
      expect(parseHubJoinLink('https://10.0.0.5:8090/join/')!.hubUrl, 'https://10.0.0.5:8090');
    });

    test('parses pallylm://hub with encoded and plain url values', () {
      final encoded = parseHubJoinLink(
        'pallylm://hub?url=http%3A%2F%2F192.168.1.94%3A8090&pin=654321',
      );
      expect(encoded!.hubUrl, 'http://192.168.1.94:8090');
      expect(encoded.pin, '654321');

      final plain = parseHubJoinLink('pallylm://hub?url=http://192.168.1.94:8090&pin=11');
      expect(plain!.hubUrl, 'http://192.168.1.94:8090');
      expect(plain.pin, '11');
    });

    test('rejects links that are not hub joins', () {
      expect(parseHubJoinLink(''), isNull);
      expect(parseHubJoinLink('http://192.168.1.94:8090/menu'), isNull);
      expect(parseHubJoinLink('pallylm://other?url=http://x:8090'), isNull);
      expect(parseHubJoinLink('pallylm://hub?pin=123'), isNull);
      expect(parseHubJoinLink('not a url'), isNull);
    });

    test('typing a /join link in the server field resolves to the base URL', () {
      expect(
        normalizeHubUrl('http://192.168.1.94:8090/join?pin=123'),
        'http://192.168.1.94:8090',
      );
      final target = resolveHubJoinInput('http://192.168.1.94:8090/join?pin=123');
      expect(target.hubUrl, 'http://192.168.1.94:8090');
      expect(target.pin, '123');
      expect(resolveHubJoinInput('192.168.1.94:8090').hubUrl, 'http://192.168.1.94:8090');
    });

    test('applyHubJoinTarget pre-fills hub URL and PIN in the client config', () {
      const current = HubClientConfig(
        mode: HubDeviceMode.standalone,
        hubUrl: '',
        token: '',
        username: '',
      );
      final updated = applyHubJoinTarget(
        current,
        const HubJoinTarget(hubUrl: 'http://192.168.1.94:8090/', pin: '123456'),
      );
      expect(updated.hubUrl, 'http://192.168.1.94:8090');
      expect(updated.pin, '123456');
      expect(updated.isConfigured, isFalse);

      final decoded = HubClientConfig.decode(updated.encode());
      expect(decoded.hubUrl, 'http://192.168.1.94:8090');
      expect(decoded.pin, '123456');
    });
  });

  group('join landing page', () {
    test('has ar/en text, open-app button, join URL, PIN and copy buttons', () {
      final html = buildHubJoinHtml(
        hubUrl: 'http://192.168.1.94:8090',
        pin: '123456',
        deviceName: 'جهاز المكتبة',
      );
      expect(html, contains('افتح التطبيق'));
      expect(html, contains('Open App'));
      expect(html, contains('http://192.168.1.94:8090/join?pin=123456'));
      expect(html, contains('123456'));
      expect(html, contains('pallylm://hub'));
      expect(html, contains('id="openApp"'));
      expect(html, contains('id="copyPin"'));
      expect(html, contains('id="copyUrl"'));
      expect(html, contains('dir="rtl"'));
      expect(html, contains('viewport'));
      expect(html, contains('جهاز المكتبة'));
    });

    test('escapes injected values and hides the open button when PIN is invalid', () {
      final html = buildHubJoinHtml(
        hubUrl: 'http://192.168.1.94:8090',
        pin: '<b>12</b>',
        deviceName: '<script>alert(1)</script>',
        pinValid: false,
      );
      expect(html, isNot(contains('<script>alert(1)</script>')));
      expect(html, contains('&lt;script&gt;alert(1)&lt;/script&gt;'));
      expect(html, contains('&lt;b&gt;12&lt;/b&gt;'));
      expect(html, contains('class="primary disabled"'));
      expect(html, contains('href="#"'));
    });
  });

  group('hub /join endpoint', () {
    sqfliteFfiInit();

    late AppDatabase db;
    late LanSyncHub hub;
    late int port;
    const token = 'pin123456';

    setUp(() async {
      db = await AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi);
      hub = LanSyncHub(appDatabase: db, settingsRepository: SettingsRepository(db));
      await hub.ensureDeviceId();
      final probe = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
      port = probe.port;
      await probe.close();
      final ok = await hub.start(port: port, token: token);
      expect(ok, isTrue);
    });

    tearDown(() async {
      await hub.dispose();
      await db.close();
    });

    test('serves the join page without auth and still guards the API', () async {
      final client = HttpClient();
      try {
        final req = await client.getUrl(Uri.parse('http://127.0.0.1:$port/join?pin=$token'));
        final res = await req.close();
        final body = await utf8.decoder.bind(res).join();
        expect(res.statusCode, 200);
        expect(res.headers.contentType?.primaryType, 'text');
        expect(res.headers.contentType?.subType, 'html');
        expect(body, contains('افتح التطبيق'));
        expect(body, contains('/join?pin=$token'));
        expect(body, contains('pallylm://hub?url='));

        final apiReq = await client.getUrl(Uri.parse('http://127.0.0.1:$port/api/sync/ping'));
        final apiRes = await apiReq.close();
        await apiRes.drain<void>();
        expect(apiRes.statusCode, 401);
      } finally {
        client.close(force: true);
      }
    });

    test('marks a wrong PIN as invalid on the join page', () async {
      final client = HttpClient();
      try {
        final req = await client.getUrl(Uri.parse('http://127.0.0.1:$port/join?pin=wrong'));
        final res = await req.close();
        final body = await utf8.decoder.bind(res).join();
        expect(res.statusCode, 200);
        expect(body, contains('id="pinWarn"'));
        expect(body, isNot(contains('id="pinWarn" hidden')));
      } finally {
        client.close(force: true);
      }
    });
  });
}
