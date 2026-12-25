import 'package:flutter/material.dart';

import '../models/user.dart';
import '../screens/attendance_checkin_screen.dart';
import '../services/security/permissions.dart';
import 'app_nav.dart';

/// يضيف عنصر «تسجيل الحضور» في القائمة الجانبية لكل موظف نشط (ما عدا حساب السيرفر).
/// لو مجموعة «الموظفون» موجودة يتضاف أولها، ولو مش موجودة (زي الكاشير) يظهر
/// كمجموعة مختصرة في أول القائمة عشان الوصول يبقى بضغطة واحدة.
List<AppNavGroupData> withSelfAttendanceGroup(List<AppNavGroupData> groups, User? user) {
  if (!canUseSelfAttendance(user)) return groups;
  final entry = AppNavEntry.page(
    id: 'attendance_checkin',
    titleKey: 'nav_attendance_checkin',
    icon: Icons.qr_code_scanner,
    permission: AppPermission.selfAttendance,
    builder: (_) => const AttendanceCheckinScreen(),
  );
  final result = <AppNavGroupData>[];
  var placed = false;
  for (final group in groups) {
    if (group.group == AppNavGroup.people) {
      result.add(AppNavGroupData(
        AppNavGroup.people,
        <AppNavEntry>[entry, ...group.entries],
      ));
      placed = true;
    } else {
      result.add(group);
    }
  }
  if (!placed) {
    result.insert(0, AppNavGroupData(AppNavGroup.people, <AppNavEntry>[entry]));
  }
  return result;
}
