import 'package:flutter/material.dart';

import '../services/printing/code39.dart';

/// باركود Code 39 مرسوم بالكانفاس من نص الفاتورة (بدون مكتبات خارجية).
class Code39Barcode extends StatelessWidget {
  const Code39Barcode({
    super.key,
    required this.data,
    this.height = 54,
    this.color,
    this.showText = true,
    this.narrow = 1,
    this.wide = 2.6,
    this.gap = 1,
  });

  final String data;
  final double height;
  final Color? color;
  final bool showText;
  final double narrow;
  final double wide;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fg = color ?? theme.colorScheme.onSurface;
    final encoding = encodeCode39(data, narrow: narrow, wide: wide, gap: gap);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(
          height: height,
          width: double.infinity,
          child: CustomPaint(
            painter: _Code39Painter(encoding: encoding, color: fg),
          ),
        ),
        if (showText)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              encoding.text,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: fg,
                fontFamily: 'monospace',
                fontSize: 11,
                letterSpacing: 1.4,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
  }
}

class _Code39Painter extends CustomPainter {
  _Code39Painter({required this.encoding, required this.color});

  final Code39Encoding encoding;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (encoding.totalWidth <= 0 || size.width <= 0 || size.height <= 0) return;
    final scale = size.width / encoding.totalWidth;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    for (final bar in encoding.bars) {
      if (!bar.isBar) continue;
      canvas.drawRect(
        Rect.fromLTWH(bar.start * scale, 0, bar.width * scale, size.height),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _Code39Painter oldDelegate) =>
      oldDelegate.encoding.text != encoding.text || oldDelegate.color != color;
}
