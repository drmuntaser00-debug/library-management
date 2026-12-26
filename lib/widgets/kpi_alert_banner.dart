import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/database/app_database.dart';
import '../data/repositories/kpi_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../l10n/kpi_strings.dart';
import '../screens/kpi/kpi_dashboard_screen.dart';
import '../services/analytics/kpi_engine.dart';
import '../state/app_settings_state.dart';
import '../state/branch_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// شريط تنبيه أعلى الشاشة لما مؤشر أداء أو أكثر يطلع بره المعدل الطبيعي هذا الشهر.
/// بيظهر لمن يحق له رؤية المؤشرات فقط، ويمكن إخفاؤه حتى فتح التطبيق مرة أخرى.
class KpiAlertBanner extends StatefulWidget {
  const KpiAlertBanner({super.key, required this.enabled});

  final bool enabled;

  @override
  State<KpiAlertBanner> createState() => _KpiAlertBannerState();
}

class _KpiAlertBannerState extends State<KpiAlertBanner> {
  static bool _dismissedThisSession = false;
  int _outOfRange = 0;

  @override
  void initState() {
    super.initState();
    if (widget.enabled && !_dismissedThisSession) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    }
  }

  Future<void> _load() async {
    if (!mounted) return;
    try {
      final repo = KpiRepository(context.read<AppDatabase>(), context.read<SettingsRepository>());
      final business = context.read<AppSettingsState>().business.id;
      final branchId = context.read<BranchState>().currentBranchId;
      final now = DateTime.now();
      final ranges = await repo.loadRanges();
      final periods = await repo.monthlyPeriods(reference: DateTime(now.year, now.month, 1), months: 1, branchId: branchId);
      final health = evaluateKpis(businessType: business, periods: periods, ranges: ranges);
      if (!mounted) return;
      setState(() => _outOfRange = health.outOfRange);
    } catch (_) {
      // التنبيه اختياري: لو الحساب فشل ما نعرضش حاجة.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || _dismissedThisSession || _outOfRange == 0) return const SizedBox.shrink();
    final colors = AppColors.of(context);
    final text = _outOfRange == 1
        ? kt('kpi_dashboard_banner_one')
        : kt('kpi_dashboard_banner', <String, Object>{'n': _outOfRange});
    return Container(
      width: double.infinity,
      color: colors.dangerSurface,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      child: Row(
        children: <Widget>[
          Icon(Icons.monitor_heart_outlined, size: 20, color: colors.danger),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: Text(text, style: TextStyle(color: colors.danger, fontSize: 12.5))),
          TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const KpiDashboardScreen()),
            ),
            child: Text(kt('kpi_open')),
          ),
          IconButton(
            icon: Icon(Icons.close, size: 18, color: colors.danger),
            onPressed: () => setState(() => _dismissedThisSession = true),
          ),
        ],
      ),
    );
  }
}
