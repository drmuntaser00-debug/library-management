import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

enum AppSnackType { info, success, warning, error }

/// رسالة منبثقة موحدة الألوان حسب النوع.
void showAppSnackBar(
  BuildContext context,
  String message, {
  AppSnackType type = AppSnackType.info,
}) {
  final colors = AppColors.of(context);
  Color background;
  switch (type) {
    case AppSnackType.success:
      background = colors.success;
      break;
    case AppSnackType.warning:
      background = colors.warning;
      break;
    case AppSnackType.error:
      background = colors.danger;
      break;
    case AppSnackType.info:
      background = Theme.of(context).colorScheme.primary;
      break;
  }
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: background,
    ),
  );
}
