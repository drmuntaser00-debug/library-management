import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// هل يمكن عرض صفحة/بث داخل التطبيق عبر WebView على المنصة الحالية؟
bool get supportsInAppWebView => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

/// شاشة WebView لعرض بث كاميرا أو صفحة البوابة داخل التطبيق، مع زر لفتحها في المتصفح.
class AppWebViewScreen extends StatefulWidget {
  const AppWebViewScreen({
    super.key,
    required this.title,
    required this.url,
    this.openExternalLabel,
    this.onOpenExternal,
  });

  final String title;
  final String url;
  final String? openExternalLabel;
  final VoidCallback? onOpenExternal;

  @override
  State<AppWebViewScreen> createState() => _AppWebViewScreenState();
}

class _AppWebViewScreenState extends State<AppWebViewScreen> {
  WebViewController? _controller;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    if (!supportsInAppWebView) {
      _loading = false;
      _failed = true;
      return;
    }
    final uri = Uri.tryParse(widget.url);
    if (uri == null) {
      _loading = false;
      _failed = true;
      return;
    }
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF000000))
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (String url) {
            if (!mounted) return;
            setState(() => _loading = false);
          },
          onWebResourceError: (WebResourceError error) {
            if (!mounted) return;
            if (error.isForMainFrame == true) {
              setState(() {
                _loading = false;
                _failed = true;
              });
            }
          },
        ),
      )
      ..loadRequest(uri);
  }

  void _openExternal() {
    final callback = widget.onOpenExternal;
    if (callback != null) callback();
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.openExternalLabel;
    final canOpenExternal = widget.onOpenExternal != null && label != null && label.isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: <Widget>[
          if (canOpenExternal)
            IconButton(
              tooltip: label!,
              icon: const Icon(Icons.open_in_browser),
              onPressed: _openExternal,
            ),
        ],
      ),
      body: Stack(
        children: <Widget>[
          if (_controller != null && !_failed) WebViewWidget(controller: _controller!),
          if (_loading) const Center(child: CircularProgressIndicator()),
          if (_failed)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Icon(Icons.image_not_supported_outlined, size: 48),
                    const SizedBox(height: 12),
                    Text(widget.url, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12)),
                    if (canOpenExternal) ...<Widget>[
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        onPressed: _openExternal,
                        icon: const Icon(Icons.open_in_browser),
                        label: Text(label!),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
