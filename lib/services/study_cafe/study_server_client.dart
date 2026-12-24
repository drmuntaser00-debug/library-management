import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// عميل بسيط لسيرفر Rust المحلي (server/ في المستودع).
/// يعرض روابط اللقطات والبث صفحة HTML التي يستطيع المتصفح فتحها لأن RTSP لا يعمل مباشرة.
class StudyServerClient {
  StudyServerClient([String? baseUrl]) : baseUrl = _normalize(baseUrl);

  final String baseUrl;

  static String _normalize(String? raw) {
    final value = (raw ?? '').trim();
    if (value.isEmpty) return 'http://127.0.0.1:8090';
    return value.replaceAll(RegExp(r'/$'), '');
  }

  StudyServerClient withUrl(String? raw) => StudyServerClient(raw);

  String snapshotUrl(int cameraId) => '$baseUrl/api/cameras/$cameraId/snapshot';

  String liveUrl(int cameraId) => '$baseUrl/live/$cameraId';

  String healthUrl() => '$baseUrl/health';

  Future<bool> health() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    try {
      final request = await client.getUrl(Uri.parse(healthUrl())).timeout(const Duration(seconds: 5));
      final response = await request.close().timeout(const Duration(seconds: 5));
      await response.drain<void>();
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, dynamic>?> fetchJson(String path) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final request = await client.getUrl(Uri.parse('$baseUrl$path')).timeout(const Duration(seconds: 6));
      final response = await request.close().timeout(const Duration(seconds: 8));
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      final decoded = jsonDecode(body);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}
