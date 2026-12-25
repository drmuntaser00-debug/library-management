import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_strings.dart';
import '../../l10n/license_strings.dart';
import '../../services/cloud/cloud_account_service.dart';
import '../../services/licensing/license_api.dart';
import '../../services/licensing/license_plans.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_dropdown.dart';
import '../../widgets/app_page.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/primary_button.dart';
import '../../widgets/secondary_button.dart';
import 'license_activation_card.dart';

/// إصدار أكواد تفعيل (لمالك المنصة). السيرفر هو اللي بيتأكد إن الحساب من
/// فريق platform-admins، والشاشة دي مجرد واجهة.
class IssueCodesScreen extends StatefulWidget {
  const IssueCodesScreen({super.key, this.api});

  final LicenseApi? api;

  @override
  State<IssueCodesScreen> createState() => _IssueCodesScreenState();
}

class _IssueCodesScreenState extends State<IssueCodesScreen> {
  static const List<String> _plans = <String>['monthly', 'quarterly', 'semiannual', 'yearly', 'lifetime'];
  LicenseTier _tier = LicenseTier.pro;
  String _plan = 'monthly';
  final TextEditingController _count = TextEditingController(text: '1');
  final TextEditingController _note = TextEditingController();
  bool _busy = false;
  String? _error;
  List<String> _codes = const <String>[];

  @override
  void dispose() {
    _count.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _issue() async {
    final strings = context.s;
    final api = widget.api ?? AppwriteLicenseApi(context.read<CloudAccountService>().client);
    final count = int.tryParse(_count.text.trim()) ?? 0;
    if (count < 1 || count > 100) return;
    setState(() {
      _busy = true;
      _error = null;
      _codes = const <String>[];
    });
    try {
      final result = await api.call('issue', <String, Object?>{
        'tier': _tier.name,
        'plan': _plan,
        'count': count,
        'note': _note.text.trim(),
      });
      if (!mounted) return;
      if (result.ok) {
        setState(() => _codes = (result.body['codes'] as List?)?.map((e) => '$e').toList() ?? const <String>[]);
      } else if (result.error == 'NOT_ADMIN') {
        setState(() => _error = licText(strings, 'issue_err_NOT_ADMIN'));
      } else if (result.error == 'LIFETIME_LIMIT') {
        setState(() => _error = licText(strings, 'issue_err_LIFETIME_LIMIT', <String, Object>{
              'remaining': '${result.body['remaining'] ?? 0}',
            }));
      } else {
        setState(() => _error = licError(strings, result.error ?? 'SERVER_ERROR'));
      }
    } on LicenseApiException catch (e) {
      if (mounted) setState(() => _error = licError(strings, e.code));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final cloud = context.watch<CloudAccountService>();
    return AppPage(
      title: licText(strings, 'issue_title'),
      body: ListView(
        padding: AppSpacing.pagePadding,
        children: <Widget>[
          Text(licText(strings, 'issue_desc'), style: TextStyle(color: colors.muted)),
          const SizedBox(height: AppSpacing.md),
          if (!cloud.isSignedIn && widget.api == null)
            Text(licText(strings, 'issue_need_cloud'), style: TextStyle(color: colors.danger))
          else
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  AppDropdownField<LicenseTier>(
                    value: _tier,
                    label: licText(strings, 'issue_tier'),
                    icon: Icons.layers_outlined,
                    items: <DropdownMenuItem<LicenseTier>>[
                      for (final t in LicenseTier.values)
                        DropdownMenuItem<LicenseTier>(value: t, child: Text(licenseTierName(strings, t))),
                    ],
                    onChanged: (v) => setState(() => _tier = v ?? _tier),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppDropdownField<String>(
                    value: _plan,
                    label: licText(strings, 'issue_plan'),
                    icon: Icons.event_outlined,
                    items: <DropdownMenuItem<String>>[
                      for (final p in _plans) DropdownMenuItem<String>(value: p, child: Text(licPlanName(strings, p))),
                    ],
                    onChanged: (v) => setState(() => _plan = v ?? _plan),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppTextField(
                    controller: _count,
                    label: licText(strings, 'issue_count'),
                    icon: Icons.numbers,
                    keyboardType: TextInputType.number,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppTextField(controller: _note, label: licText(strings, 'issue_note'), icon: Icons.notes),
                  const SizedBox(height: AppSpacing.md),
                  AppPrimaryButton(
                    label: licText(strings, 'issue_go'),
                    icon: Icons.key_outlined,
                    loading: _busy,
                    expanded: true,
                    onPressed: _busy ? null : _issue,
                  ),
                  if (_error != null) ...<Widget>[
                    const SizedBox(height: AppSpacing.sm),
                    Text(_error!, style: TextStyle(color: colors.danger)),
                  ],
                ],
              ),
            ),
          if (_codes.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            Text(licText(strings, 'issue_once_warning'),
                style: TextStyle(color: colors.danger, fontWeight: FontWeight.w700)),
            const SizedBox(height: AppSpacing.sm),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (final code in _codes)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: SelectableText(
                        code,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(fontFamily: 'monospace', fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                    ),
                  const SizedBox(height: AppSpacing.sm),
                  AppSecondaryButton(
                    label: licText(strings, 'issue_copy_all'),
                    icon: Icons.copy,
                    expanded: true,
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: _codes.join('\n')));
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text(licText(strings, 'issue_copied'))));
                    },
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
