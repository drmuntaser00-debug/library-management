import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/repositories/study_cafe_repository.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/study_cafe_strings.dart';
import '../../models/models.dart';
import '../../models/study_cafe_models.dart';
import '../../services/study_cafe/study_cafe_rules.dart';
import '../../state/branch_state.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_page.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/loading_state.dart';
import 'study_cafe_widgets.dart';

/// الزيارات والحضور: عدّاد الجلسة، عدّاد انتهاء الاشتراك، تسجيل الدخول/الخروج.
class StudyVisitsScreen extends StatefulWidget {
  const StudyVisitsScreen({super.key});

  @override
  State<StudyVisitsScreen> createState() => _StudyVisitsScreenState();
}

class _StudyVisitsScreenState extends State<StudyVisitsScreen> {
  bool _loading = true;
  List<StudyVisit> _openVisits = <StudyVisit>[];
  List<StudyVisit> _recent = <StudyVisit>[];
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _load();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    final repo = context.read<StudyCafeRepository>();
    final branchId = context.read<BranchState>().currentBranchId;
    final open = await repo.listOpenVisits(branchId: branchId);
    final recent = await repo.listRecentVisits(branchId: branchId, limit: 20);
    if (!mounted) return;
    setState(() {
      _openVisits = open;
      _recent = recent;
      _loading = false;
    });
  }

  Future<void> _checkInByQr() async {
    final strings = context.s;
    final raw = await scanStudyCode(context);
    if (raw == null || !mounted) return;
    final member = await resolveMemberByScan(context, raw, branchId: context.read<BranchState>().currentBranchId);
    if (!mounted) return;
    if (member == null || member.id == null) {
      showAppSnackBar(context, studyCafeText(strings, 'sc_no_members'), type: AppSnackType.error);
      return;
    }
    await _checkInMember(member);
  }

  Future<void> _checkInByName() async {
    final member = await pickStudyMember(context, branchId: context.read<BranchState>().currentBranchId);
    if (member == null || member.id == null || !mounted) return;
    await _checkInMember(member);
  }

  Future<void> _checkInMember(Subscriber member) async {
    try {
      final repo = context.read<StudyCafeRepository>();
      final branchId = context.read<BranchState>().currentBranchId;
      final visit = await repo.checkIn(memberId: member.id!, branchId: branchId);
      if (!mounted) return;
      final expired = visit.memberSubscriptionEnd == null || visit.memberSubscriptionEnd!.isBefore(DateTime.now());
      showAppSnackBar(
        context,
        expired
            ? '${studyCafeText(context.s, 'sc_visit_created')} • ${studyCafeText(context.s, 'sc_remaining_sub')}: ${membershipCountdownLabel(visit.memberSubscriptionEnd, DateTime.now())}'
            : '${studyCafeText(context.s, 'sc_visit_created')} • ${studyCafeText(context.s, 'sc_remaining_sub')}: ${membershipCountdownLabel(visit.memberSubscriptionEnd, DateTime.now())}',
        type: expired ? AppSnackType.warning : AppSnackType.success,
      );
      _load();
    } catch (e) {
      if (mounted) showAppSnackBar(context, '$e', type: AppSnackType.error);
    }
  }

  Future<void> _checkOut(StudyVisit visit) async {
    final strings = context.s;
    if (visit.id == null) return;
    try {
      final repo = context.read<StudyCafeRepository>();
      final closed = await repo.checkOut(visitId: visit.id!);
      if (!mounted) return;
      final converted = closed.billingType == 'daily';
      showAppSnackBar(
        context,
        '${studyCafeText(strings, 'sc_checked_out')} • ${studyCafeText(strings, 'sc_amount')}: ${closed.amount.toStringAsFixed(2)}'
        '${converted ? " • ${studyCafeText(strings, 'sc_provider_local')}" : ''}',
        type: AppSnackType.success,
      );
      _load();
    } on StudyOpenTabException catch (e) {
      if (!mounted) return;
      final choice = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(studyCafeText(strings, 'sc_exit_blocked_title')),
          content: Text(studyCafeFormat(strings, 'sc_exit_blocked_body', <String, Object>{
            'amount': e.total.toStringAsFixed(2),
          })),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('cancel'),
              child: Text(studyCafeText(strings, 'sc_cancel')),
            ),
            OutlinedButton(
              onPressed: () => Navigator.of(ctx).pop('credit'),
              child: Text(studyCafeText(strings, 'sc_mark_credit')),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop('settle'),
              child: Text(studyCafeText(strings, 'sc_settle_now')),
            ),
          ],
        ),
      );
      if (choice == 'credit') {
        await repo.checkOut(visitId: visit.id!, markTabOnCredit: true);
        if (mounted) showAppSnackBar(context, studyCafeText(strings, 'sc_checked_out'), type: AppSnackType.success);
        _load();
      } else if (choice == 'settle') {
        await repo.settleTab(tabId: e.tabId, paymentMethod: 'cash');
        if (mounted) showAppSnackBar(context, studyCafeText(strings, 'sc_tab_settled'), type: AppSnackType.success);
        _load();
      }
    } catch (e) {
      if (mounted) showAppSnackBar(context, '$e', type: AppSnackType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final now = DateTime.now();
    return AppPage(
      title: studyCafeText(strings, 'sc_visits'),
      actions: <Widget>[
        IconButton(
          tooltip: studyCafeText(strings, 'sc_check_in_qr'),
          icon: const Icon(Icons.qr_code_scanner),
          onPressed: _checkInByQr,
        ),
        IconButton(
          tooltip: studyCafeText(strings, 'sc_check_in'),
          icon: const Icon(Icons.person_add_alt_1),
          onPressed: _checkInByName,
        ),
      ],
      body: _loading
          ? const LoadingState()
          : AppContent(
              child: ListView(
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _checkInByQr,
                          icon: const Icon(Icons.qr_code_scanner),
                          label: Text(studyCafeText(strings, 'sc_check_in_qr')),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _checkInByName,
                          icon: const Icon(Icons.person_add_alt_1),
                          label: Text(studyCafeText(strings, 'sc_check_in')),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    studyCafeText(strings, 'sc_open_visits'),
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (_openVisits.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      child: Center(child: Text(studyCafeText(strings, 'sc_no_open_visits'))),
                    )
                  else
                    for (final visit in _openVisits)
                      AppCard(
                        margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: Text(
                                    visit.memberName ?? '#${visit.memberId}',
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: colors.infoSurface,
                                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                                  ),
                                  child: Text(visitElapsedLabel(visit.checkInAt, now)),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              '${studyCafeText(strings, 'sc_seat')}: ${visit.seatCode ?? studyCafeText(strings, 'sc_none')}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            Text(
                              '${studyCafeText(strings, 'sc_remaining_sub')}: ${membershipCountdownLabel(visit.memberSubscriptionEnd, now)}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: ElevatedButton(
                                onPressed: () => _checkOut(visit),
                                child: Text(studyCafeText(strings, 'sc_check_out')),
                              ),
                            ),
                          ],
                        ),
                      ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    studyCafeText(strings, 'sc_closed_visits'),
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  for (final visit in _recent.where((v) => !v.isOpen))
                    AppCard(
                      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  visit.memberName ?? '#${visit.memberId}',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w600),
                                ),
                                Text(
                                  '${visit.checkInAt.hour.toString().padLeft(2, '0')}:${visit.checkInAt.minute.toString().padLeft(2, '0')}'
                                  ' ← ${visit.checkOutAt != null ? '${visit.checkOutAt!.hour.toString().padLeft(2, '0')}:${visit.checkOutAt!.minute.toString().padLeft(2, '0')}' : '-'}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: <Widget>[
                              Text(
                                visit.amount.toStringAsFixed(2),
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              Text(
                                visit.billingType == 'daily'
                                    ? studyCafeText(strings, 'sc_daily_rate')
                                    : studyCafeText(strings, 'sc_hourly_rate'),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  if (_recent.where((v) => !v.isOpen).isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Center(child: Text(studyCafeText(strings, 'sc_no_data'))),
                    ),
                ],
              ),
            ),
    );
  }
}
