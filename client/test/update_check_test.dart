import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:themeshift_client/core/models.dart';
import 'package:themeshift_client/core/strategy_sync.dart';
import 'package:themeshift_client/core/theme_shift_controller.dart';
import 'package:themeshift_client/core/update_check.dart';

import 'test_support.dart';

const _manifestUrl = 'https://updates.test/android.json';
const _mirrorUrl = 'https://mirror.test/android.json';

UpdateChecker _checker(
  FakeStrategyFetcher fetcher, {
  List<String> urls = const [_manifestUrl],
  String appVersion = '1.4.0',
  DateTime? now,
}) => UpdateChecker(
  fetcher: fetcher,
  manifestUrls: urls,
  appVersion: appVersion,
  now: () => now ?? DateTime.utc(2026, 12, 23, 1),
);

void main() {
  test('newer release is offered with download metadata', () async {
    final now = DateTime.utc(2026, 12, 23, 1);
    final fetcher = FakeStrategyFetcher()
      ..putText(_manifestUrl, updateManifestJson(version: '1.5.0'));
    final result = await _checker(fetcher, now: now).check();
    expect(result.updateAvailable, isTrue);
    expect(result.release.version, '1.5.0');
    expect(result.release.versionCode, 6);
    expect(result.release.size, 38000000);
    expect(result.release.notes, '测试版本');
    expect(result.release.publishedAt, DateTime.utc(2026, 12, 23, 8));
    expect(
      result.release.apkUrl.toString(),
      'https://github.com/mocehu/themeshift/releases/download/'
      'v1.5.0/ThemeShift-Android-1.5.0.apk',
    );
    expect(result.message, contains('发现新版本 1.5.0'));
    expect(result.checkedAt, now);
    expect(fetcher.requested.map((uri) => uri.toString()), [_manifestUrl]);
  });

  test('update mirrors are validated, capped and deduplicated', () async {
    const primary =
        'https://github.com/mocehu/themeshift/releases/download/'
        'v1.7.0/ThemeShift-Android-1.7.0.apk';
    const mirrorA = 'https://mirror-a.test/ThemeShift-Android-1.7.0.apk';
    const mirrorB = 'https://mirror-b.test/ThemeShift-Android-1.7.0.apk';
    final fetcher = FakeStrategyFetcher()
      ..putText(
        _manifestUrl,
        updateManifestJson(
          version: '1.7.0',
          mirrorUrls: const [mirrorA, mirrorA, primary, mirrorB],
        ),
      );
    final result = await _checker(fetcher).check();
    expect(result.release.mirrors.map((uri) => uri.toString()), [
      mirrorA,
      mirrorB,
    ]);
    expect(result.release.downloadUrls.map((uri) => uri.toString()), [
      primary,
      mirrorA,
      mirrorB,
    ]);
    expect(result.message, contains('下载并安装更新'));
  });

  test('current and older manifests are not offered as updates', () async {
    for (final version in ['1.4.0', '1.3.9']) {
      final fetcher = FakeStrategyFetcher()
        ..putText(_manifestUrl, updateManifestJson(version: version));
      final result = await _checker(fetcher).check();
      expect(result.updateAvailable, isFalse, reason: version);
      expect(result.release.version, version);
      expect(result.message, '当前已是最新版本（1.4.0）。');
    }
  });

  test('invalid primary manifest falls back to the mirror', () async {
    final fetcher = FakeStrategyFetcher()
      ..putText(_manifestUrl, '{not json')
      ..putText(_mirrorUrl, updateManifestJson(version: '1.6.0'));
    final result = await _checker(
      fetcher,
      urls: const [_manifestUrl, _mirrorUrl],
    ).check();
    expect(result.updateAvailable, isTrue);
    expect(result.release.version, '1.6.0');
    expect(fetcher.requested.map((uri) => uri.toString()), [
      _manifestUrl,
      _mirrorUrl,
    ]);
  });

  test('network failures on every mirror become readable errors', () async {
    final fetcher = FakeStrategyFetcher()
      ..error = const StrategySyncException('无法连接云端策略服务，请检查网络后重试。');
    await expectLater(
      _checker(fetcher, urls: const [_manifestUrl, _mirrorUrl]).check(),
      throwsA(
        isA<UpdateCheckException>().having(
          (error) => error.message,
          'message',
          '无法连接应用更新服务，请检查网络后重试。',
        ),
      ),
    );
    expect(fetcher.requested, hasLength(2));
  });

  test('invalid manifests are rejected', () async {
    final base = jsonDecode(updateManifestJson()) as Map<String, dynamic>;
    final cases = <String, Map<String, dynamic>>{
      'schema': {...base, 'schema': 2},
      'platform': {...base, 'platform': 'ios'},
      'version': {...base, 'version': 'v1.5'},
      'version_code': {...base, 'version_code': 0},
      'apk_url': {...base, 'apk_url': 'http://example.com/app.apk'},
      'sha256': {...base, 'sha256': 'abc'},
      'size': {...base, 'size': 0},
      'published_at': {...base, 'published_at': 'yesterday'},
      'notes': {...base, 'notes': 'x' * 2001},
      'apk_mirrors type': {
        ...base,
        'apk_mirrors': 'https://mirror.test/app.apk',
      },
      'apk_mirrors too many': {
        ...base,
        'apk_mirrors': [
          for (var i = 0; i < 7; i++) 'https://mirror-$i.test/app.apk',
        ],
      },
      'apk_mirrors insecure': {
        ...base,
        'apk_mirrors': ['http://mirror.test/app.apk'],
      },
      'apk_mirrors element': {
        ...base,
        'apk_mirrors': [42],
      },
    };
    for (final entry in cases.entries) {
      final fetcher = FakeStrategyFetcher()
        ..putText(_manifestUrl, jsonEncode(entry.value));
      await expectLater(
        _checker(fetcher).check(),
        throwsA(isA<UpdateCheckException>()),
        reason: entry.key,
      );
      expect(fetcher.requested, hasLength(1), reason: entry.key);
    }
  });

  test('non-https manifest addresses are rejected without fetching', () async {
    final fetcher = FakeStrategyFetcher();
    await expectLater(
      _checker(
        fetcher,
        urls: const ['http://updates.test/android.json'],
      ).check(),
      throwsA(
        isA<UpdateCheckException>().having(
          (error) => error.message,
          'message',
          '应用更新地址必须使用 HTTPS。',
        ),
      ),
    );
    expect(fetcher.requested, isEmpty);
  });

  test('default manifest mirrors point at the repository', () {
    expect(defaultUpdateManifestUrls, [
      'https://raw.githubusercontent.com/mocehu/themeshift/main/updates/android.json',
      'https://cdn.jsdelivr.net/gh/mocehu/themeshift@main/updates/android.json',
    ]);
  });

  test('controller checks for updates and opens the download page', () async {
    final temp = createTempDirectory('themeshift-update-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final gateway = FakeDeviceFileGateway(
      dataDir: Directory(p.join(temp.path, 'data')),
    );
    final fetcher = FakeStrategyFetcher()
      ..putText(
        _manifestUrl,
        updateManifestJson(version: '1.7.0', versionCode: 8),
      );
    final controller = ThemeShiftController(
      runner: DirectConversionRunner(loadMapping()),
      gateway: gateway,
      mapping: loadMapping(),
      mappingJson: loadMappingJson(),
      autoSyncStrategy: false,
      updateChecker: UpdateChecker(
        fetcher: fetcher,
        manifestUrls: const [_manifestUrl],
        appVersion: ServiceCatalog.builtIn.version,
      ),
    );
    addTearDown(controller.dispose);
    await controller.bootstrap();

    await controller.checkForUpdate();
    expect(controller.checkingUpdate, isFalse);
    expect(controller.updateMessageIsError, isFalse);
    expect(controller.updateMessage, contains('发现新版本 1.7.0'));
    expect(controller.availableUpdate?.version, '1.7.0');
    expect(controller.updateCheckedAt, isNotNull);

    expect(await controller.openUpdateDownload(), isTrue);
    expect(gateway.openedUrls, [
      'https://github.com/mocehu/themeshift/releases/download/'
          'v1.7.0/ThemeShift-Android-1.7.0.apk',
    ]);
  });

  test(
    'controller surfaces update errors and failed download launches',
    () async {
      final temp = createTempDirectory('themeshift-update-fail-');
      addTearDown(() => temp.deleteSync(recursive: true));
      final gateway = FakeDeviceFileGateway(
        dataDir: Directory(p.join(temp.path, 'data')),
      );
      final fetcher = FakeStrategyFetcher();
      final controller = ThemeShiftController(
        runner: DirectConversionRunner(loadMapping()),
        gateway: gateway,
        mapping: loadMapping(),
        mappingJson: loadMappingJson(),
        autoSyncStrategy: false,
        updateChecker: UpdateChecker(
          fetcher: fetcher,
          manifestUrls: const [_manifestUrl],
          appVersion: ServiceCatalog.builtIn.version,
        ),
      );
      addTearDown(controller.dispose);
      await controller.bootstrap();

      await controller.checkForUpdate();
      expect(controller.checkingUpdate, isFalse);
      expect(controller.updateMessageIsError, isTrue);
      expect(controller.updateMessage, '无法连接应用更新服务，请检查网络后重试。');
      expect(controller.availableUpdate, isNull);
      expect(await controller.openUpdateDownload(), isFalse);
      expect(gateway.openedUrls, isEmpty);

      fetcher.putText(
        _manifestUrl,
        updateManifestJson(version: '1.7.0', versionCode: 8),
      );
      await controller.checkForUpdate();
      expect(controller.availableUpdate, isNotNull);
      gateway.openUrlResult = false;
      expect(await controller.openUpdateDownload(), isFalse);
      expect(controller.updateMessageIsError, isTrue);
      expect(controller.updateMessage, '无法打开下载页面，请检查网络后重试。');
      expect(controller.availableUpdate, isNotNull);
    },
  );
}
