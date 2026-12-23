import 'package:flutter/material.dart';

import '../navigation/home_section.dart';
import '../widgets/dashboard_content.dart';

/// لوحة تحكم الموظف: مؤشرات مبسطة وإجراءات سريعة.
class EmployeeDashboard extends StatelessWidget {
  const EmployeeDashboard({super.key, required this.onOpen});

  final void Function(HomeSection section) onOpen;

  @override
  Widget build(BuildContext context) {
    return DashboardContent(
      onOpen: onOpen,
      showFinancials: false,
      showAdminActions: false,
    );
  }
}
