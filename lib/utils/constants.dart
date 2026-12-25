// lib/utils/constants.dart
import 'package:flutter/material.dart';
import '../l10n/ui_strings.dart';

// Oracle ERP Color Constants
class OracleColors {
  // Primary Colors
  static const Color primaryRed = Color(0xFFE74C3C);
  static const Color primaryBlue = Color(0xFF2E4057);
  static const Color primaryGray = Color(0xFFF8F9FA);
  static const Color primaryDarkGray = Color(0xFF495057);
  static const Color primaryAccent = Color(0xFF3498DB);

  // Secondary Colors
  static const Color lightBlue = Color(0xFFEBF3FD);
  static const Color green = Color(0xFF27AE60);
  static const Color orange = Color(0xFFE67E22);
  static const Color purple = Color(0xFF8E44AD);
  static const Color yellow = Color(0xFFF1C40F);
  static const Color pink = Color(0xFFE91E63);

  // Status Colors
  static const Color success = Color(0xFF28A745);
  static const Color warning = Color(0xFFFFC107);
  static const Color danger = Color(0xFFDC3545);
  static const Color info = Color(0xFF17A2B8);

  // Neutral Colors
  static const Color white = Color(0xFFFFFFFF);
  static const Color black = Color(0xFF000000);
  static const Color lightGray = Color(0xFFADB5BD);
  static const Color mediumGray = Color(0xFF6C757D);
}

// Oracle ERP Typography Constants
class OracleTypography {
  static const TextStyle heading1 = TextStyle(fontSize: 32.0, fontWeight: FontWeight.w700);
  static const TextStyle heading2 = TextStyle(fontSize: 24.0, fontWeight: FontWeight.w600);
  static const TextStyle heading3 = TextStyle(fontSize: 20.0, fontWeight: FontWeight.w600);
  static const TextStyle bodyText = TextStyle(fontSize: 16.0);
  static const TextStyle caption = TextStyle(fontSize: 14.0, color: OracleColors.mediumGray);
}

// Oracle ERP BorderRadius Constants
class OracleBorderRadius {
  static final BorderRadius radiusXS = BorderRadius.circular(4.0);
  static final BorderRadius radiusSM = BorderRadius.circular(8.0);
  static final BorderRadius radiusMD = BorderRadius.circular(12.0);
  static final BorderRadius radiusLG = BorderRadius.circular(16.0);
}

// Oracle ERP Spacing Constants
class OracleSpacing {
  static const double spaceXS = 4.0;
  static const double spaceSM = 8.0;
  static const double spaceMD = 16.0;
  static const double spaceLG = 24.0;
  static const double spaceXL = 32.0;
}

// Global App Constants
class AppConstants {
  static const String appName = 'Library Manager';
  static const Duration splashDuration = Duration(seconds: 2);
}

// Global Utility Functions
class AppUtils {
  // Calculate Days Between Dates
  static int daysBetween(DateTime from, DateTime to) {
    from = DateTime(from.year, from.month, from.day);
    to = DateTime(to.year, to.month, to.day);
    return (to.difference(from).inHours / 24).round();
  }

  // Check if Date is Today
  static bool isToday(DateTime date) {
    final now = DateTime.now();
    return date.year == now.year && date.month == now.month && date.day == now.day;
  }

  // Show Loading Dialog
  static void showLoadingDialog(BuildContext context, [String? message]) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        content: Row(
          children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 20),
            Expanded(
              child: Text(message ?? tr('loading')),
            ),
          ],
        ),
      ),
    );
  }

  // Hide Loading Dialog
  static void hideLoadingDialog(BuildContext context) {
    Navigator.of(context).pop();
  }
}

// Regular Expressions
class OracleRegex {
  static final RegExp email = RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$');
  static final RegExp phone = RegExp(r'^\+?[0-9]{7,15}$');
}
