import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'l10n/app_strings.dart';
import 'screens/splash_screen.dart';
import 'services/notifications/local_notification_service.dart';
import 'services/notifications/notification_navigation.dart';
import 'services/sync/sync_realtime.dart';
import 'state/app_settings_state.dart';
import 'theme/app_theme.dart';

/// التطبيق: يبنى ثيمه ولغته من AppSettingsState فيتغيران فوراً بدون إعادة تشغيل.
class LibraryApp extends StatefulWidget {
  const LibraryApp({super.key});

  @override
  State<LibraryApp> createState() => _LibraryAppState();
}

class _LibraryAppState extends State<LibraryApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // إشعار النظام الذي فتح التطبيق (تشغيل بارد) يفتح شاشته بعد أول إطار.
    WidgetsBinding.instance.addPostFrameCallback((_) => _openPendingNotification());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // عند رجوع التطبيق للمقدمة: مزامنة فورية والتأكد من اتصال البث.
    try {
      final sync = Provider.of<SyncRealtime>(context, listen: false);
      sync.onAppResumed();
    } catch (_) {}
  }

  void _openPendingNotification() {
    final payload = LocalNotificationService.instance.takePendingPayload();
    if (payload == null || payload.isEmpty) return;
    handleNotificationPayload(payload);
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<AppSettingsState>();
    return MaterialApp(
      title: 'Library Manager',
      navigatorKey: appNavigatorKey,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(settings.palette),
      darkTheme: AppTheme.dark(settings.palette),
      themeMode: settings.themeMode,
      locale: settings.locale,
      supportedLocales: AppStrings.supportedLocales,
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const SplashScreen(),
    );
  }
}
