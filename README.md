# نظام إدارة المكتبة (Offline-First / متعدد النشاطات)

تطبيق Flutter لإدارة المكتبات والصيدليات والسوبرماركت والمطاعم: مشتركين واشتراكات، منتجات ومخزون،
نقاط بيع (POS)، ديون ودفعات، موظفين وصلاحيات، فروع، تقارير وتحليلات، وطباعة إيصالات حرارية — كله
شغّال **بدون إنترنت** على SQLite محلية كمصدر وحيد للحقيقة (تم إزالة Parse / Back4App بالكامل).

---

## المزايا

- **قاعدة بيانات محلية (schema v3)**: منتجات، مخزون لكل فرع (`product_stock`)، تشغيلات صلاحية
  للصيدلية (`product_batches`)، طاولات المطعم وأنواع الطلب (`restaurant_tables`, `order_type`)،
  مشتركين واشتراكات ودفعات وديون، موظفين وصلاحيات، فروع، إعدادات، و`sync_outbox` مع مشغلات (triggers)
  تلقائية تسجل كل تغيير للمزامنة.
- **واجهة عربية RTL** كاملة + تبديل للإنجليزية، 6 لوحات ألوان، قوالب للنشاطات تغيّر المصطلحات والحقول.
- **نقطة البيع**: بيع + خصم مخزون + ديون في معاملة واحدة (ترجع كلها لو المخزون ناقص)، طلب الطاولة/التيك أواي،
  وطباعة إيصال أو ملصق QR.
- **التقارير والتصدير**: تقارير PDF بالعربي (خط Cairo/Amiri) وExcel (.xlsx) وCSV وJSON،
  وملفات التصدير تتخزن في `exports/` جوه مجلد مستندات التطبيق.
  - تقارير متقدمة: كشوف حسابات العملاء، تقييم المخزون، الربح حسب المنتج والتصنيف، المقارنة الشهرية،
    أكبر المدينين، وقائمة الصلاحية — مع تصدير PDF وExcel.
  - ملخص إغلاق اليوم (مبيعات اليوم حسب طريقة الدفع: نقدي/بطاقة/آجل + المحصّل والمتبقي).
- **التحليلات**: اتجاهات الإيرادات، الأكثر مبيعاً، تنبيهات نقص المخزون، قرب انتهاء الصلاحية، ذروة الساعات.
- **مزامنة اختيارية (Offline-First)**: متوقفة افتراضياً ومفيش أي اتصال شبكة إلا بعد تفعيلها وضبط
  عنوان السيرفر والرمز من شاشة الإعدادات.
- **نسخ احتياطي** JSON واستعادة، وإعدادات كاملة.

---

## المعمارية

```
lib/
  main.dart                    # تهيئة SQLite + المزوّدات (provider) + SharedPreferences + OutboxSyncService
  app.dart                     # MaterialApp بالعربية والثيم
  theme/                       # لوحات ألوان، AppColors، AppSpacing
  l10n/                        # AppStrings + strings_ar.dart + strings_en.dart + printer_ble_strings.dart + extra_strings.dart
  domain/verticals/            # قوالب النشاطات
  navigation/                  # عناصر التنقل
  models/                      # User, Subscriber, Employee, Product, ProductBatch, RestaurantTable, Sale, Payment, SubscriptionPlan, Branch
  data/
    database/                  # database_schema.dart (v3) + app_database.dart + sync_triggers.dart
    repositories/              # auth, subscriber, product, product_batch, restaurant_table, sales, employee, settings, subscription_plan, branch
    data_exception.dart
  services/
    security/password_hasher.dart
    sync/                      # sync_service.dart (العقد) + http_remote_data_source.dart + outbox_sync_service.dart + sync_config.dart + sync_tables.dart
    reports/                   # customer_statement, inventory_valuation, profit_report, monthly_comparison, top_debtors, expiry_report
    analytics/                 # اتجاهات، أفضل مبيعات، نقص مخزون، صلاحية، ذروة ساعات
    backup/backup_service.dart
    export/                    # CSV + PDF (تقارير/إيصالات/ملصقات/كشوف/تقييم/أرباح) + Excel + ExportFileService
    printing/                  # printer_service.dart, bluetooth_printer.dart, ble_payload.dart,
                               # escpos_builder.dart, receipt_layout.dart, receipt_lines_builder.dart, printer_messages.dart
  state/                       # AuthState, FinancialStateManager, AppSettingsState, BranchState
  screens/                     # كل الشاشات (لوحات المدير/الموظف/السوبر أدمن، POS، المنتجات، المخزون، الديون، التقارير، الإعدادات…)
  widgets/                     # أدوات مشتركة (AppCard, StatCard, PrinterSettingsCard, SyncSettingsCard, …)
```

---

## الطباعة الحرارية (ESC/POS)

`PrinterService` بيدعم 3 طرق:

- **الشبكة (TCP 9100)**: تعمل على أندرويد وآيفون والكمبيوتر.
- **بلوتوث**:
  - **أندرويد**: بلوتوث كلاسيكي SPP عبر `android/app/src/main/kotlin/.../MainActivity.kt`.
  - **آيفون**: بلوتوث حديث **BLE** عبر CoreBluetooth في `ios/Runner/AppDelegate.swift` —
    نفس القناة ونفس الأساليب (`isSupported`, `listDevices`, `connect`, `write`, `maxWriteLength`, `disconnect`).
    التطبيق بيدوّر على الطابعات ~5 ثوانٍ، بيوصل بخصائص الكتابة الشائعة (0xFF00/0xFFF0/0x18F0
    وخدمة ISSC 49535343…)، وبيقسّم الرسالة لحزم حسب الـ MTU مع مهلة 20ms بين الحزم.
    **الطابعة لازم تكون BLE** (ESC/POS زي Xprinter XP-P323B / Goojprt PT-210)؛ الطابعات الكلاسيكية اللي
    بتشتغل على أندرويد مش هتظهر على الآيفون لأن iOS مش بيفتح SPP.
- **طباعة النظام**: حوار الطباعة (AirPrint على آيفون، حوار الطباعة على الكمبيوتر) عبر حزمة `printing` — بيخدم طباعة USB على الكمبيوتر.

نصوص الأخطاء كلها من `lib/l10n` (`printer_messages.dart` + `printer_ble_strings.dart`).
شاشة إعدادات الطابعة بتعرض رسالة واضحة لو البلوتوث مقفول (`BLUETOOTH_OFF`) أو الصلاحية مرفوضة
(`BLUETOOTH_PERMISSION`) أو مشغول (`BLUETOOTH_BUSY`)، وبتوضح على آيفون إن البحث BLE فقط.

---

## التشغيل

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

- الاختبارات: `test/` (منطق نقي + SQLite في الذاكرة عبر `sqflite_common_ffi`: مصادقة، مشترك، بيع مع التراجع،
  سداد دين، إعدادات، مخطط v3، تحليلات، تقارير متقدمة، تصدير PDF/Excel، تقسيم حزم BLE وترجمة رسائل الطباعة).
- الجهاز الحقيقي: iOS 13+ (تحدده الحزم في `ios/Podfile`) أو أندرويد حسب إعداد `android/app/build.gradle.kts`.

---

## CI/CD (GitLab) وتحميل APK

ملف `.gitlab-ci.yml` بيشتغل على المشغّلات المشتركة (shared runners) بصورة `ghcr.io/cirruslabs/flutter:stable`
وبدون أي أسرار:

| المرحلة | الـ job | بيعمل إيه |
|---|---|---|
| test | `flutter_analyze` | `flutter pub get` + `flutter analyze` (مسموح يفشل) |
| test | `flutter_test` | `flutter pub get` + `flutter test --machine --coverage` + تقرير JUnit (`test-report.xml`) + `coverage/lcov.info` |
| build | `build_android_apk` | `flutter pub get` + `flutter build apk --release` |
| secret-detection | `secret_detection` | قالب GitLab الرسمي لكشف الأسرار |

### تنزيل الـ APK من GitLab

1. افتح المشروع على GitLab > **Build** > **Pipelines**.
2. اختار آخر Pipeline شغّال على الفرع (أخضر أو أحمر — الـ build مستقل عن الاختبارات لأن `needs: []`).
3. اضغط على رقم الـ Pipeline > **Jobs** > `build_android_apk`.
4. من صفحة الـ job: زر **Download** جوه قسم *Job artifacts* (أو **Browse** لفتح الملفات).
5. فك الضغط، هتلاقي `app-release.apk`.
   - اسم الـ artifact: `library-management-apk-<أول 8 أحرف من الـ commit>`.
   - مدة الاحتفاظ: أسبوع (`expire_in: 1 week`).

### التثبيت على أندرويد

- انقل `app-release.apk` للموبايل وافتحه، ووافق على **تثبيت تطبيقات معروفة/غير معروفة المصدر**.
- أو عبر الكمبيوتر: `adb install app-release.apk`.

---

## بناء iOS على Mac

```bash
flutter pub get
cd ios && pod install --repo-update && cd ..
flutter run -d <device-id>
flutter build ios --release
```

- **التوقيع**: افتح `ios/Runner.xcworkspace` > Signing & Capabilities > Bundle Identifier فريد + Team.
- **أقل إصدار iOS مدعوم: 13.0**.
- **صلاحيات Info.plist**: `NSBluetoothAlwaysUsageDescription`, `NSBluetoothPeripheralUsageDescription`,
  `NSLocalNetworkUsageDescription`, `UIFileSharingEnabled`, `LSSupportsOpeningDocumentsInPlace`,
  `CFBundleLocalizations` (`ar`, `en`), `ITSAppUsesNonExemptEncryption = false`.
- **الملفات المصدّرة** بتتحفظ في `Documents/exports/` وبتظهر في تطبيق الملفات.

---

## المزامنة مع السيرفر (REST API) — اختيارية

التطبيق **Offline-First**: كل البيانات في SQLite المحلية، والمزامنة متوقفة افتراضياً (`sync_enabled = 0`).
لا يتصل التطبيق بأي شبكة طالما المزامنة متوقفة أو عنوان السيرفر فارغ. التفعيل من:
**الإعدادات > المزامنة مع السيرفر**: تشغيل المزامنة + عنوان السيرفر + رمز الوصول (Token) + زر «مزامنة الآن»،
وبطاقة الحالة بتعرض حالة المزامنة وعدد التغييرات المعلقة وآخر وقت مزامنة.

### كيف تعمل

1. **مشغلات SQLite** (`lib/data/database/sync_triggers.dart`) على كل جداول البيانات (ما عدا `settings`)
   تسجل تلقائياً أي INSERT/UPDATE/DELETE في جدول `sync_outbox` (`entity`, `entity_id`, `operation`, `created_at`).
2. **الدفع (Push)**: `OutboxSyncService` بيقرأ صفوف `sync_outbox` اللي `synced_at IS NULL`
   (دفعة 200 صف)، يبني لكل صف الحالة الحالية للسجل من جدول الجدول، ويرسلها للسيرفر ثم يعلّمها `synced_at`.
3. **السحب (Pull)**: يطلب كل التغييرات من السيرفر بعد آخر مزامنة ناجحة (`since`) ويطبقها محلياً
   بسياسة **آخر تعديل يفوز (Last-Write-Wins)** بمقارنة `updatedAt` مع `updated_at` المحلي.
   لو النسخة المحلية أحدث لا يُستبدل السجل. جدول `settings` (فيه عنوان السيرفر والرمز) مستثنى من المزامنة.
4. التغييرات اللي نزلت من السيرفر لا تُعاد للمزامنة (تُحذف صفوف الـ outbox اللي أنشأتها المعاملة أثناء السحب).
5. المزامنة لا تمسح أي بيانات محلية؛ فشل الشبكة يسجل الخطأ في حالة المزامنة ويترك كل شيء يعمل عادي.

### المصادقة

كل طلب يرحم رأس:

```
Authorization: Bearer <token>
Accept: application/json
Content-Type: application/json   (لطلبات JSON)
```

### 1) الدفع: `POST {serverUrl}/api/sync/push`

جسم الطلب:

```json
{
  "changes": [
    {
      "entity": "products",
      "entityId": "12",
      "operation": "upsert",
      "updatedAt": "2026-12-23T18:10:00.123Z",
      "data": { "id": 12, "name": "دفتر", "stock": 8, "updated_at": "2026-12-23T18:10:00.123Z" }
    },
    { "entity": "products", "entityId": "15", "operation": "delete", "updatedAt": "2026-12-23T18:11:00Z", "data": {} }
  ]
}
```

- `entity`: اسم الجدول (من `SyncTables.entities`: branches, subscription_plans, users, employees, subscribers,
  subscriptions, products, product_stock, product_batches, restaurant_tables, inventory_movements, sales,
  sale_items, payments, debts).
- `operation`: `upsert` أو `delete`.
- `data`: صف الجدول الحالي (نفس أعمدة SQLite بصيغ JSON)؛ للحذف `{}`.
- الرد المطلوب: أي 2xx (يقبل جسم `{}` أو `{"ok": true}`). الأخطاء: كود غير 2xx = فشل الدفعة وتظل معلقة.

### 2) السحب: `GET {serverUrl}/api/sync/pull?since=<ISO8601>`

- `since` بصيغة ISO-8601 بالـ UTC (مثلاً `2026-12-23T18:00:00.000Z`)، وأول مزامنة تكون `2000-01-01T00:00:00.000Z`.
- الرد المطلوب `application/json`:

```json
{
  "changes": [
    {
      "entity": "subscribers",
      "entityId": "7",
      "operation": "upsert",
      "updatedAt": "2026-12-23T18:20:00Z",
      "data": { "id": 7, "name": "أحمد", "debts": 15, "updated_at": "2026-12-23T18:20:00Z", "branch_id": 1 }
    }
  ]
}
```

- السيرفر يرجع كل السجلات اللي `updated_at` عندها أكبر من `since` (بما فيها صفوف `deleted_at != null`
  كـ `upsert` لتعكس الحذف الناعم)، وترتيبها بأي شكل.
- السيرفر يعيد `{ "changes": [] }` لو مفيش جديد.

### أمثلة أخطاء الحالة

- `HTTP 401` / `HTTP 500` تظهر في بطاقة المزامنة: «فشلت المزامنة: HTTP 401».
- `TIMEOUT` بعد 20 ثانية. الطلب الواحد يتهمهل ويعيد المحاولة في المزامنة اليدوية التالية.

### تحديد الأطراف اللي بتتزامن

- التطبيق يرسل تغييرات `SyncTables.entities` فقط، وأي `entity` تاني يرد من السيرفر يتجاهل.
- لو أضفت جدول جديد قابل للمزامنة: أضفه في `SyncTables.entities` وفي `SyncTriggers.tables`.

---

## ملاحظات وحدود

- `flutter analyze` و`flutter test` وبناء APK بيشتغلوا تلقائياً على GitLab بعد كل push؛ iOS لازم يتبنى على Mac.
- شاشة إعدادات الطابعة أصبحت تعرض رسائل `BLUETOOTH_OFF` / `BLUETOOTH_PERMISSION` / `BLUETOOTH_BUSY`
  عند فشل البحث على آيفون/أندرويد، وتوضح أن آيفون يدعم طابعات BLE فقط.
- `lib/models/schema-creator/schema-creator/node_modules` لسه مدفوع من قبل؛ يفضل حذفه من المستودع.
- مفاتيح Back4App القديمة لسه في تاريخ Git — لازم تتلغى من لوحة Back4App لو كانت شغالة.
