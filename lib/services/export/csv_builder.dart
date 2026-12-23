/// بناء نص CSV آمن (مع BOM حتى يفتح Excel العربية بشكل صحيح).
String csvEscape(String value) {
  final needsQuotes =
      value.contains(',') || value.contains('"') || value.contains('\n');
  if (!needsQuotes) return value;
  return '"${value.replaceAll('"', '""')}"';
}

String buildCsv(List<String> headers, List<List<String>> rows) {
  final lines = <String>[
    headers.map(csvEscape).join(','),
    for (final row in rows) row.map(csvEscape).join(','),
  ];
  return '\uFEFF${lines.join('\n')}';
}
