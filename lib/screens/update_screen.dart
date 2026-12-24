import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_strings.dart';
import '../l10n/update_strings.dart';
import '../services/update/app_update_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_card.dart';
import '../widgets/app_page.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/primary_button.dart';
import '../widgets/secondary_button.dart';
import '../widgets/section_header.dart';

/// شاشة تحديث التطبيق: تفحص آخر إصدار على GitHub، تعرض التغييرات،
/// تحمل ملف APK وتفتح شاشة التثبيت على أندرويد.
class UpdateScreen extends StatefulWidget {
  const UpdateScreen({super.key, this.service});

  final AppUpdateService? service;

  @override
  State<UpdateScreen> createState() => _UpdateScreenState();
}

class _UpdateScreenState extends State<UpdateScreen> {
  late final AppUpdateService _service;
  String _currentVersion = '';
  AppUpdateInfo? _latest;
  bool _checking = false;
  bool _downloading = false;
  bool _hasUpdate = false;
  String? _errorCode;
  String? _errorDetail;
  double? _progress;
  String? _downloadedPath;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? AppUpdateService();
    _init();
  }

  Future<void> _init() async {
    final version = await _service.currentVersion();
    if (mounted) setState(() => _currentVersion = version);
    await _check();
  }

  Future<void> _check() async {
    if (_checking || _downloading) return;
    setState(() {
      _checking = true;
      _errorCode = null;
      _errorDetail = null;
      _downloadedPath = null;
      _progress = null;
    });
    try {
      final info = await _service.fetchLatestRelease();
      if (!mounted) return;
      setState(() {
        _latest = info;
        _hasUpdate = info.version.isNotEmpty && compareVersions(info.version, _currentVersion) > 0;
      });
    } on AppUpdateException catch (e) {
      if (!mounted) return;
      setState(() {
        _latest = null;
        _hasUpdate = false;
        _errorCode = e.code;
        _errorDetail = e.detail;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _latest = null;
        _hasUpdate = false;
        _errorCode = 'UNKNOWN';
        _errorDetail = '$e';
      });
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _download() async {
    final info = _latest;
    if (info == null || _downloading) return;
    final strings = context.s;
    if (!info.hasApk) {
      showAppSnackBar(context, updateText(strings, 'update_error_no_apk'), type: AppSnackType.error);
      return;
    }
    setState(() {
      _downloading = true;
      _progress = 0;
      _errorCode = null;
      _errorDetail = null;
      _downloadedPath = null;
    });
    try {
      final file = await _service.downloadApk(info, onProgress: (received, total) {
        if (!mounted || total <= 0) return;
        setState(() => _progress = (received / total).clamp(0.0, 1.0));
      });
      if (!mounted) return;
      setState(() {
        _downloadedPath = file.path;
        _progress = 1;
      });
    } on AppUpdateException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorCode = e.code.startsWith('DOWNLOAD') || e.code == 'OFFLINE' || e.code == 'TIMEOUT'
            ? e.code
            : 'DOWNLOAD_FAILED';
        _errorDetail = e.detail;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorCode = 'DOWNLOAD_FAILED';
        _errorDetail = '$e';
      });
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _install() async {
    final path = _downloadedPath;
    if (path == null) return;
    if (!Platform.isAndroid) {
      showAppSnackBar(
        context,
        updateText(context.s, 'update_android_only'),
        type: AppSnackType.warning,
      );
      return;
    }
    final allowed = await _service.canInstallPackages();
    if (!allowed) {
      if (!mounted) return;
      final strings = context.s;
      final open = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(updateText(strings, 'update_permission_title')),
          content: Text(updateText(strings, 'update_permission_body')),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(strings.t('cancel')),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(updateText(strings, 'update_permission_open')),
            ),
          ],
        ),
      );
      if (open == true) {
        await _service.openInstallPermissionSettings();
      }
      return;
    }
    try {
      await _service.installApk(path);
    } on AppUpdateException catch (_) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        updateText(context.s, 'update_error_install'),
        type: AppSnackType.error,
      );
    }
  }

  Future<void> _openReleases() async {
    final latest = _latest;
    final url = (latest != null && latest.releaseUrl.isNotEmpty) ? latest.releaseUrl : _service.releasesUrl;
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  String _errorText(AppStrings strings, String code) {
    switch (code) {
      case 'NO_RELEASE':
        return updateText(strings, 'update_error_not_found');
      case 'OFFLINE':
      case 'TIMEOUT':
        return updateText(strings, 'update_error_offline');
      case 'NO_APK':
        return updateText(strings, 'update_error_no_apk');
      case 'ANDROID_ONLY':
        return updateText(strings, 'update_android_only');
      default:
        if (code.startsWith('DOWNLOAD')) {
          return updateFormat(strings, 'update_error_download', <String, Object>{'error': code});
        }
        return updateFormat(strings, 'update_error_generic', <String, Object>{'error': code});
    }
  }

  Widget _row(BuildContext context, String label, String value) {
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(label)),
          Text(value, style: TextStyle(color: colors.muted, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final latest = _latest;
    final downloaded = _downloadedPath != null;
    final percent = ((_progress ?? 0) * 100).clamp(0, 100).round();
    return AppPage(
      title: updateText(strings, 'update_title'),
      actions: <Widget>[
        IconButton(
          tooltip: updateText(strings, 'update_check'),
          icon: const Icon(Icons.refresh),
          onPressed: (_checking || _downloading) ? null : _check,
        ),
      ],
      body: ListView(
        padding: AppSpacing.pagePadding,
        children: <Widget>[
          Text(updateText(strings, 'update_desc'), style: TextStyle(color: colors.muted)),
          const SizedBox(height: AppSpacing.lg),
          SectionHeader(title: updateText(strings, 'update_title'), icon: Icons.system_update_alt),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _row(
                  context,
                  updateText(strings, 'update_current_version'),
                  _currentVersion.isEmpty ? '...' : _currentVersion,
                ),
                if (latest != null)
                  _row(
                    context,
                    updateText(strings, 'update_latest_version'),
                    latest.tagName.isEmpty ? latest.version : latest.tagName,
                  ),
                const SizedBox(height: AppSpacing.sm),
                if (_checking)
                  Text(
                    updateText(strings, 'update_checking'),
                    style: TextStyle(color: colors.muted, fontWeight: FontWeight.w600),
                  )
                else if (_errorCode != null)
                  Text(
                    _errorText(strings, _errorCode!),
                    style: TextStyle(color: colors.danger, fontWeight: FontWeight.w600),
                  )
                else if (latest != null)
                  Text(
                    _hasUpdate
                        ? updateFormat(strings, 'update_available', <String, Object>{'version': latest.version})
                        : updateText(strings, 'update_up_to_date'),
                    style: TextStyle(
                      color: _hasUpdate ? colors.success : colors.muted,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                if (_errorDetail != null && _errorDetail!.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    _errorDetail!,
                    style: TextStyle(color: colors.muted, fontSize: 11.5),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                if (_downloading) ...<Widget>[
                  LinearProgressIndicator(
                    value: _progress != null && _progress! > 0 ? _progress : null,
                    color: colors.info,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    updateFormat(strings, 'update_downloading', <String, Object>{'percent': percent}),
                    style: TextStyle(color: colors.muted, fontSize: 12),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                if (_hasUpdate && !_downloading) ...<Widget>[
                  if (!downloaded)
                    AppPrimaryButton(
                      label: updateText(strings, 'update_download'),
                      icon: Icons.download_outlined,
                      expanded: true,
                      onPressed: _download,
                    )
                  else ...<Widget>[
                    AppPrimaryButton(
                      label: updateText(strings, 'update_install'),
                      icon: Icons.install_mobile_outlined,
                      expanded: true,
                      onPressed: _install,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      updateText(strings, 'update_downloaded'),
                      style: TextStyle(color: colors.success, fontSize: 12),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      updateText(strings, 'update_install_hint'),
                      style: TextStyle(color: colors.muted, fontSize: 11.5),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: AppSpacing.sm),
                ],
                AppSecondaryButton(
                  label: updateText(strings, 'update_check'),
                  icon: Icons.refresh,
                  expanded: true,
                  onPressed: (_checking || _downloading) ? null : _check,
                ),
              ],
            ),
          ),
          if (!Platform.isAndroid) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            Text(
              updateText(strings, 'update_android_only'),
              style: TextStyle(color: colors.muted, fontSize: 12.5),
            ),
          ],
          if (latest != null && latest.notes.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.lg),
            SectionHeader(title: updateText(strings, 'update_notes'), icon: Icons.notes_outlined),
            const SizedBox(height: AppSpacing.sm),
            AppCard(
              child: SelectableText(
                latest.notes,
                style: const TextStyle(fontSize: 13, height: 1.5),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          AppSecondaryButton(
            label: updateText(strings, 'update_open_releases'),
            icon: Icons.open_in_new,
            expanded: true,
            onPressed: _openReleases,
          ),
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }
}
