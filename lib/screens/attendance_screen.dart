import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'package:provider/provider.dart';

import '../data/repositories/attendance_repository.dart';
import '../data/repositories/auth_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/feature_strings.dart';
import '../models/models.dart';
import '../services/attendance/checkin_qr.dart';
import '../services/lan/lan_order_server.dart';
import '../services/platform/desktop_platform.dart';
import '../services/printing/printer_service.dart';
import '../services/sync/hub_client_mode.dart';
import '../state/auth_state.dart';
import '../state/lan_sync_state.dart';
import '../state/live_refresh.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/barcode_scanner_sheet.dart';
import '../widgets/empty_state.dart';
import '../widgets/primary_button.dart';
import '../widgets/qr_view.dart';
import '../widgets/secondary_button.dart';
import '../widgets/section_header.dart';
import '../l10n/ui_strings.dart';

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
  bool _scanning = false;
  String _gateSiteId = 'main';
  String _localIp = '';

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
        biometrics = supportsBiometricAuth &&
            await _auth.isDeviceSupported() &&
            await _auth.canCheckBiometrics;
      } catch (_) {
        biometrics = false;
      }
      final hours = <int, double>{};
      for (final user in users) {
        if (user.id == null) continue;
        hours[user.id!] = await context.read<AttendanceRepository>().hoursForDay(user.id!);
      }
      String siteId = 'main';
      try {
        final settings = context.read<SettingsRepository>();
        siteId = await settings.getString(checkinGateSiteIdKey, fallback: '');
        if (siteId.trim().isEmpty) {
          siteId = 'site-${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';
          await settings.setValue(checkinGateSiteIdKey, siteId);
        }
      } catch (_) {
        siteId = 'main';
      }
      String localIp = '';
      try {
        localIp = await LanOrderServer.detectLanIp() ?? '';
      } catch (_) {
        localIp = '';
      }
      if (!mounted) return;
      setState(() {
        _users = users.where((u) => u.isActive).toList();
        _records = records;
        _hours = hours;
        _biometricsAvailable = biometrics;
        _gateSiteId = siteId;
        _localIp = localIp;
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
    final ok = await _confirmIdentity(type == 'check_in' ? tr('att_confirm_in') : tr('att_confirm_out'));
    if (!ok || !mounted) return;
    try {
      final lanSync = context.read<LanSyncState>();
      await context.read<AttendanceRepository>().record(
            userId: user.id,
            username: user.username,
            userName: user.displayName,
            type: type,
            method: _biometricsAvailable ? 'biometric' : 'manual',
            deviceId: lanSync.deviceId,
            deviceName: lanSync.deviceName,
            deviceModel: lanSync.deviceModel,
            ip: _localIp,
          );
      if (!mounted) return;
      showAppSnackBar(
        context,
        type == 'check_in' ? tr('att_done_in', <String, Object>{'name': user.displayName}) : tr('att_done_out', <String, Object>{'name': user.displayName}),
        type: AppSnackType.success,
      );
      await _load(silent: true);
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  Future<String?> _scanCode() async {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const SizedBox(height: 520, child: BarcodeScannerSheet()),
    );
  }

  Future<void> _scanGateQr() async {
    if (_scanning) return;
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
          await _load(silent: true);
          return;
        }
        await context.read<AttendanceRepository>().record(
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
        final repo = context.read<AttendanceRepository>();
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
      await _load(silent: true);
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _printGateQr() async {
    final strings = context.s;
    final payload = CheckinQrPayload.encode(_gateSiteId);
    final error = await context.read<PrinterService>().printQrLabel(
          title: featureText(strings, 'checkin_qr_title'),
          subtitle: featureText(strings, 'checkin_qr_desc'),
          qrData: payload,
        );
    if (!mounted) return;
    showAppSnackBar(
      context,
      error == null
          ? featureText(strings, 'checkin_qr_printed')
          : featureText(strings, 'checkin_qr_print_failed'),
      type: error == null ? AppSnackType.success : AppSnackType.warning,
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final lanSync = context.watch<LanSyncState>();
    return Scaffold(
      appBar: AppBar(title: Text(tr('att_title'))),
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
                              ? tr('att_bio_ok')
                              : tr('att_bio_no'),
                          style: TextStyle(color: colors.muted),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                SectionHeader(
                  title: featureText(strings, 'checkin_qr_title'),
                  icon: Icons.qr_code_2,
                ),
                const SizedBox(height: AppSpacing.sm),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text(
                        featureText(strings, 'checkin_qr_desc'),
                        style: TextStyle(color: colors.muted, fontSize: 12.5),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Center(
                        child: QrCodeView(data: CheckinQrPayload.encode(_gateSiteId), size: 150),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        CheckinQrPayload.encode(_gateSiteId),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: colors.muted, fontSize: 11),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        featureFormat(strings, 'checkin_device_line', <String, Object>{
                          'device': '${lanSync.deviceName} (${lanSync.deviceId})',
                          'model': lanSync.deviceModel,
                        }),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: colors.muted, fontSize: 11),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        alignment: WrapAlignment.center,
                        children: <Widget>[
                          AppPrimaryButton(
                            label: featureText(strings, 'checkin_scan'),
                            icon: Icons.qr_code_scanner,
                            loading: _scanning,
                            onPressed: _scanning ? null : _scanGateQr,
                          ),
                          AppSecondaryButton(
                            label: featureText(strings, 'checkin_print'),
                            icon: Icons.print_outlined,
                            onPressed: _scanning ? null : _printGateQr,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                SectionHeader(title: tr('att_staff'), icon: Icons.badge_outlined),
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
                                  tr('att_hours_today', <String, Object>{'h': (_hours[user.id] ?? 0).toStringAsFixed(2)}),
                                  style: TextStyle(color: colors.muted, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () => _punch(user, 'check_out'),
                            child: Text(tr('att_out')),
                          ),
                          const SizedBox(width: 4),
                          FilledButton(
                            onPressed: () => _punch(user, 'check_in'),
                            child: Text(tr('att_in')),
                          ),
                        ],
                      ),
                    ),
                const SizedBox(height: AppSpacing.xl),
                SectionHeader(title: tr('att_today'), icon: Icons.history),
                const SizedBox(height: AppSpacing.sm),
                if (_records.isEmpty)
                  AppCard(child: Text(tr('att_empty'), style: TextStyle(color: colors.muted)))
                else
                  for (final record in _records.take(30))
                    ListTile(
                      dense: true,
                      leading: Icon(
                        record.isCheckIn ? Icons.login : Icons.logout,
                        color: record.isCheckIn ? colors.success : colors.warning,
                      ),
                      title: Text(record.userName),
                      subtitle: Text(
                        '${Formatters.dateTime(record.at)} • ${record.method}'
                        '${record.deviceName == null || record.deviceName!.isEmpty ? '' : ' • ${record.deviceName}'}'
                        '${record.flagged ? ' • ${featureText(strings, 'checkin_flagged_offline')}' : ''}',
                      ),
                      trailing: record.flagged
                          ? Tooltip(
                              message: featureText(strings, 'checkin_flagged_offline'),
                              child: Icon(Icons.warning_amber_rounded, color: colors.warning),
                            )
                          : null,
                    ),
                const SizedBox(height: AppSpacing.xxl),
              ],
            ),
    );
  }
}
