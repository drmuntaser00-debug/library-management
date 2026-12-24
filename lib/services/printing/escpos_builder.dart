import 'dart:convert';

import 'receipt_layout.dart';

/// مبني أوامر ESC/POS خالص Dart (بدون مكتبات خارجية).
/// يدعم التهيئة، المحاذاة، التغليظ، تكبير السطر، القص، وإنشاء QR.
class EscPosBuilder {
  EscPosBuilder({this.paperWidthMm = 80});

  final int paperWidthMm;
  final List<int> _bytes = <int>[];

  List<int> get bytes => List<int>.unmodifiable(_bytes);

  void _add(List<int> data) => _bytes.addAll(data);

  void init() {
    _add(<int>[0x1B, 0x40]); // ESC @
    _add(<int>[0x1B, 0x61, 0x00]); // محاذاة يسار
  }

  void align(ReceiptAlign align) {
    final value = align == ReceiptAlign.center
        ? 1
        : align == ReceiptAlign.end
            ? 2
            : 0;
    _add(<int>[0x1B, 0x61, value]);
  }

  void bold(bool enabled) => _add(<int>[0x1B, 0x45, enabled ? 1 : 0]);

  void doubleHeight(bool enabled) => _add(<int>[0x1D, 0x21, enabled ? 0x11 : 0x00]);

  void text(String value) {
    _add(utf8.encode(value));
    _add(<int>[0x0A]);
  }

  void feed([int lines = 1]) {
    for (var i = 0; i < lines; i++) {
      _add(<int>[0x0A]);
    }
  }

  void cut() {
    _add(<int>[0x1D, 0x56, 0x42, 0x00]); // GS V B 0
  }

  /// QR عبر أوامر GS ( k — يعمل على معظم الطابعات الحديثة.
  void qrCode(String data, {int moduleSize = 6}) {
    final payload = utf8.encode(data);
    final len = payload.length + 3;
    final pL = len & 0xFF;
    final pH = (len >> 8) & 0xFF;
    _add(<int>[0x1D, 0x28, 0x6B, 0x04, 0x00, 0x31, 0x41, 0x32, 0x00]); // نموذج 2
    _add(<int>[0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x43, moduleSize]);
    _add(<int>[0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x45, 0x31]); // تصحيح خطأ L
    _add(<int>[0x1D, 0x28, 0x6B, pL, pH, 0x31, 0x50, 0x30]);
    _add(payload);
    _add(<int>[0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x51, 0x30]);
  }

  /// باركود Code 39 أصلي (أمر GS k بالمعرّف 4): النص بدون نجمتي البداية والنهاية
  /// لأن الطابعة تضيفهما تلقائياً.
  void barcodeCode39(String data) {
    final clean = data.replaceAll('*', '').toUpperCase();
    final payload = utf8
        .encode(clean)
        .where((byte) => byte > 0 && byte < 128)
        .toList();
    if (payload.isEmpty) return;
    _add(<int>[0x1D, 0x6B, 0x04]);
    _add(payload);
    _add(<int>[0x00]);
  }

  void buildFromLines(List<ReceiptLine> lines) {
    init();
    for (final line in lines) {
      align(line.align);
      if (line.barcode) {
        bold(false);
        doubleHeight(false);
        barcodeCode39(line.text);
        feed(1);
        text(line.text);
        continue;
      }
      bold(line.bold);
      doubleHeight(line.doubleHeight);
      text(line.text);
    }
    doubleHeight(false);
    bold(false);
    align(ReceiptAlign.start);
    feed(3);
    cut();
  }
}
