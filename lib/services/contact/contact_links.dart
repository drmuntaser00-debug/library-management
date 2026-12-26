/// بناء روابط الاتصال والواتساب من أرقام مكتوبة بأشكال مختلفة.
String digitsOnly(String? raw) {
  if (raw == null) return '';
  final buffer = StringBuffer();
  for (final rune in raw.runes) {
    final ch = String.fromCharCode(rune);
    final code = ch.codeUnitAt(0);
    if (code >= 0x0660 && code <= 0x0669) {
      buffer.write(code - 0x0660);
    } else if (code >= 0x06F0 && code <= 0x06F9) {
      buffer.write(code - 0x06F0);
    } else if (code >= 0x30 && code <= 0x39) {
      buffer.write(ch);
    }
  }
  return buffer.toString();
}

/// رقم دولي بصيغة 2010xxxxxxx للواتساب (بدون + أو أصفار بادئة).
String normalizePhoneForWhatsApp(String? raw, {String defaultCountryCode = '20'}) {
  var digits = digitsOnly(raw);
  if (digits.isEmpty) return '';
  if (digits.startsWith('00')) {
    digits = digits.substring(2);
  } else if (digits.startsWith('0')) {
    digits = '$defaultCountryCode${digits.substring(1)}';
  } else if (digits.length <= 10 && !digits.startsWith(defaultCountryCode)) {
    digits = '$defaultCountryCode$digits';
  }
  return digits;
}

/// رابط اتصال هاتفي tel:، أو null إذا لا يوجد رقم.
String? telUri(String? raw) {
  final digits = digitsOnly(raw);
  if (digits.isEmpty) return null;
  final trimmed = (raw ?? '').trim();
  return trimmed.startsWith('+') ? 'tel:+$digits' : 'tel:$digits';
}

/// رابط محادثة واتساب wa.me، أو null إذا لا يوجد رقم.
String? whatsappUri(String? raw, {String defaultCountryCode = '20'}) {
  final number = normalizePhoneForWhatsApp(raw, defaultCountryCode: defaultCountryCode);
  if (number.isEmpty) return null;
  return 'https://wa.me/$number';
}

/// رابط واتساب برسالة جاهزة (الموظف بيضغط إرسال من موبايله، من غير أي خدمة مدفوعة).
String? whatsappMessageUri(String? raw, String message, {String defaultCountryCode = '20'}) {
  final number = normalizePhoneForWhatsApp(raw, defaultCountryCode: defaultCountryCode);
  if (number.isEmpty) return null;
  return Uri.https('wa.me', '/$number', <String, String>{'text': message}).toString();
}

/// رابط رسالة SMS برسالة جاهزة من موبايل الموظف.
String? smsUri(String? raw, String message) {
  final digits = digitsOnly(raw);
  if (digits.isEmpty) return null;
  final trimmed = (raw ?? '').trim();
  final number = trimmed.startsWith('+') ? '+$digits' : digits;
  return Uri(scheme: 'sms', path: number, queryParameters: <String, String>{'body': message}).toString();
}
