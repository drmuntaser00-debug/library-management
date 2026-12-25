import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

/// خطأ في فحص التحديث أو تنزيله أو تثبيته.
/// الأكواد الشائعة: OFFLINE، TIMEOUT، NO_RELEASE، NO_APK، HTTP_xxx، DOWNLOAD_xxx،
/// DOWNLOAD_FAILED، ANDROID_ONLY، INSTALL_FAILED.
class AppUpdateException implements Exception {
  const AppUpdateException(this.code, [this.detail = '']);

  final String code;
  final String detail;

  @override
  String toString() => detail.isEmpty ? code : '$code: $detail';
}

/// بيانات آخر إصدار منشور على GitHub Releases.
class AppUpdateInfo {
  const AppUpdateInfo({
    required this.tagName,
    required this.version,
    required this.notes,
    required this.downloadUrl,
    this.assetName = '',
    this.size = 0,
    this.publishedAt,
    this.releaseUrl = '',
  });

  final String tagName;
  final String version;
  final String notes;
  final String downloadUrl;
  final String assetName;
  final int size;
  final DateTime? publishedAt;
  final String releaseUrl;

  bool get hasApk => downloadUrl.trim().isNotEmpty;

  bool isNewerThan(String currentVersion) => compareVersions(version, currentVersion) > 0;

  factory AppUpdateInfo.fromGitHubRelease(
    Map<String, dynamic> json, {
    String preferredAsset = AppUpdateService.officialAssetName,
    bool fallbackToAnyApk = true,
  }) {
    final tag = '${json['tag_name'] ?? ''}'.trim();
    var downloadUrl = '';
    var pickedName = '';
    var size = 0;
    final assets = json['assets'];
    if (assets is List) {
      Map<String, dynamic>? fallback;
      for (final raw in assets) {
        if (raw is! Map) continue;
        final asset = Map<String, dynamic>.from(raw);
        final name = '${asset['name'] ?? ''}';
        final url = '${asset['browser_download_url'] ?? ''}';
        if (url.trim().isEmpty || !name.toLowerCase().endsWith('.apk')) continue;
        if (name == preferredAsset) {
          downloadUrl = url;
          pickedName = name;
          size = (asset['size'] as num?)?.toInt() ?? 0;
          fallback = null;
          break;
        }
        // المرشح الاحتياطي: لو الإصدار فيه أكتر من APK، قدّم اللي مش خاص
        // بنسخة «سيرفر الشبكة» عشان التطبيق الرسمي ما ينزلش ملفها بالغلط.
        if (fallback == null) {
          fallback = asset;
        } else {
          final pickedFallback = '${fallback['name'] ?? ''}'.toLowerCase();
          if (pickedFallback.contains('-server') && !name.toLowerCase().contains('-server')) {
            fallback = asset;
          }
        }
      }
      if (downloadUrl.isEmpty && fallbackToAnyApk && fallback != null) {
        pickedName = '${fallback['name'] ?? ''}';
        downloadUrl = '${fallback['browser_download_url'] ?? ''}';
        size = (fallback['size'] as num?)?.toInt() ?? 0;
      }
    }
    return AppUpdateInfo(
      tagName: tag,
      version: _stripPrefix(tag),
      notes: '${json['body'] ?? ''}'.trim(),
      downloadUrl: downloadUrl,
      assetName: pickedName,
      size: size,
      publishedAt: DateTime.tryParse('${json['published_at'] ?? ''}'),
      releaseUrl: '${json['html_url'] ?? ''}',
    );
  }
}

String _stripPrefix(String tag) {
  final text = tag.trim();
  if (text.startsWith('v') || text.startsWith('V')) return text.substring(1);
  return text;
}

class _ParsedVersion {
  const _ParsedVersion(this.core, this.pre);
  final List<int> core;
  final List<String> pre;
}

_ParsedVersion _parseVersion(String raw) {
  var text = _stripPrefix(raw);
  final plus = text.indexOf('+');
  if (plus >= 0) text = text.substring(0, plus);
  var pre = <String>[];
  final dash = text.indexOf('-');
  if (dash >= 0) {
    pre = text
        .substring(dash + 1)
        .split('.')
        .where((part) => part.isNotEmpty)
        .toList();
    text = text.substring(0, dash);
  }
  final core = text.split('.').map((part) => int.tryParse(part.trim()) ?? 0).toList();
  return _ParsedVersion(core, pre);
}

/// مقارنة إصدارين بصيغة semver مبسطة:
/// ترجع 1 لو [a] أحدث من [b]، و-1 لو أقدم، و0 لو متساويين.
/// يتجاهل رقم البناء بعد + ويحترم العلامات الأولية (pre-release).
int compareVersions(String a, String b) {
  final pa = _parseVersion(a);
  final pb = _parseVersion(b);
  final length = pa.core.length > pb.core.length ? pa.core.length : pb.core.length;
  for (var i = 0; i < length; i++) {
    final x = i < pa.core.length ? pa.core[i] : 0;
    final y = i < pb.core.length ? pb.core[i] : 0;
    if (x != y) return x > y ? 1 : -1;
  }
  if (pa.pre.isEmpty && pb.pre.isEmpty) return 0;
  if (pa.pre.isEmpty) return 1;
  if (pb.pre.isEmpty) return -1;
  final preLength = pa.pre.length > pb.pre.length ? pa.pre.length : pb.pre.length;
  for (var i = 0; i < preLength; i++) {
    if (i >= pa.pre.length) return -1;
    if (i >= pb.pre.length) return 1;
    final x = pa.pre[i];
    final y = pb.pre[i];
    final xn = int.tryParse(x);
    final yn = int.tryParse(y);
    if (xn != null && yn != null) {
      if (xn != yn) return xn > yn ? 1 : -1;
    } else if (xn != null) {
      // المعرف الرقمي أقل من النصي حسب semver.
      return -1;
    } else if (yn != null) {
      return 1;
    } else if (x != y) {
      return x.compareTo(y) > 0 ? 1 : -1;
    }
  }
  return 0;
}

/// فحص تحديثات التطبيق من GitHub Releases وتنزيل ملف APK وتثبيته على أندرويد.
class AppUpdateService {
  AppUpdateService({
    this.owner = 'drmuntaser00-debug',
    this.repo = 'library-management',
    this.assetName = officialAssetName,
    this.fallbackToAnyApk = true,
  });

  /// خدمة تحديث نسخة «سيرفر الشبكة»: تختار ملف library-management-server.apk
  /// من الإصدار، ومش بترجع لملف التطبيق الرسمي لو الملف ده مش موجود.
  factory AppUpdateService.server() => AppUpdateService(
        assetName: serverAssetName,
        fallbackToAnyApk: false,
      );

  static const String officialAssetName = 'library-management.apk';
  static const String serverAssetName = 'library-management-server.apk';

  final String owner;
  final String repo;
  final String assetName;
  final bool fallbackToAnyApk;

  static const MethodChannel _channel = MethodChannel('pally/library_management/app_update');

  String get releasesUrl => 'https://github.com/$owner/$repo/releases';

  String get latestReleaseApi => 'https://api.github.com/repos/$owner/$repo/releases/latest';

  /// رقم إصدار التطبيق الحالي من حزمة النظام (مع رقم البناء).
  Future<String> currentVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      final version = info.version.trim();
      final build = info.buildNumber.trim();
      if (version.isEmpty) return '0.0.0';
      return build.isEmpty ? version : '$version+$build';
    } catch (_) {
      return '0.0.0';
    }
  }

  /// قراءة آخر إصدار منشور على GitHub Releases.
  Future<AppUpdateInfo> fetchLatestRelease({
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.getUrl(Uri.parse(latestReleaseApi)).timeout(timeout);
      request.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      request.headers.set(HttpHeaders.userAgentHeader, 'library-management-updater');
      final response = await request.close().timeout(timeout);
      final body = await utf8.decoder.bind(response).join().timeout(timeout);
      if (response.statusCode == 404) throw const AppUpdateException('NO_RELEASE');
      if (response.statusCode != 200) {
        throw AppUpdateException('HTTP_${response.statusCode}');
      }
      final decoded = jsonDecode(body);
      if (decoded is! Map) throw const AppUpdateException('BAD_RESPONSE');
      return AppUpdateInfo.fromGitHubRelease(
        Map<String, dynamic>.from(decoded),
        preferredAsset: assetName,
        fallbackToAnyApk: fallbackToAnyApk,
      );
    } on AppUpdateException {
      rethrow;
    } on TimeoutException catch (e) {
      throw AppUpdateException('TIMEOUT', '$e');
    } on SocketException catch (e) {
      throw AppUpdateException('OFFLINE', '$e');
    } catch (e) {
      throw AppUpdateException('NETWORK', '$e');
    } finally {
      client.close(force: true);
    }
  }

  /// تنزيل ملف APK إلى كاش التطبيق مع استدعاء التقدم (المستلم/الإجمالي).
  Future<File> downloadApk(
    AppUpdateInfo info, {
    void Function(int received, int total)? onProgress,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    if (!info.hasApk) throw const AppUpdateException('NO_APK');
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.getUrl(Uri.parse(info.downloadUrl)).timeout(timeout);
      request.headers.set(HttpHeaders.userAgentHeader, 'library-management-updater');
      final response = await request.close().timeout(timeout);
      if (response.statusCode != 200) {
        throw AppUpdateException('DOWNLOAD_${response.statusCode}');
      }
      final tempDir = await getTemporaryDirectory();
      final updatesDir = Directory('${tempDir.path}${Platform.pathSeparator}app_updates');
      if (!await updatesDir.exists()) await updatesDir.create(recursive: true);
      final safeVersion = info.version.isEmpty
          ? 'latest'
          : info.version.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');
      final file = File('${updatesDir.path}${Platform.pathSeparator}library-management-$safeVersion.apk');
      if (await file.exists()) await file.delete();
      final sink = file.openWrite();
      final total = response.contentLength > 0 ? response.contentLength : info.size;
      var received = 0;
      try {
        await for (final chunk in response.timeout(timeout)) {
          sink.add(chunk);
          received += chunk.length;
          onProgress?.call(received, total);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      if (received == 0) throw const AppUpdateException('DOWNLOAD_EMPTY');
      return file;
    } on AppUpdateException {
      rethrow;
    } on TimeoutException catch (e) {
      throw AppUpdateException('TIMEOUT', '$e');
    } on SocketException catch (e) {
      throw AppUpdateException('OFFLINE', '$e');
    } catch (e) {
      throw AppUpdateException('DOWNLOAD_FAILED', '$e');
    } finally {
      client.close(force: true);
    }
  }

  Future<bool> canInstallPackages() async {
    if (!Platform.isAndroid) return false;
    try {
      final result = await _channel.invokeMethod<bool>('canInstallPackages');
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> openInstallPermissionSettings() async {
    if (!Platform.isAndroid) return false;
    try {
      final result = await _channel.invokeMethod<bool>('openInstallPermissionSettings');
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> installApk(String path) async {
    if (!Platform.isAndroid) throw const AppUpdateException('ANDROID_ONLY');
    try {
      await _channel.invokeMethod<void>('installApk', <String, Object?>{'path': path});
    } on PlatformException catch (e) {
      throw AppUpdateException(e.code, e.message ?? '');
    } catch (e) {
      throw AppUpdateException('INSTALL_FAILED', '$e');
    }
  }
}
