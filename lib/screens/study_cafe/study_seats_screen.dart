import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/repositories/study_cafe_repository.dart';
import '../../data/repositories/subscriber_repository.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/study_cafe_strings.dart';
import '../../models/models.dart';
import '../../models/study_cafe_models.dart';
import '../../state/branch_state.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_page.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/loading_state.dart';
import 'study_cafe_widgets.dart';

/// خريطة الكراسي/الطاولات: حالة كل كرسي، إسناد مشترك، وبدء زيارة.
class StudySeatsScreen extends StatefulWidget {
  const StudySeatsScreen({super.key});

  @override
  State<StudySeatsScreen> createState() => _StudySeatsScreenState();
}

class _StudySeatsScreenState extends State<StudySeatsScreen> {
  bool _loading = true;
  List<StudySeat> _seats = <StudySeat>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    final repo = context.read<StudyCafeRepository>();
    final branchId = context.read<BranchState>().currentBranchId;
    final seats = await repo.listSeats(branchId: branchId);
    if (!mounted) return;
    setState(() {
      _seats = seats;
      _loading = false;
    });
  }

  Future<void> _addSeat() async {
    final strings = context.s;
    final code = TextEditingController();
    final name = TextEditingController();
    String kind = 'seat';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(studyCafeText(strings, 'sc_add_seat')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              AppTextField(controller: code, label: studyCafeText(strings, 'sc_seat_code')),
              const SizedBox(height: AppSpacing.sm),
              AppTextField(controller: name, label: studyCafeText(strings, 'sc_seat_name')),
              const SizedBox(height: AppSpacing.sm),
              DropdownButtonFormField<String>(
                value: kind,
                items: <DropdownMenuItem<String>>[
                  DropdownMenuItem<String>(
                    value: 'seat',
                    child: Text(studyCafeText(strings, 'sc_kind_seat')),
                  ),
                  DropdownMenuItem<String>(
                    value: 'table',
                    child: Text(studyCafeText(strings, 'sc_kind_table')),
                  ),
                ],
                onChanged: (value) => setLocal(() => kind = value ?? 'seat'),
                decoration: InputDecoration(labelText: studyCafeText(strings, 'sc_seat_kind')),
              ),
            ],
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
      await repo.createSeat(
        code: code.text,
        name: name.text,
        kind: kind,
        branchId: branchId,
        sortOrder: _seats.length + 1,
      );
      if (mounted) showAppSnackBar(context, studyCafeText(context.s, 'sc_seat_added'), type: AppSnackType.success);
      _load();
    } catch (e) {
      if (mounted) showAppSnackBar(context, '$e', type: AppSnackType.error);
    }
  }

  Future<void> _assign(StudySeat seat) async {
    final member = await pickStudyMember(context);
    if (member == null || member.id == null || !mounted) return;
    try {
      final repo = context.read<StudyCafeRepository>();
      final branchId = context.read<BranchState>().currentBranchId;
      await repo.assignSeat(seatId: seat.id!, memberId: member.id!, branchId: branchId);
      if (mounted) showAppSnackBar(context, studyCafeText(context.s, 'sc_visit_created'), type: AppSnackType.success);
      _load();
    } catch (e) {
      if (mounted) showAppSnackBar(context, '$e', type: AppSnackType.error);
    }
  }

  Future<void> _checkoutSeat(StudySeat seat) async {
    if (seat.currentVisitId == null) return;
    final strings = context.s;
    try {
      final repo = context.read<StudyCafeRepository>();
      await repo.checkOut(visitId: seat.currentVisitId!);
      if (mounted) showAppSnackBar(context, studyCafeText(strings, 'sc_checked_out'), type: AppSnackType.success);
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
        await repo.checkOut(visitId: seat.currentVisitId!, markTabOnCredit: true);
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

  Future<void> _delete(StudySeat seat) async {
    final strings = context.s;
    final ok = await showConfirmDialog(
      context,
      title: studyCafeText(strings, 'sc_delete'),
      message: studyCafeText(strings, 'sc_confirm_delete_seat'),
      confirmLabel: studyCafeText(strings, 'sc_delete'),
      cancelLabel: studyCafeText(strings, 'sc_cancel'),
      danger: true,
    );
    if (ok != true || !mounted) return;
    await context.read<StudyCafeRepository>().deleteSeat(seat.id!);
    if (mounted) showAppSnackBar(context, studyCafeText(strings, 'sc_seat_deleted'), type: AppSnackType.success);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    return AppPage(
      title: studyCafeText(strings, 'sc_seats'),
      actions: <Widget>[
        IconButton(
          tooltip: studyCafeText(strings, 'sc_add_seat'),
          icon: const Icon(Icons.add),
          onPressed: _addSeat,
        ),
      ],
      body: _loading
          ? const LoadingState()
          : _seats.isEmpty
              ? AppContent(
                  child: EmptyState(
                    icon: Icons.event_seat_outlined,
                    title: studyCafeText(strings, 'sc_seats'),
                    message: studyCafeText(strings, 'sc_add_seat'),
                  ),
                )
              : AppContent(
                  child: GridView.builder(
                    itemCount: _seats.length,
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 240,
                      mainAxisSpacing: AppSpacing.md,
                      crossAxisSpacing: AppSpacing.md,
                      childAspectRatio: 0.95,
                    ),
                    itemBuilder: (context, index) {
                      final seat = _seats[index];
                      final occupied = seat.isOccupied;
                      return Container(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        decoration: BoxDecoration(
                          color: occupied ? colors.dangerSurface : colors.successSurface,
                          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                          border: Border.all(color: occupied ? colors.danger : colors.success),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Icon(
                                  seat.kind == 'table' ? Icons.table_restaurant_outlined : Icons.chair_outlined,
                                  color: occupied ? colors.danger : colors.success,
                                ),
                                const Spacer(),
                                IconButton(
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                  icon: const Icon(Icons.delete_outline, size: 18),
                                  onPressed: () => _delete(seat),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              seat.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            Text(
                              occupied
                                  ? '${studyCafeText(strings, 'sc_occupied')} • ${seat.currentMemberName ?? ''}'
                                  : studyCafeText(strings, 'sc_free'),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const Spacer(),
                            SizedBox(
                              width: double.infinity,
                              child: occupied
                                  ? OutlinedButton(
                                      onPressed: () => _checkoutSeat(seat),
                                      child: Text(studyCafeText(strings, 'sc_check_out')),
                                    )
                                  : ElevatedButton(
                                      onPressed: () => _assign(seat),
                                      child: Text(studyCafeText(strings, 'sc_assign_member')),
                                    ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}
