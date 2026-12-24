import '../../models/models.dart';
import '../../utils/formatters.dart';
import 'escpos_builder.dart';
import 'printer_service.dart';
import 'receipt_layout.dart';

/// أوامر فتح درج النقود (ESC p 0 25 250) مسبوقة بتهيئة الطابعة.
List<int> cashDrawerKickBytes() => <int>[
      0x1B, 0x40, // ESC @
      0x1B, 0x70, 0x00, 0x19, 0xFA, // ESC p m t1 t2
    ];

/// أوامر باركود CODE128 عبر GS k.
List<int> code128Bytes(String data) {
  final payload = data.codeUnits;
  return <int>[
    0x1D, 0x6B, 0x49, payload.length, // GS k 73 n
    ...payload,
  ];
}

/// ملصق سعر/باركود لمنتج (يُطبع على طابعة ESC/POS).
List<int> buildPriceTagBytes({
  required Product product,
  required String storeName,
  String currencySymbol = '',
  int copies = 1,
  int paperWidthMm = 80,
}) {
  final width = charsPerLineForPaperWidth(paperWidthMm);
  final builder = EscPosBuilder(paperWidthMm: paperWidthMm);
  builder.init();
  for (var copy = 0; copy < (copies < 1 ? 1 : copies); copy++) {
    builder.align(ReceiptAlign.center);
    builder.bold(true);
    for (final line in wrapText(storeName, width)) {
      builder.text(line);
    }
    builder.bold(false);
    builder.text('');
    builder.doubleHeight(true);
    builder.bold(true);
    for (final line in wrapText(product.name, width ~/ 2)) {
      builder.text(line);
    }
    builder.doubleHeight(false);
    builder.bold(false);
    builder.text('');
    builder.doubleHeight(true);
    builder.bold(true);
    builder.text(Formatters.money(product.sellPrice) + (currencySymbol.isEmpty ? '' : ' $currencySymbol'));
    builder.doubleHeight(false);
    builder.bold(false);
    if ((product.unit ?? '').trim().isNotEmpty) {
      builder.text('/ ${product.unit}');
    }
    builder.feed(1);
    final barcode = (product.barcode ?? '').trim();
    if (barcode.isNotEmpty) {
      builder.align(ReceiptAlign.center);
      builder.bytes;
      // نكتب الأوامر الخام قبل القص مباشرة عبر sendBytes لاحقاً.
    }
    builder.feed(2);
    builder.cut();
  }
  if ((product.barcode ?? '').trim().isEmpty) return builder.bytes;
  final out = <int>[];
  out.addAll(builder.bytes);
  out.addAll(code128Bytes((product.barcode ?? '').trim()));
  out.addAll(<int>[0x0A, 0x0A, 0x1D, 0x56, 0x42, 0x00]);
  return out;
}

/// طبع ملصقات الأسعار وفتح الدرج عبر خدمة الطباعة الحالية.
class LabelPrinter {
  const LabelPrinter(this._printerService);

  final PrinterService _printerService;

  Future<String?> printPriceTags({
    required Product product,
    required String storeName,
    int copies = 1,
  }) async {
    final config = await _printerService.loadConfig();
    if (!config.isConfigured) return 'NO_PRINTER';
    if (config.transport == PrinterTransport.system) {
      return 'SYSTEM_TRANSPORT_NEEDS_PDF';
    }
    final bytes = buildPriceTagBytes(
      product: product,
      storeName: storeName,
      copies: copies,
      paperWidthMm: config.paperWidthMm,
    );
    return _printerService.sendBytes(bytes, config);
  }

  Future<String?> openCashDrawer() async {
    final config = await _printerService.loadConfig();
    if (!config.isConfigured) return 'NO_PRINTER';
    if (config.transport == PrinterTransport.system) {
      return 'SYSTEM_TRANSPORT_NEEDS_PDF';
    }
    return _printerService.sendBytes(cashDrawerKickBytes(), config);
  }
}
