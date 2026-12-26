import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/repositories/clinic_repository.dart';
import '../../l10n/clinic_strings.dart';
import '../../models/clinic.dart';
import '../../state/app_events.dart';
import '../../state/branch_state.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_page.dart';
import 'clinic_screen.dart';

/// شاشة الانتظار: أرقام الدور بس لكل محطة (اللي اتنادى عليه والتالي)،
/// من غير أسماء ولا أي تفاصيل طبية.
class ClinicDisplayScreen extends StatefulWidget {
  const ClinicDisplayScreen({super.key});

  @override
  State<ClinicDisplayScreen> createState() => _ClinicDisplayScreenState();
}

class _ClinicDisplayScreenState extends State<ClinicDisplayScreen> {
  Map<String, List<ClinicVisit>> _byStation = const <String, List<ClinicVisit>>{};
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    AppEvents.instance.addListener(_load);
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _load());
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    AppEvents.instance.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    final repo = clinicRepoOf(context);
    final all = await repo.openVisits(branchId: context.read<BranchState>().currentBranchId);
    final rule = await repo.queueRule();
    if (!mounted) return;
    setState(() {
      _byStation = <String, List<ClinicVisit>>{
        for (final s in ClinicStation.queues)
          s: ClinicRepository.sortQueue(all.where((v) => v.station == s).toList(), station: s, rule: rule),
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    return AppPage(
      title: clt('cl_display_title'),
      body: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(clt('cl_display_hint'), style: theme.textTheme.bodySmall),
            const SizedBox(height: AppSpacing.md),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (final s in ClinicStation.queues)
                    Expanded(
                      child: Card(
                        margin: const EdgeInsets.all(AppSpacing.sm),
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Column(
                            children: <Widget>[
                              Text(clt('cl_tab_$s'), style: theme.textTheme.titleLarge),
                              const Divider(),
                              Text(clt('cl_display_now'), style: theme.textTheme.labelLarge),
                              Wrap(
                                spacing: AppSpacing.md,
                                alignment: WrapAlignment.center,
                                children: <Widget>[
                                  for (final v in (_byStation[s] ?? const <ClinicVisit>[]).where((v) => v.isCalled))
                                    Text('${v.ticket}', style: theme.textTheme.displayMedium?.copyWith(color: colors.success, fontWeight: FontWeight.bold)),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.md),
                              Text(clt('cl_display_next'), style: theme.textTheme.labelLarge),
                              Wrap(
                                spacing: AppSpacing.sm,
                                alignment: WrapAlignment.center,
                                children: <Widget>[
                                  for (final v in (_byStation[s] ?? const <ClinicVisit>[]).where((v) => !v.isCalled).take(8))
                                    Text('${v.ticket}', style: theme.textTheme.headlineSmall),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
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
