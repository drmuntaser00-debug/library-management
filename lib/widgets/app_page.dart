import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';

/// هيكل صفحة موحد: شريط عنوان + محتوى بحد أقصى للعرض في الشاشات الكبيرة.
class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    required this.title,
    required this.body,
    this.actions,
    this.floatingActionButton,
    this.showBack = true,
  });

  final String title;
  final Widget body;
  final List<Widget>? actions;
  final Widget? floatingActionButton;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: showBack,
        title: Text(title),
        actions: actions,
      ),
      body: SafeArea(top: false, child: body),
      floatingActionButton: floatingActionButton,
    );
  }
}

/// غلاف محتوى يضبط الحواف والحد الأقصى للعرض في الشاشات الكبيرة.
class AppContent extends StatelessWidget {
  const AppContent({super.key, required this.child, this.padding = AppSpacing.pagePadding});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.topStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSpacing.maxContentWidth),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}
