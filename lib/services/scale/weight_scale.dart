import '../../models/models.dart';
import '../analytics/money_math.dart';

/// وحدات تُباع بالوزن أو الكسر (كيلو/جرام/لتر/متر).
const Set<String> weightedUnitKeys = <String>{
  'كجم',
  'كيلو',
  'كيلوجرام',
  'جم',
  'جرام',
  'لتر',
  'ليتر',
  'متر',
  'kg',
  'kilogram',
  'g',
  'gram',
  'l',
  'ltr',
  'liter',
  'm',
  'meter',
};

bool isWeightedUnit(String? unit) {
  final value = (unit ?? '').trim().toLowerCase();
  return weightedUnitKeys.contains(value);
}

bool allowsDecimalQuantity(Product product) => isWeightedUnit(product.unit);

/// قراءة من ميزان: الوزن بالكيلوجرام، ورقم الصنف لو جاء من باركود ميزان.
class ScaleReading {
  const ScaleReading({required this.weightKg, this.plu});

  final double weightKg;
  final String? plu;
}

/// تحليل باركود الميزان الإلكتروني (باركود الوزن):
/// - 13 رقم يبدأ بـ 2: 2 + PLU(5) + الوزن بالجرام(5) + تحقق(1)
/// - 12 رقم يبدأ بـ 2: 2 + PLU(5) + الوزن بالجرام(4) + تحقق(1)
/// - صيغة يدوية: "PLU*WEIGHT" أو "PLU-WEIGHT" بالكيلوجرام.
class BarcodeScaleParser {
  const BarcodeScaleParser._();

  static ScaleReading? parse(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return null;

    final manual = value.split(RegExp(r'[*xX-]'));
    if (manual.length == 2) {
      final plu = manual[0].trim();
      final weight = double.tryParse(manual[1].trim().replaceAll(',', '.'));
      if (plu.isNotEmpty && weight != null && weight > 0) {
        return ScaleReading(weightKg: round2(weight), plu: plu);
      }
    }

    final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
    if (!digits.startsWith('2')) return null;
    if (digits.length == 13) {
      final plu = digits.substring(1, 6);
      final grams = int.tryParse(digits.substring(6, 11));
      if (grams == null || grams <= 0) return null;
      return ScaleReading(weightKg: round2(grams / 1000), plu: plu);
    }
    if (digits.length == 12) {
      final plu = digits.substring(1, 6);
      final grams = int.tryParse(digits.substring(6, 10));
      if (grams == null || grams <= 0) return null;
      return ScaleReading(weightKg: round2(grams / 100), plu: plu);
    }
    return null;
  }
}

/// إجهاض واجهة الميزان: أي تنفيذ (بلوتوث/تسلسلي) لاحقاً يتبع نفس العقد.
abstract class WeightScale {
  String get name;

  bool get isConnected;

  Future<bool> connect();

  /// الوزن بالكيلوجرام أو null لو لا توجد قراءة.
  Future<double?> readWeightKg();

  Future<void> disconnect();
}

/// ميزان يدوي (بدون جهاز): تقرأ الشاشة الوزن من المستخدم في خانة الإدخال.
class ManualWeightScale implements WeightScale {
  @override
  String get name => 'manual';

  @override
  bool get isConnected => true;

  @override
  Future<bool> connect() async => true;

  @override
  Future<double?> readWeightKg() async => null;

  @override
  Future<void> disconnect() async {}
}

/// ميزان وهمي للاختبارات: يعيد وزناً محدداً مسبقاً.
class FixedWeightScale implements WeightScale {
  FixedWeightScale(this.weightKg);

  final double weightKg;
  bool _connected = false;

  @override
  String get name => 'fixed';

  @override
  bool get isConnected => _connected;

  @override
  Future<bool> connect() async {
    _connected = true;
    return true;
  }

  @override
  Future<double?> readWeightKg() async => _connected ? weightKg : null;

  @override
  Future<void> disconnect() async => _connected = false;
}
