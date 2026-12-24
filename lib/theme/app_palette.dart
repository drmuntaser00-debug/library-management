import 'package:flutter/material.dart';

/// لوحة ألوان قابلة للتبديل. لتغيير لون التطبيق بالكامل يكفي تغيير [seed]
/// أو اختيار لوحة أخرى من الإعدادات (AppSettingsState.palette).
@immutable
class AppPalette {
  const AppPalette({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.seed,
  });

  final String id;
  final String nameAr;
  final String nameEn;
  final Color seed;

  static const AppPalette coral = AppPalette(
    id: 'coral',
    nameAr: 'مرجاني',
    nameEn: 'Coral',
    seed: Color(0xFFFF6347),
  );

  static const AppPalette indigo = AppPalette(
    id: 'indigo',
    nameAr: 'نيلي',
    nameEn: 'Indigo',
    seed: Color(0xFF3F51B5),
  );

  static const AppPalette teal = AppPalette(
    id: 'teal',
    nameAr: 'فيروزي',
    nameEn: 'Teal',
    seed: Color(0xFF00897B),
  );

  static const AppPalette emerald = AppPalette(
    id: 'emerald',
    nameAr: 'زمردي',
    nameEn: 'Emerald',
    seed: Color(0xFF2E7D32),
  );

  static const AppPalette violet = AppPalette(
    id: 'violet',
    nameAr: 'بنفسجي',
    nameEn: 'Violet',
    seed: Color(0xFF6A1B9A),
  );

  static const AppPalette rose = AppPalette(
    id: 'rose',
    nameAr: 'وردي',
    nameEn: 'Rose',
    seed: Color(0xFFC2185B),
  );

  static const AppPalette amber = AppPalette(
    id: 'amber',
    nameAr: 'عنبري',
    nameEn: 'Amber',
    seed: Color(0xFFEF6C00),
  );

  static const List<AppPalette> values = <AppPalette>[
    coral,
    indigo,
    teal,
    emerald,
    violet,
    rose,
    amber,
  ];

  static AppPalette byId(String? id) {
    for (final palette in values) {
      if (palette.id == id) return palette;
    }
    return coral;
  }
}
