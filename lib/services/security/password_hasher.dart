import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// تشفير كلمات المرور: ملح عشوائي + SHA-256 متكرر، ولا تُخزَّن كلمات المرور أبداً كنص صريح.
class PasswordHasher {
  PasswordHasher._();

  static const int _iterations = 10000;

  static String generateSalt([int length = 16]) {
    final random = Random.secure();
    final bytes = List<int>.generate(length, (_) => random.nextInt(256));
    return base64Url.encode(bytes);
  }

  static String hash(String password, String salt) {
    var digest = sha256.convert(utf8.encode('$salt:$password')).bytes;
    for (var i = 1; i < _iterations; i++) {
      digest = sha256.convert(<int>[...digest, ...utf8.encode(salt)]).bytes;
    }
    return base64Url.encode(digest);
  }

  /// مقارنة ثابتة الزمن لتقليل هجمات التوقيت.
  static bool verify(String password, String salt, String expectedHash) {
    final actual = hash(password, salt);
    if (actual.length != expectedHash.length) return false;
    var diff = 0;
    for (var i = 0; i < actual.length; i++) {
      diff |= actual.codeUnitAt(i) ^ expectedHash.codeUnitAt(i);
    }
    return diff == 0;
  }
}
