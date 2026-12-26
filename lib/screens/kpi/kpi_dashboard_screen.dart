import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/database/app_database.dart';
import '../../data/repositories/kpi_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../domain/kpi/kpi_catalog.dart';
import '../../l10n/kpi_strings.dart';
import '../../services/analytics/kpi_engine.dart';
import '../../services/security/permissions.dart';
import '../../state/app_settings_state.dart';
import '../../state/auth_state.dart';
import '../../state/branch_state.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_page.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/surface_card.dart';

/// مؤشرات الأداء لنوع النشاط: قيمة كل مؤشر هذا الشهر، المعدل الطبيعي،
/// تنبيه لما يطلع بره، واتجاه آخر 6 أشهر. المدير يعدّل المعدل لمحله.
class KpiDashboardScreen extends StatefulWidget {
  const KpiDashboardScreen({super.key});

  @override
  State<KpiDashboardScreen> createState() => _KpiDashboardScreenState();
}

class _KpiDashboardScreenState extends State<KpiDashboardScreen> {
  late DateTime _month;
  KpiHealth? _health;
  KpiRanges _ranges = KpiRanges.empty;
  bool _loading = true;
  bool _failed = false;

  KpiRepository get _repo => KpiRepository(context.read<AppDatabase>(), context.read<SettingsRepository>());

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month, 1);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final repo = _repo;
      final business = context.read<AppSettingsState>().business.id;
      final branchId = context.read<BranchState>().currentBranchId;
      final ranges = await repo.loadRanges();
      final periods = await repo.monthlyPeriods(reference: _month, months: 6, branchId: branchId);
      final health = evaluateKpis(businessType: business, periods: periods, ranges: ranges);
      if (!mounted) return;
      setState(() {
        _ranges = ranges;
        _health = health;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  bool get _isCurrentMonth {
    final now = DateTime.now();
    return _month.year == now.year && _month.month == now.month;
  }

  void _shift(int delta) {
    final next = DateTime(_month.year, _month.month + delta, 1);
    final now = DateTime.now();
    if (next.isAfter(DateTime(now.year, now.month, 1))) return;
    setState(() => _month = next);
    _load();
  }

  Future<void> _editRange(KpiResult result) async {
    final business = context.read<AppSettingsState>().business.id;
    final edited = await showModalBottomSheet<_RangeEdit>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _RangeSheet(result: result),
    );
    if (edited == null || !mounted) return;
    final repo = _repo;
    final next = _ranges.withRange(result.kpi.id, edited.reset ? null : edited.range);
    await repo.saveRanges(next);
    if (!mounted) return;
    showAppSnackBar(context, kt('kpi_saved'), type: AppSnackType.success);
    final health = _health;
    if (health == null) return _load();
    // إعادة التقييم بدون إعادة قراءة قاعدة البيانات.
    setState(() {
      _ranges = next;
      _health = KpiHealth(
        results: <KpiResult>[
          for (final r in health.results)
            KpiResult(
              kpi: r.kpi,
              value: r.value,
              range: next.rangeFor(r.kpi, business),
              status: next.rangeFor(r.kpi, business).check(r.value),
              isCustomRange: next.isCustom(r.kpi),
              history: r.history,
              detail: r.detail,
            ),
        ],
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthState>().currentUser;
    final canEdit = can(user, AppPermission.manageSettings);
    return AppPage(
      title: kt('kpi_screen_title'),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: <Widget>[
            _monthSwitcher(context),
            const SizedBox(height: AppSpacing.md),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(AppSpacing.xxl),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_failed || _health == null)
              _errorCard(context)
            else ...<Widget>[
              _healthCard(context, _health!),
              const SizedBox(height: AppSpacing.md),
              for (final result in _health!.results)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.md),
                  child: _KpiCard(
                    result: result,
                    onEdit: canEdit ? () => _editRange(result) : null,
                  ),
                ),
              Text(
                kt('kpi_note_reference'),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.of(context).muted),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _monthSwitcher(BuildContext context) {
    final label = '${Formatters.monthLabel(_month.month)} ${_month.year}';
    return SurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
      child: Row(
        children: <Widget>[
          IconButton(
            tooltip: kt('kpi_prev_month'),
            icon: const Icon(Icons.chevron_left),
            onPressed: () => _shift(-1),
          ),
          Expanded(
            child: Text(
              _isCurrentMonth ? '$label (${kt('kpi_partial_month')})' : label,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          IconButton(
            tooltip: kt('kpi_next_month'),
            icon: const Icon(Icons.chevron_right),
            onPressed: _isCurrentMonth ? null : () => _shift(1),
          ),
        ],
      ),
    );
  }

  Widget _errorCard(BuildContext context) {
    return SurfaceCard(
      child: Column(
        children: <Widget>[
          Text(kt('kpi_load_error')),
          const SizedBox(height: AppSpacing.sm),
          FilledButton(onPressed: _load, child: Text(kt('kpi_retry'))),
        ],
      ),
    );
  }

  Widget _healthCard(BuildContext context, KpiHealth health) {
    final colors = AppColors.of(context);
    final theme = Theme.of(context);
    final score = health.score;
    final total = health.judged.length;
    final Color tint;
    final String line;
    if (score == null) {
      tint = colors.muted;
      line = kt('kpi_health_none');
    } else {
      tint = health.outOfRange == 0 ? colors.success : (score >= 50 ? colors.warning : colors.danger);
      line = health.outOfRange == 0
          ? kt('kpi_health_all_good')
          : kt('kpi_health_score', <String, Object>{'in': health.inRange, 'total': total});
    }
    return SurfaceCard(
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 64,
            height: 64,
            child: Stack(
              alignment: Alignment.center,
              children: <Widget>[
                CircularProgressIndicator(
                  value: score == null ? 0 : score / 100,
                  strokeWidth: 6,
                  color: tint,
                  backgroundColor: colors.border,
                ),
                Text(
                  score == null ? '–' : '${score.round()}%',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(kt('kpi_health_title'), style: theme.textTheme.titleMedium),
                const SizedBox(height: AppSpacing.xs),
                Text(line, style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// تنسيق قيمة مؤشر حسب وحدته.
String formatKpiValue(KpiDefinition kpi, double value) {
  switch (kpi.unit) {
    case KpiUnit.percent:
      return '${Formatters.number(double.parse(value.toStringAsFixed(1)))}%';
    case KpiUnit.times:
      return kt('kpi_unit_times', <String, Object>{'v': Formatters.number(double.parse(value.toStringAsFixed(1)))});
    case KpiUnit.money:
      return Formatters.money(value);
    case KpiUnit.count:
      return Formatters.number(double.parse(value.toStringAsFixed(1)));
  }
}

String _bound(KpiDefinition kpi, double v) => formatKpiValue(kpi, v);

String formatKpiRange(KpiDefinition kpi, KpiRange range) {
  if (range.min != null && range.max != null) {
    return kt('kpi_range_between', <String, Object>{'min': _bound(kpi, range.min!), 'max': _bound(kpi, range.max!)});
  }
  if (range.min != null) return kt('kpi_range_min_only', <String, Object>{'min': _bound(kpi, range.min!)});
  return kt('kpi_range_max_only', <String, Object>{'max': _bound(kpi, range.max!)});
}

String _sourceLabel(KpiResult r) {
  if (r.isCustomRange) return kt('kpi_src_own');
  switch (r.range.source) {
    case KpiSource.egypt:
      return kt('kpi_src_egypt');
    case KpiSource.gulf:
      return kt('kpi_src_gulf');
    case KpiSource.us:
      return kt('kpi_src_us');
    case KpiSource.rule:
      return kt('kpi_src_rule');
    case KpiSource.own:
      return kt('kpi_src_own');
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({required this.result, this.onEdit});

  final KpiResult result;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    final kpi = result.kpi;
    final value = result.value;
    final (Color tint, String status) = switch (result.status) {
      KpiStatus.inRange => (colors.success, kt('kpi_status_in')),
      KpiStatus.belowMin => (colors.danger, kt('kpi_status_low')),
      KpiStatus.aboveMax => (colors.danger, kt('kpi_status_high')),
      KpiStatus.noRange => (colors.info, kt('kpi_status_norange')),
      KpiStatus.noData => (colors.muted, kt('kpi_status_nodata')),
    };
    final meaning = switch (result.status) {
      KpiStatus.belowMin => kt(kpi.lowKey),
      KpiStatus.aboveMax => kt(kpi.highKey),
      _ => null,
    };
    return SurfaceCard(
      borderColor: result.isOut ? colors.danger : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Text(kt(kpi.titleKey), style: theme.textTheme.titleSmall),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 2),
                decoration: BoxDecoration(
                  color: tint.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                ),
                child: Text(status, style: theme.textTheme.labelSmall?.copyWith(color: tint)),
              ),
              if (onEdit != null)
                IconButton(
                  tooltip: kt('kpi_edit_range'),
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.tune, size: 20),
                  onPressed: onEdit,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Expanded(
                child: Text(
                  value == null ? '–' : formatKpiValue(kpi, value),
                  style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700, color: result.isOut ? colors.danger : null),
                ),
              ),
              if (result.history.where((v) => v != null).length >= 2)
                SizedBox(
                  width: 110,
                  height: 36,
                  child: Tooltip(
                    message: kt('kpi_trend'),
                    child: CustomPaint(
                      painter: _SparklinePainter(
                        values: result.history,
                        color: theme.colorScheme.primary,
                        band: result.range,
                        bandColor: colors.successSurface,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            result.range.isSet
                ? '${kt('kpi_range', <String, Object>{'range': formatKpiRange(kpi, result.range)})} · ${_sourceLabel(result)}'
                : kt('kpi_range_none'),
            style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
          ),
          if (kpi.id == 'break_even_cover' && result.detail != null) ...<Widget>[
            const SizedBox(height: AppSpacing.xs),
            Text(
              kt('kpi_break_even_amount', <String, Object>{'amount': Formatters.money(result.detail!)}),
              style: theme.textTheme.bodySmall,
            ),
          ],
          if (meaning != null) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Text(meaning, style: theme.textTheme.bodyMedium?.copyWith(color: colors.danger)),
          ],
          Theme(
            data: theme.copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: EdgeInsets.zero,
              dense: true,
              title: Text(kt('kpi_formula_label'), style: theme.textTheme.labelMedium),
              children: <Widget>[
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(kt(kpi.formulaKey), style: theme.textTheme.bodySmall),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  _SparklinePainter({required this.values, required this.color, required this.band, required this.bandColor});

  final List<double?> values;
  final Color color;
  final KpiRange band;
  final Color bandColor;

  @override
  void paint(Canvas canvas, Size size) {
    final present = values.whereType<double>().toList();
    if (present.length < 2) return;
    var lo = present.reduce((a, b) => a < b ? a : b);
    var hi = present.reduce((a, b) => a > b ? a : b);
    if (band.min != null) lo = lo < band.min! ? lo : band.min!;
    if (band.max != null) hi = hi > band.max! ? hi : band.max!;
    if (hi - lo < 1e-9) {
      hi += 1;
      lo -= 1;
    }
    double y(double v) => size.height - (v - lo) / (hi - lo) * size.height;
    final dx = values.length > 1 ? size.width / (values.length - 1) : size.width;
    if (band.isSet) {
      final top = y(band.max ?? hi);
      final bottom = y(band.min ?? lo);
      canvas.drawRect(Rect.fromLTRB(0, top, size.width, bottom), Paint()..color = bandColor);
    }
    final path = Path();
    var started = false;
    for (var i = 0; i < values.length; i++) {
      final v = values[i];
      if (v == null) continue;
      final p = Offset(i * dx, y(v));
      if (!started) {
        path.moveTo(p.dx, p.dy);
        started = true;
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
    final last = values.last;
    if (last != null) {
      canvas.drawCircle(Offset((values.length - 1) * dx, y(last)), 3, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter old) => old.values != values || old.band != band;
}

class _RangeEdit {
  const _RangeEdit({this.range, this.reset = false});
  final KpiRange? range;
  final bool reset;
}

class _RangeSheet extends StatefulWidget {
  const _RangeSheet({required this.result});

  final KpiResult result;

  @override
  State<_RangeSheet> createState() => _RangeSheetState();
}

class _RangeSheetState extends State<_RangeSheet> {
  late final TextEditingController _min;
  late final TextEditingController _max;
  String? _error;

  String _text(double? v) => v == null ? '' : (v == v.roundToDouble() ? v.toInt().toString() : v.toString());

  @override
  void initState() {
    super.initState();
    _min = TextEditingController(text: _text(widget.result.range.min));
    _max = TextEditingController(text: _text(widget.result.range.max));
  }

  @override
  void dispose() {
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  double? _parse(String raw) {
    final cleaned = raw.trim().replaceAll(',', '.').replaceAll('%', '');
    if (cleaned.isEmpty) return null;
    return double.tryParse(cleaned);
  }

  void _save() {
    final min = _parse(_min.text);
    final max = _parse(_max.text);
    if (min != null && max != null && min >= max) {
      setState(() => _error = kt('kpi_edit_invalid'));
      return;
    }
    Navigator.of(context).pop(_RangeEdit(range: KpiRange(min: min, max: max)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.lg,
        right: AppSpacing.lg,
        top: AppSpacing.lg,
        bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(kt('kpi_edit_range'), style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.xs),
          Text(kt(widget.result.kpi.titleKey), style: theme.textTheme.bodyMedium),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: _min,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                  decoration: InputDecoration(labelText: kt('kpi_edit_min')),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: TextField(
                  controller: _max,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                  decoration: InputDecoration(labelText: kt('kpi_edit_max')),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(kt('kpi_edit_hint'), style: theme.textTheme.bodySmall),
          if (_error != null) ...<Widget>[
            const SizedBox(height: AppSpacing.xs),
            Text(_error!, style: theme.textTheme.bodySmall?.copyWith(color: AppColors.of(context).danger)),
          ],
          const SizedBox(height: AppSpacing.md),
          FilledButton(onPressed: _save, child: Text(kt('kpi_edit_save'))),
          if (widget.result.isCustomRange)
            TextButton(
              onPressed: () => Navigator.of(context).pop(const _RangeEdit(reset: true)),
              child: Text(kt('kpi_edit_reset')),
            ),
        ],
      ),
    );
  }
}
