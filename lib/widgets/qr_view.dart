import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// عرض كود QR جاهز للمسح (باركود منتج / مشترك / فاتورة).
class QrCodeView extends StatelessWidget {
  const QrCodeView({super.key, required this.data, this.size = 160});

  final String data;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(8),
      child: QrImageView(
        data: data,
        version: QrVersions.auto,
        size: size,
        backgroundColor: Colors.white,
      ),
    );
  }
}
