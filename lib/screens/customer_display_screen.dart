import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/settings_repository.dart';
import '../l10n/app_strings.dart';
import '../services/customer_display/customer_display_server.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/section_header.dart';

/// شاشة الزبون على الكاشير: تشغيل السيرفر المحلي وعرض العنوان لفتحه
/// على شاشة/تابلت الزبون.
class CustomerDisplayScreen extends StatefulWidget {
  const CustomerDisplayScreen({super.key});

  @override
  State<CustomerDisplayScreen> createState() => _CustomerDisplayScreenState();
}

class _CustomerDisplayScreenState extends State<CustomerDisplayScreen> {
  final CustomerDisplayServer _server = CustomerDisplayServer.instance;
  bool _busy = false;

  Future<void> _toggle() async {
    final strings = context.s;
    setState(() => _busy = true);
    try {
      if (_server.isRunning) {
        await _server.stop();
      } else {
        final name = await context
            .read<SettingsRepository>()
            .getString('app_name', fallback: strings.t('app_name'));
        final ok = await _server.start(storeName: name);
        if (!ok && mounted) {
          showAppSnackBar(
            context,
            'تعذر تشغيل شاشة الزبون على المنفذ ${CustomerDisplayServer.defaultPort}',
            type: AppSnackType.warning,
          );
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final url = _server.url;
    return Scaffold(
      appBar: AppBar(title: const Text('شاشة الزبون')),
      body: ListView(
        padding: AppSpacing.pagePadding,
        children: <Widget>[
          SectionHeader(title: 'العرض على شاشة الكاشير', icon: Icons.monitor_outlined),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'شغّل الشاشة، وافتح العنوان التالي في متصفح تابلت/شاشة الزبون على نفس الواي فاي. الفاتورة تظهر لحظياً أثناء البيع.',
                  style: TextStyle(color: colors.muted),
                ),
                const SizedBox(height: AppSpacing.md),
                SelectableText(
                  url ?? 'الشاشة متوقفة',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                ),
                const SizedBox(height: AppSpacing.md),
                ElevatedButton.icon(
                  onPressed: _busy ? null : _toggle,
                  icon: Icon(_server.isRunning ? Icons.stop : Icons.play_arrow),
                  label: Text(_server.isRunning ? 'إيقاف الشاشة' : 'تشغيل الشاشة'),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          SectionHeader(title: 'ملاحظات', icon: Icons.info_outline),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            child: Text(
              'الشاشة تعمل محلياً تماماً (HTTP على المنفذ ${CustomerDisplayServer.defaultPort}). لا تحتاج إنترنت ولا حساب.',
              style: TextStyle(color: colors.muted),
            ),
          ),
        ],
      ),
    );
  }
}
