import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/database/app_database.dart';
import '../../data/repositories/product_repository.dart';
import '../../data/repositories/stocktake_repository.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/extras_v5_strings.dart';
import '../../models/stocktake.dart';
import '../../state/branch_state.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_page.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/loading_state.dart';
import '../../widgets/section_header.dart';
import '../../widgets/status_badge.dart';
import 'stocktake_detail_screen.dart';

/// قائمة عمليات الجرد بالباركود.
class StocktakeScreen extends StatefulWidget {
  const StocktakeScreen({super.key});

  @override
  State<StocktakeScreen> createState() => _StocktakeScreenState();
}

class _StocktakeScreenState extends State<StocktakeScreen> {
  late final StocktakeRepository _repo;
  List<Stocktake> _items = <Stocktake>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _repo = StocktakeRepository(
      context.read<AppDatabase>(),
      ProductRepository(context.read<AppDatabase>()),
    );
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final branchId = context.read<BranchState>().currentBranchId;
      final list = await _repo.list(branchId: branchId);
      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _create() async {
    final strings = context.s;
    final controller = TextEditingController(
      text: '${v5Text(strings, 'x5_stocktake_title')} ${Formatters.date(DateTime.now())}',
    );
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(v5Text(strings, 'x5_new_stocktake')),
        content: SizedBox(
          width: 380,
          child: AppTextField(
            controller: controller,
            label: v5Text(strings, 'x5_stocktake_name'),
            icon: Icons.fact_check_outlined,
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(strings.t('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            child: Text(strings.t('save')),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty || !mounted) return;
    try {
      final branchId = context.read<BranchState>().currentBranchId;
      final created = await _repo.create(name: name, branchId: branchId);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => StocktakeDetailScreen(stocktake: created)),
      );
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    return AppPage(
      title: v5Text(strings, 'x5_stocktake_title'),
      body: _loading
          ? const LoadingState()
          : ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: <Widget>[
                SectionHeader(
                  title: v5Text(strings, 'x5_stocktake_title'),
                  icon: Icons.qr_code_scanner,
                  actionLabel: v5Text(strings, 'x5_new_stocktake'),
                  onAction: _create,
                ),
                const SizedBox(height: AppSpacing.sm),
                if (_items.isEmpty)
                  EmptyState(
                    icon: Icons.qr_code_scanner,
                    title: v5Text(strings, 'x5_no_stocktakes'),
                    actionLabel: v5Text(strings, 'x5_new_stocktake'),
                    onAction: _create,
                  )
                else
                  for (final take in _items)
                    AppCard(
                      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                      onTap: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => StocktakeDetailScreen(stocktake: take),
                          ),
                        );
                        await _load();
                      },
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(take.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                                const SizedBox(height: 2),
                                Text(
                                  Formatters.dateTime(take.createdAt),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          StatusBadge(
                            label: v5Text(
                              strings,
                              take.status == 'open'
                                  ? 'x5_stocktake_open'
                                  : take.status == 'completed'
                                      ? 'x5_stocktake_completed'
                                      : 'x5_stocktake_cancelled',
                            ),
                            color: take.status == 'open'
                                ? colors.warning
                                : take.status == 'completed'
                                    ? colors.success
                                    : colors.muted,
                          ),
                        ],
                      ),
                    ),
              ],
            ),
    );
  }
}
