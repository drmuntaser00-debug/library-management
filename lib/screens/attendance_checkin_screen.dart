import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/attendance_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/attendance_shortcut_strings.dart';
import '../l10n/feature_strings.dart';
import '../models/models.dart';
import '../services/attendance/checkin_qr.dart';
import '../services/lan/lan_order_server.dart';
import '../services/sync/hub_client_mode.dart';
import '../state/auth_state.dart';
import '../state/lan_sync_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/barcode_scanner_sheet.dart';
import '../widgets/empty_state.dart';
import '../widgets/primary_button.dart';
import '../widgets/section_header.dart';

/// شاشة تسجيل الحضور السريع للموظف: تعرض حالته اليوم وتفتح ماسح QR البوابة
/// على طول (مسحة واحدة) من غير قائمة الموظفين أو أي صلاحيات إدارة.
class AttendanceCheckinScreen extends StatefulWidget {
  const AttendanceCheckinScreen({super.key});

  @override
  State<AttendanceCheckinScreen> createState() => _AttendanceCheckinScreenState();
}

class _AttendanceCheckinScreenState extends State<AttendanceCheckinScreen> {
  bool _loading = true;
  bool _scanning = false;
  bool _autoScanDone = false;
  AttendanceRecord? _lastToday;
  double _hoursToday = 0;
  List<AttendanceRecord> _records = <AttendanceRecord>[];
  String _localIp = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final user = context.read<AuthState>().currentUser;
    if (user == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final repo = context.read<AttendanceRepository>();
      final today = await repo.lastTodayFor(
        userId: user.id,
        username: user.username,
        userName: user.displayName,
      );
      final hours = user.id == null ? 0.0 : await repo.hoursForDay(user.id!);
      final raw = await repo.list(limit: 50);
      final mine = <AttendanceRecord>[
        for (final record in raw)
          if (_recordBelongsTo(record, user)) record,
      ];
      var localIp = '';
      try {
        localIp = await LanOrderServer.detectLanIp() ?? '';
      } catch (_) {
        localIp = '';
      }
      if (!mounted) return;
      setState(() {
        _lastToday = today;
        _hoursToday = hours;
        _records = mine;
        _localIp = localIp;
        _loading = false;
      });
      _maybeAutoScan();
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _recordBelongsTo(AttendanceRecord record, User user) {
    if (user.id != null && record.userId == user.id) return true;
    final username = user.username.trim();
    if (username.isNotEmpty && (record.username ?? '').trim() == username) return true;
    final name = user.displayName.trim();
    return name.isNotEmpty && record.userName.trim() == name;
  }

  /// نفتح الماسح تلقائياً مرة واحدة بعد ما الشاشة تظهر (اختصار بمسحة واحدة).
  void _maybeAutoScan() {
    if (_autoScanDone) return;
    _autoScanDone = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future<void>.delayed(const Duration(milliseconds: 300), () {
        if (mounted) _scanGateQr();
      });
    });
  }

  Future<String?> _scanCode() async {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const SizedBox(height: 520, child: BarcodeScannerSheet()),
    );
  }

  Future<void> _scanGateQr() async {
    if (_scanning || !mounted) return;
    final strings = context.s;
    final raw = await _scanCode();
    if (raw == null || !mounted) return;
    final siteId = CheckinQrPayload.decodeSiteId(raw);
    if (siteId == null) {
      showAppSnackBar(context, featureText(strings, 'checkin_invalid_qr'), type: AppSnackType.error);
      return;
    }
    final user = context.read<AuthState>().currentUser;
    if (user == null) {
      showAppSnackBar(context, featureText(strings, 'checkin_need_login'), type: AppSnackType.warning);
      return;
    }
    setState(() => _scanning = true);
    try {
      final lanSync = context.read<LanSyncState>();
      final hubService = context.read<HubClientService>();
      final hubConfig = await hubService.loadConfig();
      final localIp = await LanOrderServer.detectLanIp() ?? _localIp;
      if (!mounted) return;
      final onNetwork = CheckinNetworkGuard.isOnVenueNetwork(
        hubUrl: hubConfig.isClient && hubConfig.isConfigured ? hubConfig.hubUrl : null,
        localIp: localIp,
      );
      if (!onNetwork) {
        showAppSnackBar(context, featureText(strings, 'checkin_not_on_network'), type: AppSnackType.error);
        return;
      }
      final repo = context.read<AttendanceRepository>();
      if (hubConfig.isClient && hubConfig.isConfigured) {
        final result = await hubService.checkInAtGate(
          siteId: siteId,
          deviceId: lanSync.deviceId,
          deviceName: lanSync.deviceName,
          deviceModel: lanSync.deviceModel,
        );
        if (!mounted) return;
        if (result['ok'] != true) {
          final code = '${result['error'] ?? ''}';
          final key = switch (code) {
            'HUB_UNREACHABLE' => 'checkin_hub_unreachable',
            'HUB_AUTH_REQUIRED' => 'checkin_hub_auth_required',
            'HUB_DEVICE_MISMATCH' => 'checkin_hub_device_mismatch',
            _ => 'checkin_hub_checkin_failed',
          };
          showAppSnackBar(context, featureText(strings, key), type: AppSnackType.error);
          return;
        }
        final record = result['record'] is Map
            ? Map<String, dynamic>.from(result['record'] as Map)
            : <String, dynamic>{};
        final at = DateTime.tryParse('${record['at'] ?? ''}') ?? DateTime.now();
        if (result['alreadyCheckedIn'] == true) {
          showAppSnackBar(
            context,
            featureFormat(strings, 'checkin_already', <String, Object>{'time': Formatters.dateTime(at)}),
            type: AppSnackType.info,
          );
          await _load();
          return;
        }
        await repo.record(
          userId: user.id,
          username: user.username,
          userName: user.displayName,
          type: 'check_in',
          method: 'qr',
          at: at,
          deviceId: lanSync.deviceId,
          deviceName: lanSync.deviceName,
          deviceModel: lanSync.deviceModel,
          ip: localIp,
          siteId: siteId,
          notes: 'hub:${record['id'] ?? ''}',
        );
        if (!mounted) return;
        showAppSnackBar(
          context,
          featureFormat(strings, 'checkin_success', <String, Object>{'name': user.displayName}),
          type: AppSnackType.success,
        );
      } else {
        final last = await repo.lastTodayFor(
          userId: user.id,
          username: user.username,
          userName: user.displayName,
        );
        final decision = attendanceCheckinDecision(
          lastWasCheckIn: last?.isCheckIn,
          lastAt: last?.at,
          now: DateTime.now(),
        );
        if (!mounted) return;
        if (decision == AttendanceCheckinDecision.alreadyCheckedIn) {
          showAppSnackBar(
            context,
            featureFormat(strings, 'checkin_already', <String, Object>{
              'time': Formatters.dateTime(last!.at),
            }),
            type: AppSnackType.info,
          );
          await _load();
          return;
        }
        await repo.record(
          userId: user.id,
          username: user.username,
          userName: user.displayName,
          type: 'check_in',
          method: 'qr',
          deviceId: lanSync.deviceId,
          deviceName: lanSync.deviceName,
          deviceModel: lanSync.deviceModel,
          ip: localIp,
          siteId: siteId,
        );
        if (!mounted) return;
        showAppSnackBar(
          context,
          featureFormat(strings, 'checkin_success', <String, Object>{'name': user.displayName}),
          type: AppSnackType.success,
        );
      }
      await _load();
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final user = context.watch<AuthState>().currentUser;
    return Scaffold(
      appBar: AppBar(title: Text(attendanceShortcutText(strings, 'attendance_quick_title'))),
      body: user == null
          ? EmptyState(
              icon: Icons.lock_outline,
              title: featureText(strings, 'checkin_need_login'),
            )
          : _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: AppSpacing.pagePadding,
                  children: <Widget>[
                    AppCard(
                      child: Row(
                        children: <Widget>[
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: (_lastToday?.isCheckIn == true ? colors.success : colors.warning)
                                  .withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              _lastToday?.isCheckIn == true
                                  ? Icons.check_circle_outline
                                  : Icons.schedule_outlined,
                              color: _lastToday?.isCheckIn == true ? colors.success : colors.warning,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  user.displayName,
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _statusText(strings),
                                  style: TextStyle(color: colors.muted, fontSize: 12.5),
                                ),
                                Text(
                                  attendanceShortcutFormat(
                                    strings,
                                    'attendance_quick_hours',
                                    <String, Object>{'hours': _hoursToday.toStringAsFixed(2)},
                                  ),
                                  style: TextStyle(color: colors.muted, fontSize: 12.5),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    AppPrimaryButton(
                      label: attendanceShortcutText(strings, 'attendance_quick_scan'),
                      icon: Icons.qr_code_scanner,
                      loading: _scanning,
                      expanded: true,
                      onPressed: _scanning ? null : _scanGateQr,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      attendanceShortcutText(strings, 'attendance_quick_hint'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colors.muted, fontSize: 12),
                    ),
                    if (_records.isNotEmpty) ...<Widget>[
                      const SizedBox(height: AppSpacing.xl),
                      SectionHeader(
                        title: attendanceShortcutText(strings, 'attendance_quick_recent'),
                        icon: Icons.history,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      for (final record in _records.take(10))
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            record.isCheckIn ? Icons.login : Icons.logout,
                            color: record.isCheckIn ? colors.success : colors.warning,
                          ),
                          title: Text(
                            attendanceShortcutText(
                              strings,
                              record.isCheckIn ? 'attendance_quick_in' : 'attendance_quick_out',
                            ),
                          ),
                          subtitle: Text(
                            '${Formatters.dateTime(record.at)}'
                            '${record.deviceName == null || record.deviceName!.isEmpty ? '' : ' • ${record.deviceName}'}',
                          ),
                        ),
                    ],
                    const SizedBox(height: AppSpacing.xxl),
                  ],
                ),
    );
  }

  String _statusText(AppStrings strings) {
    final last = _lastToday;
    if (last == null) {
      return attendanceShortcutText(strings, 'attendance_quick_status_none');
    }
    final key = last.isCheckIn ? 'attendance_quick_status_in' : 'attendance_quick_status_out';
    return attendanceShortcutFormat(strings, key, <String, Object>{
      'time': Formatters.dateTime(last.at),
    });
  }
}
