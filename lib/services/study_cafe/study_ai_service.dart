import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// إعدادات الذكاء الاصطناعي لمكتبة المذاكرة (تُحفظ في جدول settings ما عدا المفتاح).
class StudyAiConfig {
  const StudyAiConfig({
    this.provider = 'none',
    this.baseUrl = '',
    this.model = '',
    this.prompt = 'حلّل صورة/حالة مكتبة المذاكرة وقدّم ملخصاً قصيراً مفيداً للإدارة.',
  });

  final String provider;
  final String baseUrl;
  final String model;
  final String prompt;

  bool get enabled => provider != 'none' && provider.isNotEmpty;
  bool get isLocal => provider == 'local';
}

class StudyAiException implements Exception {
  StudyAiException(this.message, {this.offline = false});

  final String message;
  final bool offline;

  @override
  String toString() => message;
}

/// خدمة استدعاء مزوّد الذكاء الاصطناعي: معطّل افتراضياً، محلي عبر سيرفر Rust،
/// أو سحابي (Gemini / OpenAI-compatible) مع رسائل واضحة عند انقطاع الإنترنت.
class StudyAiService {
  const StudyAiService();

  Future<String> analyze({
    required StudyAiConfig config,
    required String apiKey,
    required String input,
    String? imageBase64,
  }) async {
    if (!config.enabled) {
      throw StudyAiException('الذكاء الاصطناعي غير مفعّل. اختر مزوّداً من الإعدادات.');
    }
    try {
      if (config.isLocal) {
        return await _callLocal(config: config, input: input, imageBase64: imageBase64);
      }
      if (config.provider == 'cloud_gemini') {
        return await _callGemini(config: config, apiKey: apiKey, input: input, imageBase64: imageBase64);
      }
      if (config.provider == 'cloud_openai') {
        return await _callOpenAi(config: config, apiKey: apiKey, input: input, imageBase64: imageBase64);
      }
      throw StudyAiException('مزوّد غير معروف: ${config.provider}');
    } on StudyAiException {
      rethrow;
    } on SocketException {
      throw StudyAiException(
        'لا يوجد اتصال بالإنترنت — التحليل السحابي يحتاج إنترنت. استخدم المزوّد المحلي أو فعّل الإنترنت.',
        offline: true,
      );
    } on TimeoutException {
      throw StudyAiException('انتهت مهلة الاتصال بالخدمة. جرّب مرة أخرى.', offline: true);
    } on HttpException catch (e) {
      throw StudyAiException('فشل الاتصال بالخدمة: ${e.message}');
    }
  }

  Future<String> _callLocal({
    required StudyAiConfig config,
    required String input,
    String? imageBase64,
  }) async {
    final base = config.baseUrl.trim().isEmpty
        ? 'http://127.0.0.1:8090'
        : config.baseUrl.trim().replaceAll(RegExp(r'/$'), '');
    final uri = Uri.parse('$base/api/ai/analyze');
    final body = jsonEncode(<String, Object?>{
      'prompt': config.prompt,
      'input': input,
      'image_base64': imageBase64,
    });
    final response = await _postJson(uri, body, headers: const <String, String>{});
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StudyAiException('السيرفر المحلي رجّع خطأ ${response.statusCode}: ${response.body}');
    }
    final data = jsonDecode(response.body);
    if (data is Map && data['result'] != null) return '${data['result']}';
    if (data is Map && data['text'] != null) return '${data['text']}';
    return response.body;
  }

  Future<String> _callGemini({
    required StudyAiConfig config,
    required String apiKey,
    required String input,
    String? imageBase64,
  }) async {
    if (apiKey.trim().isEmpty) {
      throw StudyAiException('مفتاح API مطلوب لمزوّد Gemini.');
    }
    final base = config.baseUrl.trim().isEmpty
        ? 'https://generativelanguage.googleapis.com/v1beta'
        : config.baseUrl.trim().replaceAll(RegExp(r'/$'), '');
    final model = config.model.trim().isEmpty ? 'gemini-1.5-flash' : config.model.trim();
    final uri = Uri.parse('$base/models/$model:generateContent?key=${Uri.encodeQueryComponent(apiKey.trim())}');
    final parts = <Map<String, Object?>>[
      <String, Object?>{'text': '${config.prompt}\n\n$input'},
      if (imageBase64 != null && imageBase64.isNotEmpty)
        <String, Object?>{
          'inline_data': <String, Object?>{'mime_type': 'image/jpeg', 'data': imageBase64},
        },
    ];
    final body = jsonEncode(<String, Object?>{
      'contents': <Object?>[
        <String, Object?>{'parts': parts},
      ],
    });
    final response = await _postJson(uri, body, headers: const <String, String>{});
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StudyAiException('خدمة Gemini رجّعت خطأ ${response.statusCode}: ${response.body}');
    }
    final data = jsonDecode(response.body);
    try {
      final candidates = (data as Map)['candidates'] as List;
      final content = (candidates.first as Map)['content'] as Map;
      final partsList = content['parts'] as List;
      return '${(partsList.first as Map)['text']}';
    } catch (_) {
      return response.body;
    }
  }

  Future<String> _callOpenAi({
    required StudyAiConfig config,
    required String apiKey,
    required String input,
    String? imageBase64,
  }) async {
    if (apiKey.trim().isEmpty) {
      throw StudyAiException('مفتاح API مطلوب لمزوّد OpenAI.');
    }
    final base = config.baseUrl.trim().isEmpty
        ? 'https://api.openai.com/v1'
        : config.baseUrl.trim().replaceAll(RegExp(r'/$'), '');
    final uri = Uri.parse('$base/chat/completions');
    final model = config.model.trim().isEmpty ? 'gpt-4o-mini' : config.model.trim();
    final userContent = <Object?>[
      <String, Object?>{'type': 'text', 'text': '${config.prompt}\n\n$input'},
      if (imageBase64 != null && imageBase64.isNotEmpty)
        <String, Object?>{
          'type': 'image_url',
          'image_url': <String, Object?>{'url': 'data:image/jpeg;base64,$imageBase64'},
        },
    ];
    final body = jsonEncode(<String, Object?>{
      'model': model,
      'messages': <Object?>[
        <String, Object?>{'role': 'user', 'content': userContent},
      ],
    });
    final response = await _postJson(
      uri,
      body,
      headers: <String, String>{'Authorization': 'Bearer ${apiKey.trim()}'},
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StudyAiException('خدمة OpenAI رجّعت خطأ ${response.statusCode}: ${response.body}');
    }
    final data = jsonDecode(response.body);
    try {
      final choices = (data as Map)['choices'] as List;
      final message = (choices.first as Map)['message'] as Map;
      return '${message['content']}';
    } catch (_) {
      return response.body;
    }
  }

  Future<_HttpResult> _postJson(
    Uri uri,
    String body, {
    required Map<String, String> headers,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.postUrl(uri).timeout(const Duration(seconds: 20));
      request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      headers.forEach(request.headers.set);
      request.write(body);
      final response = await request.close().timeout(const Duration(seconds: 40));
      final text = await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 40));
      return _HttpResult(response.statusCode, text);
    } finally {
      client.close(force: true);
    }
  }
}

class _HttpResult {
  const _HttpResult(this.statusCode, this.body);

  final int statusCode;
  final String body;
}
