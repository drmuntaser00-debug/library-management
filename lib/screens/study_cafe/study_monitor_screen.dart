import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/repositories/product_repository.dart';
import '../../data/repositories/study_cafe_repository.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/study_cafe_strings.dart';
import '../../models/models.dart';
import '../../models/study_cafe_models.dart';
import '../../state/branch_state.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_page.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/app_text_field.dart';
import 'study_cafe_widgets.dart';

/// جهاز المراقبة/الكاشير: اختيار مشترك عبر QR أو الاسم، إضافة أصناف البوفيه
/// على تابـه الجاري، الرصيد الجاري، وتسوية الحساب (نقدي/تحويل/آجل).
class StudyMonitorScreen extends StatefulWidget {
  const StudyMonitorScreen({super.key});

  @override
  State<StudyMonitorScreen> createState() => _StudyMonitorScreenState();
}

class _StudyMonitorScreenState extends State<StudyMonitorScreen> {
  Subscriber? _member;
  StudyTab? _tab;
  List<StudyTabItem> _items = <StudyTabItem>[];
  bool _busy = false;

  Future<void> _selectMemberByScan() async {
    final strings = context.s;
    final raw = await scanStudyCode(context);
    if (raw == null || !mounted) return;
    final member = await resolveMemberByScan(context, raw, branchId: context.read<BranchState>().currentBranchId);
    if (!mounted) return;
    if (member == null || member.id == null) {
      showAppSnackBar(context, studyCafeText(strings, 'sc_no_members'), type: AppSnackType.error);
      return;
    }
    await _setMember(member);
  }

  Future<void> _selectMemberByName() async {
    final member = await pickStudyMember(context, branchId: context.read<BranchState>().currentBranchId);
    if (member == null || member.id == null || !mounted) return;
    await _setMember(member);
  }

  Future<void> _setMember(Subscriber member) async {
    final repo = context.read<StudyCafeRepository>();
    final tab = await repo.getOpenTab(member.id!);
    final items = tab?.id == null ? <StudyTabItem>[] : await repo.tabItems(tab!.id!);
    if (!mounted) return;
    setState(() {
      _member = member;
      _tab = tab;
      _items = items;
    });
    if (tab != null && tab.total > 0 && mounted) {
      final strings = context.s;
      showAppSnackBar(
        context,
        studyCafeFormat(strings, 'sc_exit_alert_body', <String, Object>{
          'name': member.name,
          'amount': tab.total.toStringAsFixed(2),
        }),
        type: AppSnackType.warning,
      );
    }
  }

  Future<void> _refreshTab() async {
    if (_member?.id == null) return;
    final repo = context.read<StudyCafeRepository>();
    final tab = await repo.getOpenTab(_member!.id!);
    final items = tab?.id == null ? <StudyTabItem>[] : await repo.tabItems(tab!.id!);
    if (!mounted) return;
    setState(() {
      _tab = tab;
      _items = items;
    });
  }

  Future<void> _addItemByScan() async {
    if (_member?.id == null) {
      showAppSnackBar(context, studyCafeText(context.s, 'sc_select_member'), type: AppSnackType.warning);
      return;
    }
    final raw = await scanStudyCode(context);
    if (raw == null || !mounted) return;
    final productRepo = context.read<ProductRepository>();
    final branchId = context.read<BranchState>().currentBranchId;
    final product = await productRepo.findByBarcode(raw, branchId: branchId);
    if (!mounted) return;
    if (product == null) {
      final matches = await productRepo.list(search: raw, branchId: branchId);
      if (!mounted) return;
      if (matches.isNotEmpty) {
        await _addProduct(matches.first);
        return;
      }
      showAppSnackBar(context, '${studyCafeText(context.s, 'sc_product')}: $raw', type: AppSnackType.error);
      return;
    }
    await _addProduct(product);
  }

  Future<void> _addItemByPicker() async {
    if (_member?.id == null) {
      showAppSnackBar(context, studyCafeText(context.s, 'sc_select_member'), type: AppSnackType.warning);
      return;
    }
    final product = await showModalBottomSheet<Product>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => const _ProductPickerSheet(),
    );
    if (product == null || !mounted) return;
    await _addProduct(product);
  }

  Future<void> _addProduct(Product product) async {
    final strings = context.s;
    final qty = TextEditingController(text: '1');
    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(product.name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text('${studyCafeText(strings, 'sc_price')}: ${product.sellPrice.toStringAsFixed(2)}'),
            const SizedBox(height: AppSpacing.sm),
            AppTextField(
              controller: qty,
              label: studyCafeText(strings, 'sc_quantity'),
              keyboardType: TextInputType.number,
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
            child: Text(studyCafeText(strings, 'sc_add_item')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final quantity = double.tryParse(qty.text) ?? 1;
    try {
      final repo = context.read<StudyCafeRepository>();
      final branchId = context.read<BranchState>().currentBranchId;
      await repo.addTabItem(
        memberId: _member!.id!,
        productId: product.id,
        productName: product.name,
        barcode: product.barcode,
        unitPrice: product.sellPrice,
        quantity: quantity <= 0 ? 1 : quantity,
        branchId: branchId,
      );
      await _refreshTab();
    } catch (e) {
      if (mounted) showAppSnackBar(context, '$e', type: AppSnackType.error);
    }
  }

  Future<void> _removeItem(StudyTabItem item) async {
    if (item.id == null) return;
    await context.read<StudyCafeRepository>().removeTabItem(item.id!);
    await _refreshTab();
  }

  Future<void> _settle(String method) async {
    if (_tab?.id == null || _busy) return;
    final strings = context.s;
    setState(() => _busy = true);
    try {
      await context.read<StudyCafeRepository>().settleTab(
            tabId: _tab!.id!,
            paymentMethod: method,
            branchId: context.read<BranchState>().currentBranchId,
          );
      if (!mounted) return;
      showAppSnackBar(context, studyCafeText(strings, 'sc_tab_settled'), type: AppSnackType.success);
      await _refreshTab();
    } catch (e) {
      if (mounted) showAppSnackBar(context, '$e', type: AppSnackType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final total = _tab?.total ?? 0;
    return AppPage(
      title: studyCafeText(strings, 'sc_monitor_title'),
      body: AppContent(
        child: ListView(
          children: <Widget>[
            Text(studyCafeText(strings, 'sc_monitor_hint'), style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: <Widget>[
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _selectMemberByScan,
                    icon: const Icon(Icons.qr_code_scanner),
                    label: Text(studyCafeText(strings, 'sc_scan_qr')),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _selectMemberByName,
                    icon: const Icon(Icons.person_search_outlined),
                    label: Text(studyCafeText(strings, 'sc_select_member')),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            if (_member == null)
              Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Center(child: Text(studyCafeText(strings, 'sc_select_member'))),
              )
            else ...<Widget>[
              AppCard(
                child: Row(
                  children: <Widget>[
                    const Icon(Icons.person_outline),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(_member!.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                          Text(_member!.phone ?? '', style: Theme.of(context).textTheme.bodySmall),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        Text(
                          studyCafeText(strings, 'sc_running_balance'),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        Text(
                          total.toStringAsFixed(2),
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 18,
                            color: total > 0 ? colors.danger : colors.success,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: <Widget>[
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _addItemByScan,
                      icon: const Icon(Icons.qr_code_scanner),
                      label: Text(studyCafeText(strings, 'sc_scan_product')),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _addItemByPicker,
                      icon: const Icon(Icons.add),
                      label: Text(studyCafeText(strings, 'sc_add_item')),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                '${studyCafeText(strings, 'sc_tab_total')}: ${total.toStringAsFixed(2)}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: AppSpacing.sm),
              if (_items.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Center(child: Text(studyCafeText(strings, 'sc_no_items'))),
                )
              else
                for (final item in _items)
                  AppCard(
                    margin: const EdgeInsets.only(bottom: AppSpacing.xs),
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            '${item.productName} × ${item.quantity.toStringAsFixed(item.quantity == item.quantity.roundToDouble() ? 0 : 1)}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Text(item.total.toStringAsFixed(2)),
                        IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () => _removeItem(item),
                        ),
                      ],
                    ),
                  ),
              const SizedBox(height: AppSpacing.md),
              if (total > 0)
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _busy ? null : () => _settle('cash'),
                        child: Text(studyCafeText(strings, 'sc_cash')),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _busy ? null : () => _settle('transfer'),
                        child: Text(studyCafeText(strings, 'sc_transfer')),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _busy ? null : () => _settle('credit'),
                        child: Text(studyCafeText(strings, 'sc_credit')),
                      ),
                    ),
                  ],
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ProductPickerSheet extends StatefulWidget {
  const _ProductPickerSheet();

  @override
  State<_ProductPickerSheet> createState() => _ProductPickerSheetState();
}

class _ProductPickerSheetState extends State<_ProductPickerSheet> {
  final TextEditingController _search = TextEditingController();
  List<Product> _products = <Product>[];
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
    final branchId = context.read<BranchState>().currentBranchId;
    final list = await context.read<ProductRepository>().list(
          search: _search.text,
          branchId: branchId,
        );
    if (!mounted) return;
    setState(() {
      _products = list;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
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
                    studyCafeText(context.s, 'sc_add_item'),
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                  ),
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
                hintText: context.s.t('search'),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Flexible(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : ListView.builder(
                      shrinkWrap: true,
                      itemCount: _products.length,
                      itemBuilder: (context, index) {
                        final product = _products[index];
                        return ListTile(
                          title: Text(product.name),
                          subtitle: Text(product.category ?? ''),
                          trailing: Text(product.sellPrice.toStringAsFixed(2)),
                          onTap: () => Navigator.of(context).pop(product),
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
