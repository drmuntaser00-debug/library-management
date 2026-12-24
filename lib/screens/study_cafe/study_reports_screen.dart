import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/repositories/study_cafe_repository.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/study_cafe_strings.dart';
import '../../models/study_cafe_models.dart';
import '../../state/branch_state.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_page.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/loading_state.dart';
import 'study_cafe_widgets.dart';

/// تقارير مكتبة المذاكرة: ساعات الذروة، متوسط مدة الجلوس، نسبة تحويل الزيارات
/// لليومي، أكثر أصناف البوفيه، التابات المفتوحة، والخروج بحساب غير مسدد.
class StudyReportsScreen extends StatefulWidget {
  const StudyReportsScreen({super.key});

  @override
  State<StudyReportsScreen> createState() => _StudyReportsScreenState();
}

class _StudyReportsScreenState extends State<StudyReportsScreen> {
  bool _loading = true;
  StudyStats _stats = const StudyStats();
  List<StudyTab> _openTabs = <StudyTab>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    final repo = context.read<StudyCafeRepository>();
    final branchId = context.read<BranchState>().currentBranchId;
    final stats = await repo.loadStats(branchId: branchId);
    final tabs = await repo.listOpenTabs(branchId: branchId);
    if (!mounted) return;
    setState(() {
      _stats = stats;
      _openTabs = tabs;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final conversionRate = _stats.totalVisits == 0
        ? 0.0
        : (_stats.convertedVisits / _stats.totalVisits) * 100;
    return AppPage(
      title: studyCafeText(strings, 'sc_reports_title'),
      actions: <Widget>[
        IconButton(
          tooltip: strings.t('refresh'),
          onPressed: _load,
          icon: const Icon(Icons.refresh),
        ),
      ],
      body: AppContent(
        child: _loading
            ? const LoadingState()
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  children: <Widget>[
                    GridView.count(
                      crossAxisCount: MediaQuery.of(context).size.width >= 700 ? 3 : 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: AppSpacing.md,
                      crossAxisSpacing: AppSpacing.md,
                      childAspectRatio: 1.6,
                      children: <Widget>[
                        StudyStatTile(
                          title: studyCafeText(strings, 'sc_visits_count'),
                          value: '${_stats.totalVisits}',
                          icon: Icons.timer_outlined,
                        ),
                        StudyStatTile(
                          title: studyCafeText(strings, 'sc_avg_stay'),
                          value:
                              '${_stats.averageStayMinutes.toStringAsFixed(0)} ${studyCafeText(strings, 'sc_minutes_short')}',
                          icon: Icons.hourglass_bottom_outlined,
                        ),
                        StudyStatTile(
                          title: studyCafeText(strings, 'sc_conversion_rate'),
                          value: '${conversionRate.toStringAsFixed(0)}%',
                          icon: Icons.trending_up_outlined,
                        ),
                        StudyStatTile(
                          title: studyCafeText(strings, 'sc_occupancy'),
                          value: '${_stats.occupancyRate.toStringAsFixed(0)}%',
                          icon: Icons.event_seat_outlined,
                        ),
                        StudyStatTile(
                          title: studyCafeText(strings, 'sc_open_tabs'),
                          value:
                              '${_stats.openTabsCount} • ${_stats.openTabsTotal.toStringAsFixed(0)}',
                          icon: Icons.receipt_long_outlined,
                        ),
                        StudyStatTile(
                          title: studyCafeText(strings, 'sc_unpaid_exits'),
                          value:
                              '${_stats.unpaidExitsCount} • ${_stats.unpaidExitsTotal.toStringAsFixed(0)}',
                          icon: Icons.warning_amber_outlined,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    _sectionTitle(context, studyCafeText(strings, 'sc_peak_hours')),
                    const SizedBox(height: AppSpacing.sm),
                    AppCard(
                      child: _stats.peakHours.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.all(AppSpacing.lg),
                              child: Center(
                                child: Text(studyCafeText(strings, 'sc_no_data')),
                              ),
                            )
                          : StudyPeakHoursChart(peakHours: _stats.peakHours),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    _sectionTitle(context, studyCafeText(strings, 'sc_top_items')),
                    const SizedBox(height: AppSpacing.sm),
                    AppCard(
                      child: _stats.topItems.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.all(AppSpacing.lg),
                              child: Center(
                                child: Text(studyCafeText(strings, 'sc_no_data')),
                              ),
                            )
                          : Column(
                              children: <Widget>[
                                for (final item in _stats.topItems)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 4),
                                    child: Row(
                                      children: <Widget>[
                                        Expanded(
                                          child: Text(
                                            item.key,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        Text(
                                          item.value.toStringAsFixed(0),
                                          style: const TextStyle(fontWeight: FontWeight.w700),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    _sectionTitle(context, studyCafeText(strings, 'sc_open_tabs')),
                    const SizedBox(height: AppSpacing.sm),
                    if (_openTabs.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: EmptyState(
                          icon: Icons.receipt_long_outlined,
                          title: studyCafeText(strings, 'sc_no_open_tab'),
                        ),
                      )
                    else
                      for (final tab in _openTabs)
                        AppCard(
                          margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                          child: Row(
                            children: <Widget>[
                              Icon(Icons.person_outline, color: colors.muted),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Text(
                                  tab.memberName ?? '#${tab.memberId}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text(
                                tab.total.toStringAsFixed(2),
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String text) {
    return Text(
      text,
      style: Theme.of(context)
          .textTheme
          .titleMedium
          ?.copyWith(fontWeight: FontWeight.w700),
    );
  }
}

/// ذسم بسيط لساعات الذروة: 24 عموداً بارتفاع نسبي لعدد الزيارات في كل ساعة.
class StudyPeakHoursChart extends StatelessWidget {
  const StudyPeakHoursChart({super.key, required this.peakHours});

  final Map<int, int> peakHours;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    var maxCount = 0;
    for (final value in peakHours.values) {
      if (value > maxCount) maxCount = value;
    }
    final safeMax = maxCount == 0 ? 1 : maxCount;
    return Column(
      children: <Widget>[
        SizedBox(
          height: 140,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              for (var hour = 0; hour < 24; hour++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: <Widget>[
                        Tooltip(
                          message: '$hour:00 • ${peakHours[hour] ?? 0}',
                          child: Container(
                            height: ((peakHours[hour] ?? 0) / safeMax) * 100 + 2,
                            decoration: BoxDecoration(
                              color: (peakHours[hour] ?? 0) > 0
                                  ? scheme.primary
                                  : colors.border,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          hour % 3 == 0 ? '$hour' : '',
                          style: TextStyle(fontSize: 9, color: colors.muted),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
