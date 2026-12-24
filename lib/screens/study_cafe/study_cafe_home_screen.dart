import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/repositories/study_cafe_repository.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/study_cafe_strings.dart';
import '../../models/study_cafe_models.dart';
import '../../state/branch_state.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_page.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/primary_button.dart';
import 'study_ai_settings_screen.dart';
import 'study_cameras_screen.dart';
import 'study_kiosk_screen.dart';
import 'study_monitor_screen.dart';
import 'study_reports_screen.dart';
import 'study_seats_screen.dart';
import 'study_visits_screen.dart';
import 'study_cafe_widgets.dart';

/// الشاشة الرئيسية لمكتبة المذاكرة / كافيه الدراسة: ملخص سريع + مداخل كل الوحدات.
class StudyCafeHomeScreen extends StatefulWidget {
  const StudyCafeHomeScreen({super.key});

  @override
  State<StudyCafeHomeScreen> createState() => _StudyCafeHomeScreenState();
}

class _StudyCafeHomeScreenState extends State<StudyCafeHomeScreen> {
  StudyStats? _stats;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = context.read<StudyCafeRepository>();
    final branchId = context.read<BranchState>().currentBranchId;
    final stats = await repo.loadStats(branchId: branchId);
    if (!mounted) return;
    setState(() {
      _stats = stats;
      _loading = false;
    });
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => screen),
    );
    if (mounted) _load();
  }

  Future<void> _openRates() async {
    final repo = context.read<StudyCafeRepository>();
    final rates = await repo.loadRates();
    final hourly = TextEditingController(text: rates.hourlyRate.toStringAsFixed(0));
    final daily = TextEditingController(text: rates.dailyRate.toStringAsFixed(0));
    final monthly = TextEditingController(text: rates.monthlyRate.toStringAsFixed(0));
    final threshold = TextEditingController(text: rates.dailyThresholdMinutes.toString());
    if (!mounted) return;
    final strings = context.s;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(studyCafeText(strings, 'sc_rates_title')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              AppTextField(controller: hourly, label: studyCafeText(strings, 'sc_hourly_rate'), keyboardType: TextInputType.number),
              const SizedBox(height: AppSpacing.sm),
              AppTextField(controller: daily, label: studyCafeText(strings, 'sc_daily_rate'), keyboardType: TextInputType.number),
              const SizedBox(height: AppSpacing.sm),
              AppTextField(controller: monthly, label: studyCafeText(strings, 'sc_monthly_rate'), keyboardType: TextInputType.number),
              const SizedBox(height: AppSpacing.sm),
              AppTextField(controller: threshold, label: studyCafeText(strings, 'sc_threshold_minutes'), keyboardType: TextInputType.number),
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
    );
    if (saved == true) {
      await repo.saveRates(StudyRates(
        hourlyRate: double.tryParse(hourly.text) ?? rates.hourlyRate,
        dailyRate: double.tryParse(daily.text) ?? rates.dailyRate,
        monthlyRate: double.tryParse(monthly.text) ?? rates.monthlyRate,
        dailyThresholdMinutes: int.tryParse(threshold.text) ?? rates.dailyThresholdMinutes,
      ));
      if (mounted) showAppSnackBar(context, studyCafeText(context.s, 'sc_rates_saved'), type: AppSnackType.success);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = Theme.of(context).colorScheme;
    return AppPage(
      title: studyCafeText(strings, 'sc_title'),
      body: AppContent(
        child: ListView(
          children: <Widget>[
            Text(
              studyCafeText(strings, 'sc_subtitle'),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.lg),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(AppSpacing.xl),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...<Widget>[
              GridView.count(
                crossAxisCount: MediaQuery.of(context).size.width >= 700 ? 4 : 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: AppSpacing.md,
                crossAxisSpacing: AppSpacing.md,
                childAspectRatio: 1.6,
                children: <Widget>[
                  StudyStatTile(
                    title: studyCafeText(strings, 'sc_open_visits'),
                    value: '${_stats?.openVisitsCount ?? 0}',
                    icon: Icons.timer_outlined,
                  ),
                  StudyStatTile(
                    title: studyCafeText(strings, 'sc_open_tabs'),
                    value: '${_stats?.openTabsCount ?? 0} • ${(_stats?.openTabsTotal ?? 0).toStringAsFixed(0)}',
                    icon: Icons.receipt_long_outlined,
                  ),
                  StudyStatTile(
                    title: studyCafeText(strings, 'sc_occupancy'),
                    value: '${(_stats?.occupancyRate ?? 0).toStringAsFixed(0)}%',
                    icon: Icons.event_seat_outlined,
                  ),
                  StudyStatTile(
                    title: studyCafeText(strings, 'sc_unpaid_exits'),
                    value: '${_stats?.unpaidExitsCount ?? 0}',
                    icon: Icons.warning_amber_outlined,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              _entry(context, Icons.event_seat_outlined, 'sc_seats', const StudySeatsScreen(), colors),
              _entry(context, Icons.timer_outlined, 'sc_visits', const StudyVisitsScreen(), colors),
              _entry(context, Icons.point_of_sale_outlined, 'sc_monitor', const StudyMonitorScreen(), colors),
              _entry(context, Icons.qr_code_2_outlined, 'sc_kiosk', const StudyKioskScreen(), colors),
              _entry(context, Icons.videocam_outlined, 'sc_cameras', const StudyCamerasScreen(), colors),
              _entry(context, Icons.psychology_outlined, 'sc_ai', const StudyAiSettingsScreen(), colors),
              _entry(context, Icons.insert_chart_outlined, 'sc_reports', const StudyReportsScreen(), colors),
              const SizedBox(height: AppSpacing.md),
              AppPrimaryButton(
                label: studyCafeText(strings, 'sc_rates_title'),
                icon: Icons.tune,
                expanded: true,
                onPressed: _openRates,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _entry(BuildContext context, IconData icon, String key, Widget screen, ColorScheme colors) {
    final strings = context.s;
    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      onTap: () => _open(screen),
      child: Row(
        children: <Widget>[
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            ),
            child: Icon(icon, color: colors.primary),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              studyCafeText(strings, key),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          const Icon(Icons.chevron_right),
        ],
      ),
    );
  }
}
