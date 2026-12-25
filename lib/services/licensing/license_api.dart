import 'dart:convert';

import 'package:appwrite/appwrite.dart';

/// رد دالة الاشتراكات على Appwrite.
class LicenseApiResult {
  const LicenseApiResult({required this.status, required this.body});

  final int status;
  final Map<String, dynamic> body;

  bool get ok => status >= 200 && status < 300;
  String? get error => body['error'] as String?;
}

class LicenseApiException implements Exception {
  const LicenseApiException(this.code);
  final String code;
  @override
  String toString() => code;
}

/// نداء الدالة. بيتبدل بنسخة وهمية في الاختبارات.
abstract class LicenseApi {
  Future<LicenseApiResult> call(String action, Map<String, Object?> body);
}

class AppwriteLicenseApi implements LicenseApi {
  AppwriteLicenseApi(Client client) : _functions = Functions(client);

  static const String functionId = 'licensing';
  final Functions _functions;

  @override
  Future<LicenseApiResult> call(String action, Map<String, Object?> body) async {
    try {
      final execution = await _functions.createExecution(
        functionId: functionId,
        body: jsonEncode(<String, Object?>{...body, 'action': action}),
        xasync: false,
      );
      Map<String, dynamic> parsed = <String, dynamic>{};
      try {
        final decoded = jsonDecode(execution.responseBody);
        if (decoded is Map<String, dynamic>) parsed = decoded;
      } catch (_) {}
      return LicenseApiResult(status: execution.responseStatusCode, body: parsed);
    } on AppwriteException catch (_) {
      throw const LicenseApiException('NETWORK');
    } catch (_) {
      throw const LicenseApiException('NETWORK');
    }
  }
}
