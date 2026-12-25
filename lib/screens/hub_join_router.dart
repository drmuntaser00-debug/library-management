import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/sync/hub_client_mode.dart';
import '../services/sync/hub_join_link.dart';
import 'hub_login_screen.dart';

/// يملأ إعدادات العميل بالعنوان والـ PIN من رابط الربط ثم يفتح شاشة
/// دخول الموظف على سيرفر المدير والحقول متعبّية.
Future<void> openHubJoinTarget(BuildContext context, HubJoinTarget target) async {
  try {
    final service = Provider.of<HubClientService>(context, listen: false);
    final current = await service.loadConfig();
    await service.saveConfig(applyHubJoinTarget(current, target));
  } catch (_) {}
  if (!context.mounted) return;
  await Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => HubLoginScreen(
        initialUrl: target.hubUrl,
        initialPin: target.pin,
      ),
    ),
  );
}
