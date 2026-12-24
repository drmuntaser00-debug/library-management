import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';

/// شاشة خطأ آمنة تظهر بدل الصفحة السوداء لو حصل خطأ أثناء بناء أي واجهة.
/// لا تعتمد على Provider أو Theme حتى تعمل مهما كان مكان الخطأ.
class AppErrorFallback extends StatelessWidget {
  const AppErrorFallback({super.key, required this.details});

  final FlutterErrorDetails details;

  bool _isEnglish(BuildContext context) {
    try {
      return Localizations.localeOf(context).languageCode == 'en';
    } catch (_) {
      return false;
    }
  }

  void _retry(BuildContext context) {
    var handled = false;
    context.visitAncestorElements((element) {
      if (element is StatefulElement) {
        try {
          element.state.setState(() {});
          handled = true;
          return false;
        } catch (_) {}
      }
      return true;
    });
    if (!handled) {
      try {
        Navigator.of(context).maybePop();
      } catch (_) {}
    }
  }

  void _back(BuildContext context) {
    try {
      Navigator.of(context).maybePop();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final en = _isEnglish(context);
    final title = en ? 'Something went wrong on this page' : 'حدث خطأ في عرض الصفحة';
    final body = en
        ? 'An unexpected problem happened. Try again or go back to the previous screen.'
        : 'حصلت مشكلة غير متوقعة. جرّب إعادة المحاولة أو ارجع للشاشة السابقة.';
    final retryLabel = en ? 'Try again' : 'إعادة المحاولة';
    final backLabel = en ? 'Back' : 'رجوع';

    return Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: Material(
        color: const Color(0xFFF4F4F5),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.xl),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
                  border: Border.all(color: const Color(0xFFE4E4E7)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      width: 64,
                      height: 64,
                      decoration: const BoxDecoration(
                        color: Color(0x33FF6347),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.error_outline, size: 32, color: Color(0xFFFF6347)),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0D1217),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      body,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.5,
                        color: Color(0xFF71717A),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      alignment: WrapAlignment.center,
                      children: <Widget>[
                        OutlinedButton.icon(
                          onPressed: () => _back(context),
                          icon: const Icon(Icons.arrow_back, size: 18),
                          label: Text(backLabel),
                        ),
                        FilledButton.icon(
                          onPressed: () => _retry(context),
                          icon: const Icon(Icons.refresh, size: 18),
                          label: Text(retryLabel),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// يفعّل شاشة الخطأ الموحدة بدل الشاشة السوداء الافتراضية.
void installFriendlyErrorWidget() {
  ErrorWidget.builder = (FlutterErrorDetails details) => AppErrorFallback(details: details);
}
