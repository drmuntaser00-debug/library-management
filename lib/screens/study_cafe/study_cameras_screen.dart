import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/repositories/study_cafe_repository.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/study_cafe_strings.dart';
import '../../models/study_cafe_models.dart';
import '../../services/study_cafe/study_server_client.dart';
import '../../state/branch_state.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_page.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/app_web_view.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/loading_state.dart';

/// الكاميرات: إعداد الكاميرات (اسم، RTSP، مستخدم/كلمة مرور، مفعّلة)،
/// وعرض لقطة من السيرفر المحلي أو فتح البث في WebView داخل التطبيق (RTSP لا يعمل مباشرة بالبث).
class StudyCamerasScreen extends StatefulWidget {
  const StudyCamerasScreen({super.key});

  @override
  State<StudyCamerasScreen> createState() => _StudyCamerasScreenState();
}

class _StudyCamerasScreenState extends State<StudyCamerasScreen> {
  bool _loading = true;
  List<StudyCamera> _cameras = <StudyCamera>[];
  String _serverUrl = 'http://127.0.0.1:8090';
  final TextEditingController _serverController = TextEditingController();
  bool _serverOk = false;
  int _snapshotStamp = DateTime.now().millisecondsSinceEpoch;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _serverController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    final repo = context.read<StudyCafeRepository>();
    final branchId = context.read<BranchState>().currentBranchId;
    final cameras = await repo.listCameras(branchId: branchId);
    final url = await repo.getSetting(StudyCafeRepository.kServerUrl, 'http://127.0.0.1:8090');
    final client = StudyServerClient(url);
    final ok = await client.health();
    if (!mounted) return;
    setState(() {
      _cameras = cameras;
      _serverUrl = url;
      _serverController.text = url;
      _serverOk = ok;
      _loading = false;
    });
  }

  Future<void> _saveServerUrl() async {
    final value = _serverController.text.trim();
    final repo = context.read<StudyCafeRepository>();
    await repo.setSetting(StudyCafeRepository.kServerUrl, value);
    final ok = await StudyServerClient(value).health();
    if (!mounted) return;
    setState(() {
      _serverUrl = value;
      _serverOk = ok;
    });
    showAppSnackBar(
      context,
      ok ? studyCafeText(context.s, 'sc_camera_saved') : studyCafeText(context.s, 'sc_server_url_hint'),
      type: ok ? AppSnackType.success : AppSnackType.warning,
    );
  }

  Future<void> _editCamera({StudyCamera? camera}) async {
    final strings = context.s;
    final name = TextEditingController(text: camera?.name ?? '');
    final rtsp = TextEditingController(text: camera?.rtspUrl ?? '');
    final hls = TextEditingController(text: camera?.hlsUrl ?? '');
    final user = TextEditingController(text: camera?.username ?? '');
    final pass = TextEditingController(text: camera?.password ?? '');
    bool enabled = camera?.enabled ?? true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(
            camera == null
                ? studyCafeText(strings, 'sc_add_camera')
                : studyCafeText(strings, 'sc_cameras_title'),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                AppTextField(controller: name, label: studyCafeText(strings, 'sc_camera_name')),
                const SizedBox(height: AppSpacing.sm),
                AppTextField(controller: rtsp, label: studyCafeText(strings, 'sc_rtsp_url')),
                const SizedBox(height: AppSpacing.sm),
                AppTextField(controller: hls, label: studyCafeText(strings, 'sc_hls_url_optional')),
                const SizedBox(height: AppSpacing.sm),
                AppTextField(controller: user, label: studyCafeText(strings, 'sc_username')),
                const SizedBox(height: AppSpacing.sm),
                AppTextField(controller: pass, label: studyCafeText(strings, 'sc_password'), obscure: true),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(studyCafeText(strings, 'sc_enabled')),
                  value: enabled,
                  onChanged: (value) => setLocal(() => enabled = value),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(studyCafeText(strings, 'sc_cancel')),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(studyCafeText(strings, 'sc_save')),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final repo = context.read<StudyCafeRepository>();
      final branchId = context.read<BranchState>().currentBranchId;
      await repo.saveCamera(
        id: camera?.id,
        name: name.text,
        rtspUrl: rtsp.text,
        hlsUrl: hls.text,
        username: user.text,
        password: pass.text,
        enabled: enabled,
        branchId: camera?.branchId ?? branchId,
      );
      if (mounted) showAppSnackBar(context, studyCafeText(context.s, 'sc_camera_saved'), type: AppSnackType.success);
      _load();
    } catch (e) {
      if (mounted) showAppSnackBar(context, '$e', type: AppSnackType.error);
    }
  }

  Future<void> _deleteCamera(StudyCamera camera) async {
    final strings = context.s;
    final ok = await showConfirmDialog(
      context,
      title: studyCafeText(strings, 'sc_delete'),
      message: camera.name,
      confirmLabel: studyCafeText(strings, 'sc_delete'),
      cancelLabel: studyCafeText(strings, 'sc_cancel'),
      danger: true,
    );
    if (ok != true || camera.id == null || !mounted) return;
    await context.read<StudyCafeRepository>().deleteCamera(camera.id!);
    _load();
  }

  Future<void> _openUrlInApp(String url, String title) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    if (!supportsInAppWebView) {
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched && mounted) {
        showAppSnackBar(context, studyCafeText(context.s, 'sc_camera_hint'), type: AppSnackType.warning);
      }
      return;
    }
    final strings = context.s;
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => AppWebViewScreen(
          title: title,
          url: url,
          openExternalLabel: studyCafeText(strings, 'sc_open_in_browser'),
          onOpenExternal: () {
            launchUrl(uri, mode: LaunchMode.externalApplication);
          },
        ),
      ),
    );
  }

  Future<void> _openLive(StudyCamera camera) async {
    final client = StudyServerClient(_serverUrl);
    final url = camera.hlsUrl != null && camera.hlsUrl!.trim().isNotEmpty
        ? camera.hlsUrl!.trim()
        : client.liveUrl(camera.id ?? 0);
    await _openUrlInApp(url, camera.name);
  }

  void _refreshSnapshots() {
    setState(() => _snapshotStamp = DateTime.now().millisecondsSinceEpoch);
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final client = StudyServerClient(_serverUrl);
    return AppPage(
      title: studyCafeText(strings, 'sc_cameras_title'),
      actions: <Widget>[
        IconButton(
          tooltip: studyCafeText(strings, 'sc_add_camera'),
          icon: const Icon(Icons.add),
          onPressed: () => _editCamera(),
        ),
        IconButton(
          tooltip: studyCafeText(strings, 'sc_snapshot'),
          icon: const Icon(Icons.refresh),
          onPressed: _refreshSnapshots,
        ),
      ],
      body: _loading
          ? const LoadingState()
          : AppContent(
              child: ListView(
                children: <Widget>[
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Icon(
                              _serverOk ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
                              color: _serverOk ? colors.success : colors.warning,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                studyCafeText(strings, 'sc_server_url'),
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        AppTextField(
                          controller: _serverController,
                          label: studyCafeText(strings, 'sc_server_url'),
                          hint: studyCafeText(strings, 'sc_server_url_hint'),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        OutlinedButton(
                          onPressed: _saveServerUrl,
                          child: Text(studyCafeText(strings, 'sc_save')),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(studyCafeText(strings, 'sc_camera_hint'), style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: AppSpacing.md),
                  if (_cameras.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      child: EmptyState(
                        icon: Icons.videocam_off_outlined,
                        title: studyCafeText(strings, 'sc_no_cameras'),
                        message: studyCafeText(strings, 'sc_camera_hint'),
                      ),
                    )
                  else
                    for (final camera in _cameras)
                      AppCard(
                        margin: const EdgeInsets.only(bottom: AppSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Icon(
                                  camera.enabled ? Icons.videocam_outlined : Icons.videocam_off_outlined,
                                  color: camera.enabled ? colors.success : colors.muted,
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: Text(
                                    camera.name,
                                    style: const TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.edit_outlined),
                                  onPressed: () => _editCamera(camera: camera),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () => _deleteCamera(camera),
                                ),
                              ],
                            ),
                            GestureDetector(
                              onTap: camera.id == null
                                  ? null
                                  : () => _openUrlInApp(
                                        '${client.snapshotUrl(camera.id!)}?t=$_snapshotStamp',
                                        camera.name,
                                      ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                                child: AspectRatio(
                                  aspectRatio: 16 / 9,
                                  child: ColoredBox(
                                    color: colors.border,
                                    child: camera.id == null
                                        ? const SizedBox.shrink()
                                        : Image.network(
                                            '${client.snapshotUrl(camera.id!)}?t=$_snapshotStamp',
                                            fit: BoxFit.cover,
                                            errorBuilder: (context, error, stack) => Center(
                                              child: Padding(
                                                padding: const EdgeInsets.all(AppSpacing.md),
                                                child: Text(
                                                  studyCafeText(strings, 'sc_camera_hint'),
                                                  textAlign: TextAlign.center,
                                                  style: Theme.of(context).textTheme.bodySmall,
                                                ),
                                              ),
                                            ),
                                          ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: _refreshSnapshots,
                                    icon: const Icon(Icons.photo_camera_outlined),
                                    label: Text(studyCafeText(strings, 'sc_snapshot')),
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: camera.enabled ? () => _openLive(camera) : null,
                                    icon: const Icon(Icons.play_circle_outline),
                                    label: Text(studyCafeText(strings, 'sc_live')),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                ],
              ),
            ),
    );
  }
}
