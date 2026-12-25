import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/l10n/current_locale.dart';
import 'package:library_management/l10n/strings_ar.dart';
import 'package:library_management/l10n/strings_en.dart';
import 'package:library_management/l10n/ui_strings.dart';
import 'package:library_management/data/data_exception.dart';

final RegExp _arabic = RegExp('[\u0600-\u06FF]');
final RegExp _key = RegExp(r"^\s*'([a-zA-Z0-9_.]+)'\s*:", multiLine: true);

Map<String, Set<String>> _maps(String source) {
  final out = <String, Set<String>>{};
  final head = RegExp(r'(?:Map<String,\s*String>|AppStrings)\s+(\w+)\s*=\s*(?:AppStrings\()?\s*(?:const\s*)?<String,\s*String>\{');
  for (final m in head.allMatches(source)) {
    final start = m.end;
    final end = source.indexOf(RegExp(r'\n\}\)?;'), start);
    if (end < 0) continue;
    out[m.group(1)!] = _key.allMatches(source.substring(start, end)).map((k) => k.group(1)!).toSet();
  }
  return out;
}

bool _isEnglishName(String name) => name.endsWith('En') || name.endsWith('_en') || name == '_en';

void main() {
  test('every translation file has the same keys in Arabic and English', () {
    final problems = <String>[];
    final ar = <String>{};
    final en = <String>{};
    var paired = 0;
    for (final file in Directory('lib/l10n').listSync().whereType<File>()) {
      final maps = _maps(file.readAsStringSync());
      if (maps.length < 2) {
        if (file.path.endsWith('strings_ar.dart')) ar.addAll(maps.values.expand((e) => e));
        if (file.path.endsWith('strings_en.dart')) en.addAll(maps.values.expand((e) => e));
        continue;
      }
      paired++;
      final arabic = maps.entries.where((e) => !_isEnglishName(e.key)).expand((e) => e.value).toSet();
      final english = maps.entries.where((e) => _isEnglishName(e.key)).expand((e) => e.value).toSet();
      final missingEn = arabic.difference(english);
      final missingAr = english.difference(arabic);
      if (missingEn.isNotEmpty) problems.add('${file.path}: no English for $missingEn');
      if (missingAr.isNotEmpty) problems.add('${file.path}: no Arabic for $missingAr');
    }
    if (ar.difference(en).isNotEmpty) problems.add('strings_en.dart misses ${ar.difference(en)}');
    if (en.difference(ar).isNotEmpty) problems.add('strings_ar.dart misses ${en.difference(ar)}');
    expect(paired, greaterThan(25));
    expect(ar.length, greaterThan(400));
    expect(problems, isEmpty, reason: problems.join('\n'));
  });

  test('screens and widgets have no Arabic text outside the translation files', () {
    // Allowed: punctuation and data defaults that are not UI wording, and the
    // error fallback that must work even when translations fail to load.
    const allowedFiles = <String>{'lib/widgets/app_error_fallback.dart'};
    const allowedLiterals = <String>{"'؟'", "'، '", "r'[,،\\n]'", "'جنيه'"};
    final offenders = <String>[];
    for (final dir in <String>['lib/screens', 'lib/widgets', 'lib/navigation']) {
      for (final file in Directory(dir).listSync(recursive: true).whereType<File>()) {
        if (!file.path.endsWith('.dart') || allowedFiles.contains(file.path)) continue;
        final lines = file.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final line = lines[i].trim();
          if (line.startsWith('//')) continue;
          for (final lit in RegExp(r"r?'[^'\n]*'").allMatches(line)) {
            final text = lit.group(0)!;
            if (!_arabic.hasMatch(text) || allowedLiterals.contains(text)) continue;
            if (line.contains('input:')) continue; // prompt sent to an AI provider
            offenders.add('${file.path}:${i + 1} $text');
          }
        }
      }
    }
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });

  test('ui strings switch with the app language', () {
    CurrentStrings.value = AppStringsEn;
    expect(tr('att_title'), 'Attendance');
    expect(tr('waiter_active', <String, Object>{'n': 3}), '3 active orders');
    expect(const DataException('err_cart_empty').message, 'The cart is empty');
    CurrentStrings.value = AppStringsAr;
    expect(tr('att_title'), 'الحضور والانصراف');
    expect(const DataException('err_cart_empty').message, 'السلة فارغة');
    expect(kUiAr.keys.toSet(), kUiEn.keys.toSet());
  });
}
