import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../l10n/pos_v2_strings.dart';
import '../services/sales/cash_payment.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';

/// لوحة الدفع النقدي في نقطة البيع:
/// المبلغ المطلوب + فئات سريعة + لوحة أرقام + حساب الفكة فورياً.
/// تُرجع المبلغ المستلم من العميل (أو null لو أُلغيت).
class CashPaymentSheet extends StatefulWidget {
  const CashPaymentSheet({super.key, required this.total});

  final double total;

  static Future<double?> show(BuildContext context, {required double total}) {
    return showModalBottomSheet<double>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CashPaymentSheet(total: total),
    );
  }

  @override
  State<CashPaymentSheet> createState() => _CashPaymentSheetState();
}

class _CashPaymentSheetState extends State<CashPaymentSheet> {
  String _buffer = '';

  void _press(String key) {
    setState(() {
      if (key == 'back') {
        _buffer = removeCashDigit(_buffer);
      } else {
        _buffer = appendCashDigit(_buffer, key);
      }
    });
  }

  void _setAmount(double amount) {
    setState(() {
      _buffer = amount == amount.roundToDouble()
          ? amount.toStringAsFixed(0)
          : amount.toStringAsFixed(2);
    });
  }

  Widget _amountBox(
    BuildContext context,
    String label,
    String value,
    Color valueColor,
  ) {
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(color: colors.muted, fontSize: 12, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _keyButton(BuildContext context, String key) {
    final colors = AppColors.of(context);
    final isBack = key == 'back';
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: SizedBox(
          height: 52,
          child: OutlinedButton(
            onPressed: () => _press(key),
            style: OutlinedButton.styleFrom(
              padding: EdgeInsets.zero,
              foregroundColor: Theme.of(context).colorScheme.onSurface,
              side: BorderSide(color: colors.border),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
            ),
            child: isBack
                ? const Icon(Icons.backspace_outlined, size: 20)
                : Text(key, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    final total = widget.total;
    final tendered = parseCashBuffer(_buffer);
    final covered = cashCoversTotal(total: total, tendered: tendered);
    final change = cashChange(total: total, tendered: tendered);
    final quick = suggestCashAmounts(total);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppSpacing.radiusXl),
          ),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Center(
                  child: Container(
                    width: 44,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        posV2Text(strings, 'cash_sheet_title'),
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (_buffer.isNotEmpty)
                      IconButton(
                        tooltip: posV2Text(strings, 'cash_clear'),
                        icon: const Icon(Icons.clear_all),
                        onPressed: () => setState(() => _buffer = ''),
                      ),
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(strings.t('cancel')),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: colors.accentSurface,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          posV2Text(strings, 'cash_amount_due'),
                          style: TextStyle(color: colors.muted, fontWeight: FontWeight.w600),
                        ),
                      ),
                      Text(
                        Formatters.money(total),
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: colors.accent,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: _amountBox(
                        context,
                        posV2Text(strings, 'cash_tendered'),
                        Formatters.money(tendered),
                        theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: _amountBox(
                        context,
                        posV2Text(strings, 'cash_change'),
                        Formatters.money(covered ? change : 0),
                        covered ? colors.success : colors.muted,
                      ),
                    ),
                  ],
                ),
                if (_buffer.isNotEmpty && !covered)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.sm),
                    child: Text(
                      posV2Text(strings, 'cash_insufficient'),
                      style: TextStyle(color: colors.warning, fontSize: 12),
                    ),
                  ),
                if (quick.isNotEmpty) ...<Widget>[
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    posV2Text(strings, 'quick_amounts'),
                    style: TextStyle(color: colors.muted, fontSize: 12),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      for (final amount in quick)
                        ActionChip(
                          label: Text(Formatters.money(amount)),
                          onPressed: () => _setAmount(amount),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                for (final row in const <List<String>>[
                  <String>['1', '2', '3'],
                  <String>['4', '5', '6'],
                  <String>['7', '8', '9'],
                  <String>['.', '0', 'back'],
                ])
                  Row(children: <Widget>[for (final key in row) _keyButton(context, key)]),
                const SizedBox(height: AppSpacing.sm),
                ElevatedButton(
                  onPressed: covered ? () => Navigator.pop(context, tendered) : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.accent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                    ),
                  ),
                  child: Text(
                    posV2Text(strings, 'cash_confirm_pay'),
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
