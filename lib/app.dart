import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'data/repositories/settings_repository.dart';
import 'l10n/app_strings.dart';
import 'screens/hub_join_router.dart';
import 'screens/splash_screen.dart';
import 'services/desktop/desktop_shell.dart';
import 'services/notifications/local_notification_service.dart';
import 'services/notifications/notification_navigation.dart';
import 'services/platform/desktop_platform.dart';
import 'services/sync/hub_client_mode.dart';
import 'services/sync/hub_deep_link_service.dart';
import 'services/sync/hub_join_link.dart';
import 'services/sync/sync_realtime.dart';
import 'state/app_settings_state.dart';
import 'state/lan_server_state.dart';
import 'state/lan_sync_state.dart';
import 'theme/app_theme.dart';

/// التطبيق: يبنى ثيمه ولغته من AppSettingsState فيتغيران فوراً بدون إعادة تشغيل.
class LibraryApp extends StatefulWidget {
  const LibraryApp({super.key});

  @override
  State<LibraryApp> createState() => _LibraryAppState();
}

class _LibraryAppState extends State<LibraryApp> with WidgetsBindingObserver {
  StreamSubscription<HubJoinTarget>? _hubLinkSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // إشعار النظام الذي فتح التطبيق (تشغيل بارد) يفتح شاشته بعد أول إطار.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _openPendingNotification();
      _startDesktopShell();
      _listenHubLinks();
    });
  }

  void _listenHubLinks() {
    _hubLinkSub ??= HubDeepLinkService.instance.links.listen(_onHubLink);
    if (HubDeepLinkService.instance.uiReady) {
      final pending = HubDeepLinkService.instance.takePending();
      if (pending != null) _onHubLink(pending);
    }
  }

  void _onHubLink(HubJoinTarget target) {
    if (!HubDeepLinkService.instance.uiReady) return;
    HubDeepLinkService.instance.takePending();
    final context = appNavigatorKey.currentContext;
    if (context == null) return;
    openHubJoinTarget(context, target);
  }

  @override
  void dispose() {
    _hubLinkSub?.cancel();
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

  /// تشغيل نسخة الكمبيوتر (ويندوز): شريط النظام + نافذة وضع السيرفر.
  void _startDesktopShell() {
    if (!isDesktopPlatform || DesktopShell.instance.started) return;
    try {
      DesktopShell.instance
          .start(
            settingsRepository: Provider.of<SettingsRepository>(context, listen: false),
            lanSync: Provider.of<LanSyncState>(context, listen: false),
            lanServer: Provider.of<LanServerState>(context, listen: false),
            hubClientService: Provider.of<HubClientService>(context, listen: false),
            appSettings: Provider.of<AppSettingsState>(context, listen: false),
          )
          .catchError((_) {});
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
