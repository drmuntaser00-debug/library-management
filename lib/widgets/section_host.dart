import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import 'app_page.dart';

/// يلف شاشة قسم (مبنية كجسم فقط) بصفحة مستقلة بشريط عنوان وزر رجوع موحدين.
class SectionHost extends StatelessWidget {
  const SectionHost({super.key, required this.titleKey, required this.child});

  final String titleKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AppPage(title: context.s.t(titleKey), body: child);
  }
}
