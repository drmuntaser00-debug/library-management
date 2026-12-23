import 'package:flutter/material.dart';

import '../navigation/home_section.dart';
import '../widgets/dashboard_content.dart';

/// لوحة المسؤول العام: كل المؤشرات + كل الإجراءات الإدارية.
class SuperAdminDashboard extends StatelessWidget {
  const SuperAdminDashboard({super.key, required this.onOpen});

  final void Function(HomeSection section) onOpen;

  @override
  Widget build(BuildContext context) {
    return DashboardContent(
      onOpen: onOpen,
      showFinancials: true,
      showAdminActions: true,
    );
  }
}
