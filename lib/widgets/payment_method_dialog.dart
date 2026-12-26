import 'package:flutter/material.dart';

import '../l10n/appointment_strings.dart';
import 'app_snackbar.dart';

/// يسأل عن طريقة الدفع (نقدي، بطاقة، آجل). الآجل يحتاج عميلًا مسجّلًا.
Future<String?> showPaymentMethodDialog(BuildContext context, {required bool hasCustomer}) async {
  final chosen = await showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(apt('appt_pay_method')),
      children: <Widget>[
        for (final m in <String>['cash', 'card', 'credit'])
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(m),
            child: Text(apt('appt_pay_$m')),
          ),
      ],
    ),
  );
  if (chosen == 'credit' && !hasCustomer) {
    if (context.mounted) {
      showAppSnackBar(context, apt('appt_pay_credit_needs_customer'), type: AppSnackType.warning);
    }
    return null;
  }
  return chosen;
}
