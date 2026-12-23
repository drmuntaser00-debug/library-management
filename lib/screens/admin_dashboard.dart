import 'package:flutter/material.dart';

import '../navigation/home_section.dart';
import '../widgets/dashboard_content.dart';

/// لوحة تحكم المدير: مؤشرات مالية وكاملة + إجراءات إدارية.
class AdminDashboard extends StatelessWidget {
  const AdminDashboard({super.key, required this.onOpen});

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
