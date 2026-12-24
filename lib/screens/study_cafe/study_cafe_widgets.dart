import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/repositories/subscriber_repository.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/study_cafe_strings.dart';
import '../../models/models.dart';
import '../../services/study_cafe/study_cafe_rules.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_card.dart';
import '../../widgets/barcode_scanner_sheet.dart';

/// يفتح ماسح الباركود ويرجع النص الممسوح.
Future<String?> scanStudyCode(BuildContext context) async {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const SizedBox(height: 520, child: BarcodeScannerSheet()),
  );
}

/// يحوّل نتيجة المسح إلى مشترك: كود QR عضوية أو رقم مشترك أو بحث بالاسم/الهاتف.
Future<Subscriber?> resolveMemberByScan(
  BuildContext context,
  String raw, {
  int? branchId,
}) async {
  final repo = context.read<SubscriberRepository>();
  final id = parseStudyMemberQr(raw);
  if (id != null) return repo.getById(id);
  final list = await repo.list(search: raw, branchId: branchId);
  if (list.isNotEmpty) return list.first;
  final all = await repo.list(search: raw);
  return all.isNotEmpty ? all.first : null;
}

/// نافذة اختيار مشترك (بحث + مسح QR).
Future<Subscriber?> pickStudyMember(BuildContext context, {int? branchId}) async {
  return showModalBottomSheet<Subscriber>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _MemberPickerSheet(branchId: branchId),
  );
}

class _MemberPickerSheet extends StatefulWidget {
  const _MemberPickerSheet({this.branchId});

  final int? branchId;

  @override
  State<_MemberPickerSheet> createState() => _MemberPickerSheetState();
}

class _MemberPickerSheetState extends State<_MemberPickerSheet> {
  final TextEditingController _search = TextEditingController();
  List<Subscriber> _members = <Subscriber>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    final list = await context.read<SubscriberRepository>().list(
          search: _search.text,
          branchId: widget.branchId,
        );
    if (!mounted) return;
    setState(() {
      _members = list;
      _loading = false;
    });
  }

  Future<void> _scan() async {
    final raw = await scanStudyCode(context);
    if (raw == null || !mounted) return;
    final member = await resolveMemberByScan(context, raw, branchId: widget.branchId);
    if (!mounted) return;
    if (member != null) {
      Navigator.of(context).pop(member);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.s.t('sc_no_members'))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: AppSpacing.lg,
          right: AppSpacing.lg,
          top: AppSpacing.lg,
          bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    studyCafeText(strings, 'sc_select_member'),
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                  ),
                ),
                IconButton(
                  tooltip: studyCafeText(strings, 'sc_scan_qr'),
                  onPressed: _scan,
                  icon: const Icon(Icons.qr_code_scanner),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            TextField(
              controller: _search,
              onChanged: (_) => _load(),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: strings.t('search'),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Flexible(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _members.isEmpty
                      ? Center(child: Text(studyCafeText(strings, 'sc_no_members')))
                      : ListView.builder(
                          shrinkWrap: true,
                          itemCount: _members.length,
                          itemBuilder: (context, index) {
                            final member = _members[index];
                            return ListTile(
                              leading: const Icon(Icons.person_outline),
                              title: Text(member.name),
                              subtitle: Text(member.phone ?? ''),
                              onTap: () => Navigator.of(context).pop(member),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

/// بطاقة إحصائية صغيرة داخل شاشات مكتبة المذاكرة.
class StudyStatTile extends StatelessWidget {
  const StudyStatTile({
    super.key,
    required this.title,
    required this.value,
    this.icon,
  });

  final String title;
  final String value;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              if (icon != null) Icon(icon, size: 18),
              if (icon != null) const SizedBox(width: 6),
              Expanded(child: Text(title, style: Theme.of(context).textTheme.bodySmall)),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
        ],
      ),
    );
  }
}
