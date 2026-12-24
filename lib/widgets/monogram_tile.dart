import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// أول حرفين من الاسم (مونوجرام) لعرضهما على بطاقة المنتج بدل الصورة.
String monogramFor(String text) {
  final cleaned = text.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (cleaned.isEmpty) return '?';
  final parts = cleaned.split(' ');
  if (parts.length >= 2 && parts[0].isNotEmpty && parts[1].isNotEmpty) {
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }
  if (cleaned.length >= 2) return cleaned.substring(0, 2).toUpperCase();
  return cleaned.toUpperCase();
}

/// كود الرف المعروض على بطاقة المنتج: كود الرف المحفوظ، أو مشتق ثابت من
/// التصنيف ورقم المنتج (مثال: A-012) لو غير محدد.
String shelfCodeFor({String? shelfCode, String? category, int? productId}) {
  final saved = (shelfCode ?? '').trim();
  if (saved.isNotEmpty) return saved.toUpperCase();
  final cat = (category ?? '').trim();
  final letter = cat.isEmpty ? 'A' : cat.substring(0, 1).toUpperCase();
  final number = ((productId ?? 0) % 1000).toString().padLeft(3, '0');
  return '$letter-$number';
}

int _tintIndex(String key, int count) {
  if (count <= 0) return 0;
  var hash = 0;
  for (final code in key.codeUnits) {
    hash = (hash * 31 + code) & 0x7fffffff;
  }
  return hash % count;
}

/// مربع مونوجرام بحروف أول اسم المنتج بلون من ألوان الثيم.
class MonogramTile extends StatelessWidget {
  const MonogramTile({
    super.key,
    required this.label,
    this.seed,
    this.size = 46,
  });

  final String label;

  /// نص ثابت لتحديد اللون (مثلاً التصنيف) حتى يبقى لون المنتج ثابتاً.
  final String? seed;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    final palette = <Color>[
      colors.accent,
      colors.info,
      colors.success,
      colors.warning,
      theme.colorScheme.tertiary,
    ];
    final tint = palette[_tintIndex(seed ?? label, palette.length)];
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tint.withOpacity(0.15),
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: tint.withOpacity(0.22)),
      ),
      child: Text(
        monogramFor(label),
        maxLines: 1,
        overflow: TextOverflow.clip,
        style: TextStyle(
          color: tint,
          fontWeight: FontWeight.w800,
          fontSize: size * 0.34,
        ),
      ),
    );
  }
}
