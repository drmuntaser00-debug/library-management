import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'package:provider/provider.dart';

import '../data/repositories/attendance_repository.dart';
import '../data/repositories/auth_repository.dart';
import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../state/live_refresh.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/empty_state.dart';
import '../widgets/section_header.dart';

/// الحضور والانصراف: بصمة/وجه من نظام الجهاز، أو تسجيل يدوي لو الجهاز
/// لا يدعم البصمة. السجلات تُحفظ محلياً في SQLite.
class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen>
    with LiveRefresh<AttendanceScreen> {
  final LocalAuthentication _auth = LocalAuthentication();
  List<User> _users = <User>[];
  List<AttendanceRecord> _records = <AttendanceRecord>[];
  Map<int, double> _hours = <int, double>{};
  bool _loading = true;
  bool _biometricsAvailable = false;

  @override
  void initState() {
    super.initState();
    startLiveRefresh();
    _load();
  }

  @override
  void dispose() {
    stopLiveRefresh();
    super.dispose();
  }

  @override
  void onLiveDataChanged() => _load(silent: true);

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final users = await context.read<AuthRepository>().listUsers();
      final records = await context.read<AttendanceRepository>().list(limit: 100);
      var biometrics = false;
      try {
        biometrics = await _auth.isDeviceSupported() && await _auth.canCheckBiometrics;
      } catch (_) {
        biometrics = false;
      }
      final hours = <int, double>{};
      for (final user in users) {
        if (user.id == null) continue;
        hours[user.id!] = await context.read<AttendanceRepository>().hoursForDay(user.id!);
      }
      if (!mounted) return;
      setState(() {
        _users = users.where((u) => u.isActive).toList();
        _records = records;
        _hours = hours;
        _biometricsAvailable = biometrics;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<bool> _confirmIdentity(String reason) async {
    if (!_biometricsAvailable) return true;
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
          useErrorDialogs: true,
        ),
      );
    } catch (_) {
      return false;
    }
  }

  Future<void> _punch(User user, String type) async {
    final strings = context.s;
    final ok = await _confirmIdentity(type == 'check_in' ? 'تأكيد الحضور بالبصمة' : 'تأكيد الانصراف بالبصمة');
    if (!ok || !mounted) return;
    try {
      await context.read<AttendanceRepository>().record(
            userId: user.id,
            userName: user.displayName,
            type: type,
            method: _biometricsAvailable ? 'biometric' : 'manual',
          );
      if (!mounted) return;
      showAppSnackBar(
        context,
        type == 'check_in' ? 'تم تسجيل حضور ${user.displayName}' : 'تم تسجيل انصراف ${user.displayName}',
        type: AppSnackType.success,
      );
      await _load(silent: true);
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('الحضور والانصراف')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: AppSpacing.pagePadding,
              children: <Widget>[
                AppCard(
                  child: Row(
                    children: <Widget>[
                      Icon(
                        _biometricsAvailable ? Icons.fingerprint : Icons.touch_app_outlined,
                        color: _biometricsAvailable ? colors.success : colors.warning,
                        size: 28,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          _biometricsAvailable
                              ? 'البصمة/الوجه متاحة على هذا الجهاز'
                              : 'الجهاز لا يدعم البصمة — التسجيل اليدوي مفعّل',
                          style: TextStyle(color: colors.muted),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                SectionHeader(title: 'الموظفون', icon: Icons.badge_outlined),
                const SizedBox(height: AppSpacing.sm),
                if (_users.isEmpty)
                  EmptyState(icon: Icons.people_outline, title: strings.t('no_users'))
                else
                  for (final user in _users)
                    AppCard(
                      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  user.displayName,
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                                Text(
                                  'اليوم: ${(_hours[user.id] ?? 0).toStringAsFixed(2)} ساعة',
                                  style: TextStyle(color: colors.muted, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () => _punch(user, 'check_out'),
                            child: const Text('انصراف'),
                          ),
                          const SizedBox(width: 4),
                          FilledButton(
                            onPressed: () => _punch(user, 'check_in'),
                            child: const Text('حضور'),
                          ),
                        ],
                      ),
                    ),
                const SizedBox(height: AppSpacing.xl),
                SectionHeader(title: 'حركة اليوم', icon: Icons.history),
                const SizedBox(height: AppSpacing.sm),
                if (_records.isEmpty)
                  AppCard(child: Text('لا توجد سجلات بعد', style: TextStyle(color: colors.muted)))
                else
                  for (final record in _records.take(30))
                    ListTile(
                      dense: true,
                      leading: Icon(
                        record.isCheckIn ? Icons.login : Icons.logout,
                        color: record.isCheckIn ? colors.success : colors.warning,
                      ),
                      title: Text(record.userName),
                      subtitle: Text('${Formatters.dateTime(record.at)} • ${record.method}'),
                    ),
                const SizedBox(height: AppSpacing.xxl),
              ],
            ),
    );
  }
}
