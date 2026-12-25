import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'platform/desktop_platform.dart';

/// تخزين محلي لصور المنتجات: يفتح الكاميرا/المعرض وينسخ الصورة لمجلد التطبيق
/// (Documents/product_images) ويرجع مسارها المحفوظ في products.image_url.
class ProductImageStorage {
  ProductImageStorage._();

  static const String folderName = 'product_images';

  /// مجلد صور المنتجات داخل مستندات التطبيق (يُنشأ إن لم يكن موجوداً).
  static Future<Directory> directory() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(base.path, folderName));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// يختار صورة من الكاميرا أو المعرض وينسخها لمجلد التطبيق ويعيد مسارها،
  /// أو null لو المستخدم لغى الاختيار.
  static Future<String?> pick(ImageSource source) async {
    if (source == ImageSource.camera && !supportsCameraScanner) return null;
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: source,
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (picked == null) return null;
    final dir = await directory();
    final ext = p.extension(picked.path).isEmpty ? '.jpg' : p.extension(picked.path);
    final name = 'product_${DateTime.now().millisecondsSinceEpoch}$ext';
    final dest = File(p.join(dir.path, name));
    await dest.writeAsBytes(await picked.readAsBytes(), flush: true);
    return dest.path;
  }
}
