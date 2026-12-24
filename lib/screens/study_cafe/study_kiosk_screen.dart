import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/repositories/product_repository.dart';
import '../../data/repositories/study_cafe_repository.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/study_cafe_strings.dart';
import '../../models/models.dart';
import '../../models/study_cafe_models.dart';
import '../../state/branch_state.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_page.dart';
import '../../widgets/app_snackbar.dart';
import 'study_cafe_widgets.dart';

/// كيوسك الخدمة الذاتية: المشترك يمسح كود عضويته ثم يمسح باركود الصنف
/// ليُضاف تلقائياً على تابـه الجاري (بدون تدخل موظف).
class StudyKioskScreen extends StatefulWidget {
  const StudyKioskScreen({super.key});

  @override
  State<StudyKioskScreen> createState() => _StudyKioskScreenState();
}

class _StudyKioskScreenState extends State<StudyKioskScreen> {
  Subscriber? _member;
  StudyTab? _tab;
  bool _busy = false;

  Future<void> _scanMember() async {
    final strings = context.s;
    final raw = await scanStudyCode(context);
    if (raw == null || !mounted) return;
    final member = await resolveMemberFomScan(context, raw, branchId: context.read<BranchState>().currentBranchId);
    if (!mounted) return;
    if (member == null || member.id == null) {
      showAppSnackBar(context, studyCafeText(strings, 'sc_no_members'), type: AppSnackType.error);
      return;
    }
    final tab = await context.read<StudyCafeRepository>().getOpenTab(member.id!);
    if (!mounted) return;
    setState(() {
      _member = member;
      _tab = tab;
    });
  }

  Future<void> _scanItem() async {
    if (_member?.id == null) {
      showAppSnackBar(context, studyCafeText(context.s, 'sc_kiosk_scan_member'), type: AppSnackType.warning);
      return;
    }
    final raw = await scanStudyCode(context);
    if (raw == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final branchId = context.read<BranchState>().currentBranchId;
      final productRepo = context.read<ProductRepository>();
      Product? product = await productRepo.findByBarcode(raw, branchId: branchId);
      if (product == null) {
        final matches = await productRepo.list(search: raw, branchId: branchId);
        if (matches.isNotEmpty) product = matches.first;
      }
      if (product == null) {
        if (mounted) showAppSnackBar(context, '${studyCafeText(context.s, 'sc_product')}: $raw', type: AppSnackType.error);
        return;
      }
      final repo = context.read<StudyCafeRepository>();
      await repo.addTabItem(
        memberId: _member!.id!,
        productId: product.id,
        productName: product.name,
        barcode: product.barcode,
        unitPrice: product.sellPrice,
        branchId: branchId,
      );
      final tab = await repo.getOpenTab(_member!.id!);
      if (!mounted) return;
      setState(() => _tab = tab);
      showAppSnackBar(context, studyCafeText(context.s, 'sc_kiosk_done'), type: AppSnackType.success);
    } catch (e) {
      if (mounted) showAppSnackBar(context, '$e', type: AppSnackType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = Theme.of(context).colorScheme;
    final total = _tab?.total ?? 0;
    return AppPage(
      title: studyCafeText(strings, 'sc_kiosk_title'),
      body: AppContent(
        child: ListView(
          children: <Widget>[
            Text(studyCafeText(strings, 'sc_kiosk_hint'), style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: AppSpacing.lg),
            AppCard(
              child: Column(
                children: <Widget>[
                  Icon(Icons.qr_code_2_outlined, size: 56, color: colors.primary),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    _member == null
                        ? studyCafeText(strings, 'sc_kiosk_scan_member')
                        : _member!.name,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
                  ),
                  if (_member != null)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.xs),
                      child: Text(_member!.phone ?? '', style: Theme.of(context).textTheme.bodySmall),
                    ),
                  const SizedBox(height: AppSpacing.md),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _scanMember,
                      icon: const Icon(Icons.qr_code_scanner),
                      label: Text(studyCafeText(strings, 'sc_kiosk_scan_member')),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            AppCard(
              child: Column(
                children: <Widget>[
                  Text(
                    studyCafeText(strings, 'sc_kiosk_total'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    total.toStringAsFixed(2),
                    style: TextStyle(fontWeight: FontWeight.w3000, fontSize: 30, color: colors.primary),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _busy ? null : _scanItem,
                      icon: const Icon(Icons.barcode_reader),
                      label: Text(studyCafeText(strings, 'sc_kiosk_scan_item')),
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
