import 'package:flutter/material.dart';

/// مقاسات المسافات والحواف الموحدة في كل الواجهة.
class AppSpacing {
  AppSpacing._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;

  static const double radiusSm = 8;
  static const double radiusMd = 12;
  static const double radiusLg = 16;
  static const double radiusXl = 24;
  static const double radiusCard = 16;
  static const double radiusPill = 999;

  static const double maxContentWidth = 1280;
  static const double wideBreakpoint = 900;
  static const double railExtendedBreakpoint = 1200;

  static const EdgeInsets pagePadding = EdgeInsets.all(lg);
  static const EdgeInsets pagePaddingWide = EdgeInsets.all(xl);
  static const EdgeInsets cardPadding = EdgeInsets.all(lg);

  static const double gapXs = xs;
  static const double gapSm = sm;
  static const double gapMd = md;
  static const double gapLg = lg;
  static const double gapXl = xl;
}
