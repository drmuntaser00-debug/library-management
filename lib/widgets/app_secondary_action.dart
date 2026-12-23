import 'package:flutter/material.dart';

/// زر إجراء ثانوي خفيف (محدد بأيقونة) يُستخدم في شاشات التقارير والأدوات.
class AppSecondaryAction extends StatelessWidget {
  const AppSecondaryAction({
    super.key,
    required this.label,
    required this.icon,
    this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 18),
      label: Text(label),
    );
  }
}
