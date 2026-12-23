import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'sync_service.dart';

/// خطأ في الاتصال بالسيرفر أو رفض الطلب.
class SyncException implements Exception {
  const SyncException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// مصدر بيانات بعيد عبر REST:
///
/// - `POST {baseUrl}/api/sync/push` بجسم `{"changes": [...]}` ورأس
///   `Authorization: Bearer <token>`.
/// - `GET {baseUrl}/api/sync/pull?since=<ISO8601>` ويرجع `{"changes": [...]}`.
///
/// كل عنصر تغيير: `{entity, entityId, operation, updatedAt, data}`.
class HttpRemoteDataSource implements RemoteDataSource {
  HttpRemoteDataSource({
    required String baseUrl,
    required String token,
    this.timeout = const Duration(seconds: 20),
  })  : _baseUrl = baseUrl.trim(),
        _token = token.trim();

  final String _baseUrl;
  final String _token;
  final Duration timeout;

  Uri _uri(String path, [Map<String, String>? query]) {
    var base = _baseUrl;
    while (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    final uri = Uri.tryParse('$base$path');
    if (uri == null) throw const SyncException('INVALID_URL');
    return query == null ? uri : uri.replace(queryParameters: query);
  }

  @override
  Future<void> pushChanges(List<Map<String, dynamic>> changes) async {
    if (changes.isEmpty) return;
    await _send('POST', _uri('/api/sync/push'), body: <String, dynamic>{'changes': changes});
  }

  @override
  Future<List<Map<String, dynamic>>> pullChanges({required DateTime since}) async {
    final response = await _send(
      'GET',
      _uri('/api/sync/pull', <String, String>{'since': since.toUtc().toIso8601String()}),
    );
    final rawChanges = response['changes'];
    if (rawChanges is! List) return const <Map<String, dynamic>>[];
    final result = <Map<String, dynamic>>[];
    for (final item in rawChanges) {
      if (item is Map) result.add(Map<String, dynamic>.from(item));
    }
    return result;
  }

  Future<Map<String, dynamic>> _send(String method, Uri uri, {Object? body}) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.openUrl(method, uri).timeout(timeout);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (_token.isNotEmpty) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $_token');
      }
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(body));
      }
      final response = await request.close().timeout(timeout);
      final text = await utf8.decoder.bind(response).join().timeout(timeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw SyncException('HTTP ${response.statusCode}');
      }
      if (text.trim().isEmpty) return <String, dynamic>{};
      final decoded = jsonDecode(text);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      return <String, dynamic>{'data': decoded};
    } on SyncException {
      rethrow;
    } on TimeoutException {
      throw const SyncException('TIMEOUT');
    } catch (error) {
      throw SyncException('$error');
    } finally {
      client.close(force: true);
    }
  }
}
