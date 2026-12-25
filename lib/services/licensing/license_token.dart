import 'dart:convert';

import 'package:cryptography/cryptography.dart';

import 'license_plans.dart';
import 'license_public_key.dart';

/// المفتاح العام اللي بيتحقق بيه التطبيق من شهادات الاشتراك.
/// مش سري: بيتحط في التطبيق. المفتاح الخاص بيفضل في دالة Appwrite بس،
/// فمحدش يقدر يعمل شهادة جديدة حتى لو فك التطبيق.
const String kLicensePublicKey = String.fromEnvironment(
  'LICENSE_PUBLIC_KEY',
  defaultValue: kCommittedLicensePublicKey,
);

/// شهادة اشتراك موقّعة من السيرفر ومربوطة بجهاز واحد.
class LicenseToken {
  const LicenseToken({
    required this.raw,
    required this.id,
    required this.kind,
    required this.tier,
    required this.plan,
    required this.device,
    required this.issuedAt,
    this.expiresAt,
    this.tenant,
  });

  final String raw;
  final String id;

  /// paid أو trial.
  final String kind;
  final LicenseTier tier;

  /// monthly / quarterly / semiannual / yearly / lifetime / trial.
  final String plan;

  /// بصمة الجهاز اللي الشهادة اتعملت له.
  final String device;
  final String? tenant;
  final DateTime issuedAt;

  /// null = مدى الحياة.
  final DateTime? expiresAt;

  bool get isTrial => kind == 'trial';
  bool get isLifetime => expiresAt == null;

  bool isExpiredAt(DateTime now) {
    final end = expiresAt;
    return end != null && !now.isBefore(end);
  }

  static LicenseTier? tierFromName(String? name) {
    switch (name) {
      case 'basic':
        return LicenseTier.basic;
      case 'pro':
        return LicenseTier.pro;
      case 'enterprise':
        return LicenseTier.enterprise;
    }
    return null;
  }

  /// قراءة محتوى الشهادة بدون التحقق من التوقيع (للاستخدام بعد [LicenseVerifier.verify] بس).
  static LicenseToken? decode(String raw) {
    final parts = raw.trim().split('.');
    if (parts.length != 2) return null;
    try {
      final map = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[0]))));
      if (map is! Map || map['v'] != 1) return null;
      final tier = tierFromName(map['tier'] as String?);
      final iat = map['iat'];
      final exp = map['exp'];
      if (tier == null || iat is! int || (exp != null && exp is! int)) return null;
      final id = map['id'];
      final dev = map['dev'];
      if (id is! String || dev is! String) return null;
      return LicenseToken(
        raw: raw.trim(),
        id: id,
        kind: map['kind'] == 'trial' ? 'trial' : 'paid',
        tier: tier,
        plan: '${map['plan'] ?? ''}',
        device: dev,
        tenant: map['tenant'] as String?,
        issuedAt: DateTime.fromMillisecondsSinceEpoch(iat * 1000, isUtc: true),
        expiresAt: exp == null ? null : DateTime.fromMillisecondsSinceEpoch((exp as int) * 1000, isUtc: true),
      );
    } catch (_) {
      return null;
    }
  }
}

/// التحقق من توقيع Ed25519 على الشهادات وعلى وقت السيرفر.
class LicenseVerifier {
  LicenseVerifier({String publicKey = kLicensePublicKey}) : _publicKey = _decodeKey(publicKey);

  final List<int>? _publicKey;
  static final Ed25519 _algorithm = Ed25519();

  /// لو مفيش مفتاح عام وقت البناء (نسخة تطوير)، نظام الاشتراك بيبقى مقفول.
  bool get configured => _publicKey != null;

  static List<int>? _decodeKey(String value) {
    if (value.trim().isEmpty) return null;
    try {
      final bytes = base64Url.decode(base64Url.normalize(value.trim()));
      return bytes.length == 32 ? bytes : null;
    } catch (_) {
      return null;
    }
  }

  Future<bool> _verifyParts(String body, String sig) async {
    final key = _publicKey;
    if (key == null) return false;
    try {
      return await _algorithm.verify(
        utf8.encode(body),
        signature: Signature(
          base64Url.decode(base64Url.normalize(sig)),
          publicKey: SimplePublicKey(key, type: KeyPairType.ed25519),
        ),
      );
    } catch (_) {
      return false;
    }
  }

  /// يرجّع الشهادة لو التوقيع صحيح، وإلا null.
  Future<LicenseToken?> verify(String raw) async {
    final parts = raw.trim().split('.');
    if (parts.length != 2) return null;
    if (!await _verifyParts(parts[0], parts[1])) return null;
    return LicenseToken.decode(raw);
  }

  /// وقت السيرفر الموقّع: {t, nonce}. بيرجع الوقت لو التوقيع والـ nonce صح.
  Future<DateTime?> verifyServerTime(String raw, String nonce) async {
    final parts = raw.trim().split('.');
    if (parts.length != 2) return null;
    if (!await _verifyParts(parts[0], parts[1])) return null;
    try {
      final map = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[0]))));
      if (map is! Map || map['nonce'] != nonce || map['t'] is! int) return null;
      return DateTime.fromMillisecondsSinceEpoch((map['t'] as int) * 1000, isUtc: true);
    } catch (_) {
      return null;
    }
  }
}
