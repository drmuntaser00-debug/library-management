import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

/// مشاركة ملف PDF (إيصال/تقرير) عبر تطبيقات الجهاز.
class ReceiptShareService {
  const ReceiptShareService();

  Future<bool> sharePdf({
    required Uint8List bytes,
    required String fileName,
    String? subject,
    String? text,
  }) async {
    try {
      final file = XFile.fromData(bytes, name: fileName, mimeType: 'application/pdf');
      await Share.shareXFiles(<XFile>[file], subject: subject, text: text);
      return true;
    } catch (_) {
      return false;
    }
  }
}
