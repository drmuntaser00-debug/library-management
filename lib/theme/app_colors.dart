import 'package:flutter/material.dart';

/// ألوان دلالية تكمل ColorScheme (نجاح/تحذير/خطر/حدود/سطح البطاقة...)
/// وتُبنى تلقائياً للثيم الفاتح والداكن، فلا تُكتب ألوان ثابتة داخل الشاشات.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.success,
    required this.warning,
    required this.danger,
    required this.info,
    required this.border,
    required this.muted,
    required this.card,
    required this.successSurface,
    required this.warningSurface,
    required this.dangerSurface,
    required this.infoSurface,
  });

  final Color success;
  final Color warning;
  final Color danger;
  final Color info;
  final Color border;
  final Color muted;
  final Color card;
  final Color successSurface;
  final Color warningSurface;
  final Color dangerSurface;
  final Color infoSurface;

  factory AppColors.light() => const AppColors(
        success: Color(0xFF15803D),
        warning: Color(0xFFB45309),
        danger: Color(0xFFB91C1C),
        info: Color(0xFF1D4ED8),
        border: Color(0xFFE2E8F0),
        muted: Color(0xFF64748B),
        card: Color(0xFFFFFFFF),
        successSurface: Color(0xFFDCFCE7),
        warningSurface: Color(0xFFFEF3C7),
        dangerSurface: Color(0xFFFEE2E2),
        infoSurface: Color(0xFFDBEAFE),
      );

  factory AppColors.dark() => const AppColors(
        success: Color(0xFF4ADE80),
        warning: Color(0xFFFBBF24),
        danger: Color(0xFFF87171),
        info: Color(0xFF60A5FA),
        border: Color(0xFF2A3342),
        muted: Color(0xFF94A3B8),
        card: Color(0xFF161D27),
        successSurface: Color(0xFF123322),
        warningSurface: Color(0xFF3A2A0A),
        dangerSurface: Color(0xFF3B1515),
        infoSurface: Color(0xFF12233F),
      );

  static AppColors of(BuildContext context) =>
      Theme.of(context).extension<AppColors>() ?? AppColors.light();

  @override
  AppColors copyWith({
    Color? success,
    Color? warning,
    Color? danger,
    Color? info,
    Color? border,
    Color? muted,
    Color? card,
    Color? successSurface,
    Color? warningSurface,
    Color? dangerSurface,
    Color? infoSurface,
  }) {
    return AppColors(
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
      info: info ?? this.info,
      border: border ?? this.border,
      muted: muted ?? this.muted,
      card: card ?? this.card,
      successSurface: successSurface ?? this.successSurface,
      warningSurface: warningSurface ?? this.warningSurface,
      dangerSurface: dangerSurface ?? this.dangerSurface,
      infoSurface: infoSurface ?? this.infoSurface,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    return AppColors(
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      info: Color.lerp(info, other.info, t)!,
      border: Color.lerp(border, other.border, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      card: Color.lerp(card, other.card, t)!,
      successSurface: Color.lerp(successSurface, other.successSurface, t)!,
      warningSurface: Color.lerp(warningSurface, other.warningSurface, t)!,
      dangerSurface: Color.lerp(dangerSurface, other.dangerSurface, t)!,
      infoSurface: Color.lerp(infoSurface, other.infoSurface, t)!,
    );
  }
}
