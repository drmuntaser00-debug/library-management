import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/services/update/app_update_service.dart';

void main() {
  group('compareVersions', () {
    test('orders plain semantic versions', () {
      expect(compareVersions('1.0.0', '1.0.0'), 0);
      expect(compareVersions('1.0.1', '1.0.0'), 1);
      expect(compareVersions('1.0.0', '1.0.1'), -1);
      expect(compareVersions('2.3.0', '2.10.0'), -1);
      expect(compareVersions('2.10.0', '2.3.0'), 1);
      expect(compareVersions('1.0', '1.0.0'), 0);
    });

    test('ignores a leading v and build metadata', () {
      expect(compareVersions('v1.2.0', '1.2.0'), 0);
      expect(compareVersions('1.2.0+5', '1.2.0'), 0);
      expect(compareVersions('v1.3.0+1', '1.2.0+9'), 1);
      expect(compareVersions('2.3.0+5', 'v1.0.0'), 1);
    });

    test('ranks pre-releases below the final release', () {
      expect(compareVersions('1.0.0-beta', '1.0.0'), -1);
      expect(compareVersions('1.0.0', '1.0.0-rc.1'), 1);
      expect(compareVersions('1.0.0-beta.2', '1.0.0-beta.10'), -1);
      expect(compareVersions('1.0.0-alpha', '1.0.0-beta'), -1);
      expect(compareVersions('1.0.0-alpha.1', '1.0.0-alpha'), 1);
    });

    test('numeric pre-release identifiers rank below text ones', () {
      expect(compareVersions('1.0.0-1', '1.0.0-alpha'), -1);
    });
  });

  group('AppUpdateInfo.fromGitHubRelease', () {
    test('picks the preferred apk asset and keeps notes', () {
      final info = AppUpdateInfo.fromGitHubRelease(<String, dynamic>{
        'tag_name': 'v1.2.0',
        'body': 'اصلاحات جديدة',
        'html_url': 'https://github.com/x/y/releases/tag/v1.2.0',
        'published_at': '2026-12-24T10:00:00Z',
        'assets': <dynamic>[
          <String, dynamic>{
            'name': 'source.zip',
            'browser_download_url': 'https://example.com/source.zip',
            'size': 10,
          },
          <String, dynamic>{
            'name': 'library-management.apk',
            'browser_download_url': 'https://example.com/library-management.apk',
            'size': 4200,
          },
        ],
      });
      expect(info.tagName, 'v1.2.0');
      expect(info.version, '1.2.0');
      expect(info.notes, 'اصلاحات جديدة');
      expect(info.downloadUrl, 'https://example.com/library-management.apk');
      expect(info.assetName, 'library-management.apk');
      expect(info.size, 4200);
      expect(info.hasApk, isTrue);
      expect(info.isNewerThan('1.1.9'), isTrue);
      expect(info.isNewerThan('1.2.0'), isFalse);
      expect(info.publishedAt, DateTime.utc(2026, 12, 24, 10));
    });

    test('falls back to any apk asset and handles a release without apk', () {
      final withOtherApk = AppUpdateInfo.fromGitHubRelease(<String, dynamic>{
        'tag_name': 'v2.0.0',
        'assets': <dynamic>[
          <String, dynamic>{
            'name': 'other.apk',
            'browser_download_url': 'https://example.com/other.apk',
          },
        ],
      });
      expect(withOtherApk.downloadUrl, 'https://example.com/other.apk');
      expect(withOtherApk.assetName, 'other.apk');

      final withoutApk = AppUpdateInfo.fromGitHubRelease(<String, dynamic>{
        'tag_name': 'v2.0.1',
        'assets': <dynamic>[
          <String, dynamic>{'name': 'notes.txt', 'browser_download_url': 'https://example.com/n.txt'},
        ],
      });
      expect(withoutApk.hasApk, isFalse);
      expect(withoutApk.version, '2.0.1');
    });

    test('official app never falls back to the network-server apk', () {
      final info = AppUpdateInfo.fromGitHubRelease(<String, dynamic>{
        'tag_name': 'v2.5.0',
        'assets': <dynamic>[
          <String, dynamic>{
            'name': 'library-management-server.apk',
            'browser_download_url': 'https://example.com/library-management-server.apk',
          },
          <String, dynamic>{
            'name': 'other-build.apk',
            'browser_download_url': 'https://example.com/other-build.apk',
          },
        ],
      });
      expect(info.downloadUrl, 'https://example.com/other-build.apk');
      expect(info.assetName, 'other-build.apk');
    });

    test('official app picks its own apk even when the server apk comes first', () {
      final info = AppUpdateInfo.fromGitHubRelease(<String, dynamic>{
        'tag_name': 'v2.5.0',
        'assets': <dynamic>[
          <String, dynamic>{
            'name': 'library-management-server.apk',
            'browser_download_url': 'https://example.com/library-management-server.apk',
          },
          <String, dynamic>{
            'name': 'library-management.apk',
            'browser_download_url': 'https://example.com/library-management.apk',
          },
        ],
      });
      expect(info.assetName, 'library-management.apk');
      expect(info.downloadUrl, 'https://example.com/library-management.apk');
    });

    test('network-server app picks only its own apk and never falls back', () {
      final withServer = AppUpdateInfo.fromGitHubRelease(
        <String, dynamic>{
          'tag_name': 'v2.5.0',
          'assets': <dynamic>[
            <String, dynamic>{
              'name': 'library-management.apk',
              'browser_download_url': 'https://example.com/library-management.apk',
            },
            <String, dynamic>{
              'name': 'library-management-server.apk',
              'browser_download_url': 'https://example.com/library-management-server.apk',
            },
          ],
        },
        preferredAsset: AppUpdateService.serverAssetName,
        fallbackToAnyApk: false,
      );
      expect(withServer.assetName, 'library-management-server.apk');
      expect(withServer.downloadUrl, 'https://example.com/library-management-server.apk');

      final officialOnly = AppUpdateInfo.fromGitHubRelease(
        <String, dynamic>{
          'tag_name': 'v2.5.0',
          'assets': <dynamic>[
            <String, dynamic>{
              'name': 'library-management.apk',
              'browser_download_url': 'https://example.com/library-management.apk',
            },
          ],
        },
        preferredAsset: AppUpdateService.serverAssetName,
        fallbackToAnyApk: false,
      );
      expect(officialOnly.hasApk, isFalse);
      expect(officialOnly.downloadUrl, isEmpty);
    });
  });
}
