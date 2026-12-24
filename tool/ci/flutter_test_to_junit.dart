// Converts `flutter test --machine` output (one JSON object per line) into a
// JUnit XML file so GitLab can show test results in the merge request.
//
// Usage:
//   dart tool/ci/flutter_test_to_junit.dart test-report.json test-report.xml
import 'dart:convert';
import 'dart:io';

void main(List<String> args) {
  if (args.length < 2) {
    stderr.writeln(
      'usage: dart tool/ci/flutter_test_to_junit.dart <input.json> <output.xml>',
    );
    exitCode = 64;
    return;
  }
  final input = File(args[0]);
  final output = File(args[1]);

  final testNames = <int, String>{};
  final testSuites = <int, String>{};
  final errors = <int, List<String>>{};
  final results = <int, String>{};
  final skipped = <int>{};

  if (input.existsSync()) {
    for (final line in input.readAsLinesSync()) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      dynamic decoded;
      try {
        decoded = jsonDecode(trimmed);
      } catch (_) {
        continue;
      }
      if (decoded is! Map) continue;
      final event = Map<String, dynamic>.from(decoded);
      final type = event['type'];
      if (type == 'testStart') {
        final test = event['test'];
        if (test is Map) {
          final id = test['id'];
          if (id is int) {
            testNames[id] = (test['name'] ?? 'test').toString();
            final suiteId = test['suiteID'];
            if (suiteId is int) testSuites[id] = 'suite_$suiteId';
          }
        }
      } else if (type == 'error') {
        final id = event['testID'];
        if (id is int) {
          final message = (event['error'] ?? '').toString();
          final stack = (event['stackTrace'] ?? '').toString();
          final detail = stack.isEmpty ? message : '$message\n$stack';
          errors.putIfAbsent(id, () => <String>[]).add(detail);
        }
      } else if (type == 'testDone') {
        final id = event['testID'];
        if (id is int) {
          if (event['hidden'] == true) {
            results.remove(id);
            testNames.remove(id);
            testSuites.remove(id);
            continue;
          }
          if (event['skipped'] == true) skipped.add(id);
          results[id] = (event['result'] ?? 'error').toString();
        }
      }
    }
  }

  String esc(String value) {
    return value
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;')
        .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');
  }

  final bySuite = <String, List<int>>{};
  results.forEach((id, _) {
    final suite = testSuites[id] ?? 'tests';
    bySuite.putIfAbsent(suite, () => <int>[]).add(id);
  });

  var totalTests = 0;
  var totalFailures = 0;
  var totalSkipped = 0;
  final body = StringBuffer();

  final suiteNames = bySuite.keys.toList()..sort();
  for (final suite in suiteNames) {
    final ids = bySuite[suite]!..sort();
    var failures = 0;
    var skippedCount = 0;
    final cases = StringBuffer();
    for (final id in ids) {
      final name = testNames[id] ?? 'test_$id';
      final isSkipped = skipped.contains(id);
      final isFailed = !isSkipped && results[id] != 'success';
      if (isSkipped) skippedCount++;
      if (isFailed) failures++;
      cases.write('    <testcase classname="${esc(suite)}" name="${esc(name)}"');
      if (isSkipped) {
        cases.write('>\n      <skipped/>\n    </testcase>\n');
      } else if (isFailed) {
        final detail = (errors[id] ?? <String>['Test failed']).join('\n');
        final message = esc(results[id] ?? 'failure');
        cases.write('>\n      <failure message="$message">${esc(detail)}</failure>\n    </testcase>\n');
      } else {
        cases.write('/>\n');
      }
    }
    totalTests += ids.length;
    totalFailures += failures;
    totalSkipped += skippedCount;
    body.write(
      '  <testsuite name="${esc(suite)}" tests="${ids.length}" failures="$failures" skipped="$skippedCount">\n',
    );
    body.write(cases);
    body.write('  </testsuite>\n');
  }

  final xml = StringBuffer()
    ..write('<?xml version="1.0" encoding="UTF-8"?>\n')
    ..write('<testsuites tests="$totalTests" failures="$totalFailures" skipped="$totalSkipped">\n')
    ..write(body)
    ..write('</testsuites>\n');

  output.parent.createSync(recursive: true);
  output.writeAsStringSync(xml.toString());
  stdout.writeln(
    'Wrote ${output.path}: $totalTests tests, $totalFailures failures, $totalSkipped skipped',
  );
}
