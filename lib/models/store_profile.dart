import 'dart:convert';

/// الملف التعريفي الكامل للنشاط: بيانات المتجر، إعداد الفاتورة ونقطة البيع،
/// والإعدادات المحاسبية الأساسية. يُحفظ محلياً بصيغة JSON.
class StoreProfile {
  const StoreProfile({
    this.name = '',
    this.logoPath = '',
    this.phone = '',
    this.address = '',
    this.taxNumber = '',
    this.currency = 'جنيه',
    this.receiptHeader = '',
    this.receiptFooter = '',
    this.cashRounding = 0,
    this.maxDiscountPercent = 100,
    this.weightUnit = 'kg',
    this.fiscalYearStartMonth = 1,
    this.expenseCategories = const <String>[
      'إيجار',
      'كهرباء',
      'رواتب',
      'مشتريات',
      'صيانة',
      'أخرى',
    ],
    this.defaultSalary = 0,
    this.defaultTaxRate = 15,
    this.updatedAt,
  });

  final String name;
  final String logoPath;
  final String phone;
  final String address;
  final String taxNumber;
  final String currency;
  final String receiptHeader;
  final String receiptFooter;

  /// تقريب النقد: 0 بدون، 0.25 ربع، 0.5 نصف، 1 جنيه.
  final double cashRounding;
  final double maxDiscountPercent;

  /// kg أو g
  final String weightUnit;

  /// شهر بداية السنة المالية (1..12).
  final int fiscalYearStartMonth;
  final List<String> expenseCategories;
  final double defaultSalary;
  final double defaultTaxRate;
  final DateTime? updatedAt;

  static const List<double> roundingOptions = <double>[0, 0.25, 0.5, 1];

  StoreProfile copyWith({
    String? name,
    String? logoPath,
    String? phone,
    String? address,
    String? taxNumber,
    String? currency,
    String? receiptHeader,
    String? receiptFooter,
    double? cashRounding,
    double? maxDiscountPercent,
    String? weightUnit,
    int? fiscalYearStartMonth,
    List<String>? expenseCategories,
    double? defaultSalary,
    double? defaultTaxRate,
    DateTime? updatedAt,
  }) {
    return StoreProfile(
      name: name ?? this.name,
      logoPath: logoPath ?? this.logoPath,
      phone: phone ?? this.phone,
      address: address ?? this.address,
      taxNumber: taxNumber ?? this.taxNumber,
      currency: currency ?? this.currency,
      receiptHeader: receiptHeader ?? this.receiptHeader,
      receiptFooter: receiptFooter ?? this.receiptFooter,
      cashRounding: cashRounding ?? this.cashRounding,
      maxDiscountPercent: maxDiscountPercent ?? this.maxDiscountPercent,
      weightUnit: weightUnit ?? this.weightUnit,
      fiscalYearStartMonth: fiscalYearStartMonth ?? this.fiscalYearStartMonth,
      expenseCategories: expenseCategories ?? this.expenseCategories,
      defaultSalary: defaultSalary ?? this.defaultSalary,
      defaultTaxRate: defaultTaxRate ?? this.defaultTaxRate,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// يعيد نسخة بالقيم ضمن الحدود الصحيحة.
  StoreProfile normalized() {
    var rounding = cashRounding;
    if (!roundingOptions.contains(rounding)) rounding = 0;
    final discount = maxDiscountPercent < 0
        ? 0.0
        : (maxDiscountPercent > 100 ? 100.0 : maxDiscountPercent);
    final month = fiscalYearStartMonth < 1
        ? 1
        : (fiscalYearStartMonth > 12 ? 12 : fiscalYearStartMonth);
    final unit = weightUnit == 'g' ? 'g' : 'kg';
    final categories = expenseCategories
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    return copyWith(
      cashRounding: rounding,
      maxDiscountPercent: discount,
      fiscalYearStartMonth: month,
      weightUnit: unit,
      expenseCategories: categories,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'name': name,
        'logo_path': logoPath,
        'phone': phone,
        'address': address,
        'tax_number': taxNumber,
        'currency': currency,
        'receipt_header': receiptHeader,
        'receipt_footer': receiptFooter,
        'cash_rounding': cashRounding,
        'max_discount_percent': maxDiscountPercent,
        'weight_unit': weightUnit,
        'fiscal_year_start_month': fiscalYearStartMonth,
        'expense_categories': expenseCategories,
        'default_salary': defaultSalary,
        'default_tax_rate': defaultTaxRate,
      };

  String encode() => jsonEncode(toJson());

  factory StoreProfile.fromMap(Map<String, dynamic> map) {
    const defaults = StoreProfile();
    String text(String key, String fallback) {
      final value = map[key];
      return value is String ? value : fallback;
    }

    double number(String key, double fallback) {
      final value = map[key];
      if (value is num) return value.toDouble();
      if (value is String) return double.tryParse(value) ?? fallback;
      return fallback;
    }

    final rawCategories = map['expense_categories'];
    final categories = <String>[];
    if (rawCategories is List) {
      for (final item in rawCategories) {
        final text = '$item'.trim();
        if (text.isNotEmpty) categories.add(text);
      }
    }
    return StoreProfile(
      name: text('name', defaults.name),
      logoPath: text('logo_path', defaults.logoPath),
      phone: text('phone', defaults.phone),
      address: text('address', defaults.address),
      taxNumber: text('tax_number', defaults.taxNumber),
      currency: text('currency', defaults.currency),
      receiptHeader: text('receipt_header', defaults.receiptHeader),
      receiptFooter: text('receipt_footer', defaults.receiptFooter),
      cashRounding: number('cash_rounding', defaults.cashRounding),
      maxDiscountPercent: number('max_discount_percent', defaults.maxDiscountPercent),
      weightUnit: text('weight_unit', defaults.weightUnit),
      fiscalYearStartMonth:
          number('fiscal_year_start_month', defaults.fiscalYearStartMonth.toDouble()).round(),
      expenseCategories: categories.isEmpty ? defaults.expenseCategories : categories,
      defaultSalary: number('default_salary', defaults.defaultSalary),
      defaultTaxRate: number('default_tax_rate', defaults.defaultTaxRate),
    ).normalized();
  }

  factory StoreProfile.decode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const StoreProfile();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const StoreProfile();
      return StoreProfile.fromMap(<String, dynamic>{
        for (final entry in decoded.entries) '${entry.key}': entry.value,
      });
    } catch (_) {
      return const StoreProfile();
    }
  }
}
