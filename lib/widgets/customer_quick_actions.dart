import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_strings.dart';
import '../l10n/extra_strings.dart';
import '../services/contact/contact_links.dart';

/// أزرار سريعة للتواصل مع العميل: اتصال هاتفي وواتساب.
class CustomerQuickActions extends StatelessWidget {
  const CustomerQuickActions({
    super.key,
    required this.phone,
    this.compact = true,
    this.onError,
  });

  final String? phone;
  final bool compact;
  final VoidCallback? onError;

  Future<void> _launch(BuildContext context, String? uri) async {
    if (uri == null) return;
    var ok = false;
    try {
      ok = await launchUrl(Uri.parse(uri), mode: LaunchMode.externalApplication);
    } catch (_) {
      ok = false;
    }
    if (!ok && context.mounted) {
      onError?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final call = telUri(phone);
    final wa = whatsappUri(phone);
    if (call == null && wa == null) return const SizedBox.shrink();
    final size = compact ? 20.0 : 22.0;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (call != null)
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: extraText(strings, 'action_call'),
            icon: Icon(Icons.call_outlined, size: size),
            onPressed: () => _launch(context, call),
          ),
        if (wa != null)
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: extraText(strings, 'action_whatsapp'),
            icon: Icon(Icons.chat_outlined, size: size),
            onPressed: () => _launch(context, wa),
          ),
      ],
    );
  }
}
