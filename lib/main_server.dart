import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_server.dart';
import 'data/database/app_database.dart';
import 'data/repositories/attendance_repository.dart';
import 'data/repositories/audit_log_repository.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/branch_repository.dart';
import 'data/repositories/employee_repository.dart';
import 'data/repositories/loyalty_repository.dart';
import 'data/repositories/order_repository.dart';
import 'data/repositories/product_batch_repository.dart';
import 'data/repositories/product_repository.dart';
import 'data/repositories/purchase_repository.dart';
import 'data/repositories/restaurant_table_repository.dart';
import 'data/repositories/sales_repository.dart';
import 'data/repositories/settings_repository.dart';
import 'data/repositories/study_cafe_repository.dart';
import 'data/repositories/subscriber_repository.dart';
import 'data/repositories/subscription_plan_repository.dart';
import 'services/licensing/license_api.dart';
import 'data/repositories/supplier_repository.dart';
import 'data/repositories/tenant_subscription_repository.dart';
import 'services/backup/backup_service.dart';
import 'services/backup/public_backup_service.dart';
import 'services/customer_display/customer_display_server.dart';
import 'services/export/export_file_service.dart';
import 'services/lan/lan_order_server.dart';
import 'services/printing/printer_service.dart';
import 'services/sync/hub_client_mode.dart';
import 'services/sync/lan_sync_hub.dart';
import 'services/cloud/cloud_account_service.dart';
import 'services/cloud/online_services.dart';
import 'services/sync/outbox_sync_service.dart';
import 'services/sync/sync_realtime.dart';
import 'services/sync/sync_service.dart';
import 'state/app_settings_state.dart';
import 'state/auth_state.dart';
import 'state/branch_state.dart';
import 'state/financial_state_manager.dart';
import 'state/lan_server_state.dart';
import 'state/lan_sync_state.dart';
import 'state/license_controller.dart';
import 'state/relay_state.dart';
import 'widgets/app_error_fallback.dart';

/// نقطة تشغيل تطبيق «سيرفر الشبكة» (الهدف الخفيف المنفصل عن التطبيق الرسمي).
/// نفس قاعدة البيانات وكود السيرفر: مركز المزامنة + المنيو/البوابة + عقدة
/// التوزيع + الطابعة + النسخ الاحتياطي، بدون شاشات النشاط ولا تسجيل دخول.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  installFriendlyErrorWidget();

  final database = await AppDatabase.open();
  final authRepository = AuthRepository(database);
  final settingsRepository = SettingsRepository(database);
  final subscriberRepository = SubscriberRepository(database);
  final productRepository = ProductRepository(database);
  final productBatchRepository = ProductBatchRepository(database);
  final restaurantTableRepository = RestaurantTableRepository(database);
  final salesRepository = SalesRepository(database);
  final employeeRepository = EmployeeRepository(database);
  final subscriptionPlanRepository = SubscriptionPlanRepository(database);
  final branchRepository = BranchRepository(database);
  final orderRepository = OrderRepository(database);
  final supplierRepository = SupplierRepository(database);
  final purchaseRepository = PurchaseRepository(database, productRepository);
  final loyaltyRepository = LoyaltyRepository(database);
  final tenantSubscriptionRepository = TenantSubscriptionRepository(database);
  final auditLogRepository = AuditLogRepository(database);
  final attendanceRepository = AttendanceRepository(database);
  final studyCafeRepository = StudyCafeRepository(database);

  final syncService = OutboxSyncService(database, settingsRepository);
  // حساب المحل الأونلاين (Appwrite): المزامنة السحابية والاشتراك.
  final cloudAccount = CloudAccountService(settingsRepository: settingsRepository);
  await syncService.init();

  final lanServer = LanOrderServer(
    productRepository: productRepository,
    tableRepository: restaurantTableRepository,
    orderRepository: orderRepository,
    settingsRepository: settingsRepository,
  );
  final lanState = LanServerState(server: lanServer, settingsRepository: settingsRepository);
  await lanState.load();

  final lanSyncHub = LanSyncHub(appDatabase: database, settingsRepository: settingsRepository);
  final lanSyncState = LanSyncState(
    hub: lanSyncHub,
    settingsRepository: settingsRepository,
    appDatabase: database,
  );
  await lanSyncState.load();

  // طابعة السيرفر: أجهزة الموظفين بتبعت الإيصالات هنا وهو يطبعها.
  final printerService = PrinterService(settingsRepository);
  lanSyncHub.printHandler = (lines) async {
    final error = await printerService.printLines(lines);
    return error == 'NO_PRINTER' ? 'NO_SERVER_PRINTER' : error;
  };
  lanSyncHub.stationPrintHandler = (station, lines) async {
    final error = await printerService.printLinesAt(station, lines);
    return error == 'NO_PRINTER' ? 'NO_SERVER_PRINTER' : error;
  };
  lanSyncHub.rawPrintHandler = (bytes) async {
    final config = await printerService.loadLocalConfig();
    if (!config.isConfigured) return 'NO_SERVER_PRINTER';
    return printerService.sendBytes(bytes, config);
  };
  lanSyncHub.printerPaperWidth = () async => (await printerService.loadLocalConfig()).paperWidthMm;

  final prefs = await SharedPreferences.getInstance();
  final appSettings = AppSettingsState(prefs)..load();

  final backupService = BackupService(database);
  final publicBackupService = PublicBackupService(
    appDatabase: database,
    settingsRepository: settingsRepository,
  );
  final hubClientService = HubClientService(
    appDatabase: database,
    settingsRepository: settingsRepository,
  );
  final syncRealtime = SyncRealtime(service: hubClientService);
  // الاشتراك: شهادة موقّعة من دالة licensing على Appwrite ومربوطة بالجهاز.
  final licenseController = LicenseController(api: AppwriteLicenseApi(cloudAccount.client))
    ..tenantProvider = (() => cloudAccount.isSignedIn ? cloudAccount.teamId : null);
  await licenseController.load();
  lanSyncHub.licenseTokenProvider = () => licenseController.tokenForRelay;

  final relayState = RelayState(
    appDatabase: database,
    settingsRepository: settingsRepository,
    hubClientService: hubClientService,
    lanSync: lanSyncState,
    productRepository: productRepository,
    tableRepository: restaurantTableRepository,
    orderRepository: orderRepository,
  );
  await relayState.load();

  final authState = AuthState(authRepository, hubClientService: hubClientService);
  final branchState = BranchState(
    branchRepository,
    settingsRepository,
    userProvider: () => authState.currentUser,
  );
  authState.onUserChanged = branchState.applyUserScope;
  await branchState.load();


  syncService.cloudRemote = () {
    
    if (licenseController.isLocked) return null;
    return cloudAccount.remoteDataSource();
  };
  // السحابة خدمة إضافية: النسخة الأونلاين ومزامنة الفروع بتشتغل بس لو المدير
  // شغّلها، والشغل اليومي كله على السيرفر المحلي.
  Future<void> startCloudSync() async {
    final enabled = await OnlineServices.cloudSyncOn(settingsRepository);
    if (cloudAccount.isSignedIn && enabled) {
      cloudAccount.startAutoSync(syncService.syncNow);
      syncService.syncNow();
    } else {
      cloudAccount.stopAutoSync();
    }
  }
  OnlineServices.changed.addListener(() => unawaited(startCloudSync()));
  var cloudSignedIn = false;
  cloudAccount.addListener(() {
    if (cloudAccount.isSignedIn == cloudSignedIn) return;
    cloudSignedIn = cloudAccount.isSignedIn;
    unawaited(startCloudSync());
  });
  cloudAccount.restore().catchError((_) {});

  runApp(
    MultiProvider(
      providers: [
        Provider<AppDatabase>.value(value: database),
        Provider<AuthRepository>.value(value: authRepository),
        Provider<SettingsRepository>.value(value: settingsRepository),
        Provider<SubscriberRepository>.value(value: subscriberRepository),
        Provider<ProductRepository>.value(value: productRepository),
        Provider<ProductBatchRepository>.value(value: productBatchRepository),
        Provider<RestaurantTableRepository>.value(value: restaurantTableRepository),
        Provider<SalesRepository>.value(value: salesRepository),
        Provider<EmployeeRepository>.value(value: employeeRepository),
        Provider<SubscriptionPlanRepository>.value(value: subscriptionPlanRepository),
        Provider<BranchRepository>.value(value: branchRepository),
        Provider<OrderRepository>.value(value: orderRepository),
        Provider<SupplierRepository>.value(value: supplierRepository),
        Provider<PurchaseRepository>.value(value: purchaseRepository),
        Provider<LoyaltyRepository>.value(value: loyaltyRepository),
        Provider<TenantSubscriptionRepository>.value(value: tenantSubscriptionRepository),
        Provider<AuditLogRepository>.value(value: auditLogRepository),
        Provider<AttendanceRepository>.value(value: attendanceRepository),
        Provider<StudyCafeRepository>.value(value: studyCafeRepository),
        Provider<CustomerDisplayServer>.value(value: CustomerDisplayServer.instance),
        Provider<BackupService>.value(value: backupService),
        Provider<PublicBackupService>.value(value: publicBackupService),
        Provider<HubClientService>.value(value: hubClientService),
        Provider<SyncRealtime>.value(value: syncRealtime),
        ChangeNotifierProvider<LicenseController>.value(value: licenseController),
        Provider<ExportFileService>.value(value: ExportFileService()),
        Provider<PrinterService>.value(value: printerService),
        ChangeNotifierProvider<OutboxSyncService>.value(value: syncService),
        ChangeNotifierProvider<CloudAccountService>.value(value: cloudAccount),
        Provider<SyncService>.value(value: syncService),
        Provider<LanOrderServer>.value(value: lanServer),
        ChangeNotifierProvider<LanServerState>.value(value: lanState),
        ChangeNotifierProvider<LanSyncState>.value(value: lanSyncState),
        ChangeNotifierProvider<RelayState>.value(value: relayState),
        ChangeNotifierProvider<AppSettingsState>.value(value: appSettings),
        ChangeNotifierProvider<AuthState>.value(value: authState),
        ChangeNotifierProvider<BranchState>.value(value: branchState),
        ChangeNotifierProvider<FinancialStateManager>(
          create: (_) => FinancialStateManager(
            salesRepository: salesRepository,
            subscriberRepository: subscriberRepository,
            productRepository: productRepository,
          ),
        ),
      ],
      child: const ServerApp(),
    ),
  );
}
