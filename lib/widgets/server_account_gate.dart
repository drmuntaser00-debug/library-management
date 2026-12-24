import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../services/security/permissions.dart';
import '../state/auth_state.dart';
import 'app_page.dart';
import 'no_access_view.dart';

/// يحمي شاشات النظام والإعدادات: تظهر فقط في حساب السيرفر (المدير العام/المسؤول العام).
class ServerAccountGate extends StatelessWidget {
  const ServerAccountGate({
    super.key,
    required this.child,
    this.title,
    this.asPage = false,
  });

  final Widget child;
  final String? title;
  final bool asPage;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthState>().currentUser;
    if (isServerAccount(user)) return child;
    if (asPage) {
      return AppPage(
        title: title ?? context.s.t('app_name'),
        body: const NoAccessView(),
      );
    }
    return const NoAccessView();
  }
}
