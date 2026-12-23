import 'package:excel/excel.dart';

/// يبني ملف Excel (.xlsx) بالورقة الافتراضية: صف عناوين ثم الصفوف، ويرجع البايتات.
List<int> encodeExcelSheet(
  String sheetName,
  List<String> headers,
  List<List<CellValue?>> rows,
) {
  final excel = Excel.createExcel();
  // الورقة الافتراضية دايماً موجودة باسم Sheet1، فنكتب فيها بدون حذف/إعادة تسمية.
  final Sheet sheet = excel['Sheet1'];
  sheet.appendRow(<CellValue?>[
    for (final header in headers) TextCellValue(header),
  ]);
  for (final row in rows) {
    sheet.appendRow(row);
  }
  final bytes = excel.encode();
  if (bytes == null) {
    throw StateError('EXCEL_ENCODE_FAILED');
  }
  return bytes;
}
