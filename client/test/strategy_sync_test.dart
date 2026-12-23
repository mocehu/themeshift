import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:themeshift_client/core/models.dart';
import 'package:themeshift_client/core/strategy_sync.dart';
import 'package:themeshift_client/core/theme_shift_controller.dart';

import 'test_support.dart';

const _manifestUrl = 'https://strategy.test/manifest.json';

FakeStrategyFetcher _serve(
  String version,
  String strategyJson, {
  String manifestUrl = _manifestUrl,
  String url = 'xiaomi_to_honor.json',
  String minAppVersion = '1.3.0',
}) {
  final fetcher = FakeStrategyFetcher();
  fetcher.putText(
    manifestUrl,
    strategyManifestJson(
      version: version,
      strategyJson: strategyJson,
      url: url,
      minAppVersion: minAppVersion,
    ),
  );
  final resolved = Uri.parse(manifestUrl).resolve(url).toString();
  fetcher.putText(resolved, strategyJson);
  return fetcher;
}

void main() {
  test('bundled strategy snapshot and version ordering', () {
    final json = loadMappingJson();
    final snapshot = bundledStrategySnapshot(json);
    expect(snapshot.id, strategyId);
    expect(snapshot.version, '2026.12.23.1');
    expect(snapshot.origin, StrategyOrigin.bundled);
    expect(snapshot.sha256, sha256Hex(utf8.encode(json)));
    expect(
      parseStrategyDocument(
        json,
        expectedVersion: snapshot.version,
      ).mapping.source,
      'xiaomi',
    );
    expect(compareStrategyVersions('2026.12.23.1', '2026.12.23.1'), 0);
    expect(
      compareStrategyVersions('2026.12.23.10', '2026.12.23.2'),
      greaterThan(0),
    );
    expect(
      compareStrategyVersions('2026.12.24', '2026.12.23.9'),
      greaterThan(0),
    );
    expect(compareStrategyVersions('2026.12.23', '2026.12.23.1'), lessThan(0));
  });

  test('strategy documents reject wrong ids, versions and mappings', () {
    final json = loadMappingJson();
    final data = (jsonDecode(json) as Map).cast<String, Object?>();

    expect(
      () => parseStrategyDocument('not json'),
      throwsA(
        isA<StrategySyncException>().having(
          (error) => error.message,
          'message',
          contains('JSON'),
        ),
      ),
    );

    final wrongId = {...data, 'strategy_id': 'other_platform'};
    expect(
      () => parseStrategyDocument(jsonEncode(wrongId)),
      throwsA(
        isA<StrategySyncException>().having(
          (error) => error.message,
          'message',
          contains('标识'),
        ),
      ),
    );

    expect(
      () => parseStrategyDocument(json, expectedVersion: '2026.12.23.2'),
      throwsA(
        isA<StrategySyncException>().having(
          (error) => error.message,
          'message',
          contains('版本与清单不一致'),
        ),
      ),
    );

    final wrongDirection = {...data, 'target': 'huawei'};
    expect(
      () => parseStrategyDocument(jsonEncode(wrongDirection)),
      throwsA(
        isA<StrategySyncException>().having(
          (error) => error.message,
          'message',
          contains('移植方向'),
        ),
      ),
    );

    final brokenMap = {...data, 'system_app_map': 'not a map'};
    expect(
      () => parseStrategyDocument(jsonEncode(brokenMap)),
      throwsA(
        isA<StrategySyncException>().having(
          (error) => error.message,
          'message',
          contains('云端策略内容无效'),
        ),
      ),
    );

    final unsupported = {...data, 'schema': 2};
    expect(
      () => parseStrategyDocument(jsonEncode(unsupported)),
      throwsA(isA<StrategySyncException>()),
    );
  });

  test(
    'newer cloud strategy is verified, cached and can be read back',
    () async {
      final temp = createTempDirectory('themeshift-strategy-');
      addTearDown(() => temp.deleteSync(recursive: true));
      final current = bundledStrategySnapshot(loadMappingJson());
      final nextJson = strategyJsonWithVersion(
        '2026.12.24.1',
        appMap: {
          'com.hihonor.newapp': ['com.miui.newapp'],
        },
      );
      final fetcher = _serve('2026.12.24.1', nextJson);
      final checkedAt = DateTime.utc(2026, 12, 23, 12);
      final service = StrategySyncService(
        fetcher: fetcher,
        manifestUrls: [_manifestUrl],
        appVersion: '1.3.0',
        now: () => checkedAt,
      );

      final result = await service.sync(dataDir: temp, current: current);
      expect(result.updated, isTrue);
      expect(result.checkedAt, checkedAt);
      expect(result.snapshot?.version, '2026.12.24.1');
      expect(result.snapshot?.origin, StrategyOrigin.cloud);
      expect(result.message, contains('下一个任务起生效'));
      expect(fetcher.requested.map((uri) => uri.toString()), [
        _manifestUrl,
        'https://strategy.test/xiaomi_to_honor.json',
      ]);
      expect(
        await File(
          p.join(temp.path, 'strategy', 'active_strategy.json'),
        ).exists(),
        isTrue,
      );

      final cached = await service.readCache(temp);
      expect(cached, isNotNull);
      expect(cached!.version, '2026.12.24.1');
      expect(cached.origin, StrategyOrigin.cache);
      expect(cached.sha256, sha256Hex(utf8.encode(nextJson)));
      expect(cached.fetchedAt, checkedAt);
      final mapping = parseStrategyDocument(
        cached.json,
        expectedVersion: cached.version,
      ).mapping;
      expect(mapping.systemAppMap['com.hihonor.newapp'], ['com.miui.newapp']);
    },
  );

  test(
    'up-to-date strategy does not download or rewrite the payload',
    () async {
      final temp = createTempDirectory('themeshift-strategy-');
      addTearDown(() => temp.deleteSync(recursive: true));
      final json = loadMappingJson();
      final fetcher = _serve('2026.12.23.1', json);
      final service = StrategySyncService(
        fetcher: fetcher,
        manifestUrls: [_manifestUrl],
      );

      final result = await service.sync(
        dataDir: temp,
        current: bundledStrategySnapshot(json),
      );
      expect(result.updated, isFalse);
      expect(result.snapshot, isNull);
      expect(result.message, '当前已是最新策略（2026.12.23.1）。');
      expect(fetcher.requested, hasLength(1));
      expect(await service.readCache(temp), isNull);
    },
  );

  test('tampered strategy is rejected and nothing is cached', () async {
    final temp = createTempDirectory('themeshift-strategy-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final json = strategyJsonWithVersion('2026.12.24.1');
    final fetcher = _serve('2026.12.24.1', json);
    fetcher.putText(
      'https://strategy.test/xiaomi_to_honor.json',
      json.replaceFirst('"source":"xiaomi"', '"source":"Xiaomi"'),
    );
    final service = StrategySyncService(
      fetcher: fetcher,
      manifestUrls: [_manifestUrl],
    );

    await expectLater(
      service.sync(
        dataDir: temp,
        current: bundledStrategySnapshot(loadMappingJson()),
      ),
      throwsA(
        isA<StrategySyncException>().having(
          (error) => error.message,
          'message',
          '云端策略文件校验失败，已保留当前策略。',
        ),
      ),
    );
    expect(await service.readCache(temp), isNull);
  });

  test('mirror is used when the primary manifest is invalid', () async {
    final temp = createTempDirectory('themeshift-strategy-');
    addTearDown(() => temp.deleteSync(recursive: true));
    const mirror = 'https://mirror.test/manifest.json';
    final json = strategyJsonWithVersion('2026.12.25.1');
    final fetcher = FakeStrategyFetcher();
    fetcher.putText(_manifestUrl, 'not json');
    fetcher.putText(
      mirror,
      strategyManifestJson(version: '2026.12.25.1', strategyJson: json),
    );
    fetcher.putText('https://mirror.test/xiaomi_to_honor.json', json);
    final service = StrategySyncService(
      fetcher: fetcher,
      manifestUrls: [_manifestUrl, mirror],
    );

    final result = await service.sync(
      dataDir: temp,
      current: bundledStrategySnapshot(loadMappingJson()),
    );
    expect(result.updated, isTrue);
    expect(result.snapshot?.version, '2026.12.25.1');
    expect(fetcher.requested.map((uri) => uri.toString()), [
      _manifestUrl,
      mirror,
      'https://mirror.test/xiaomi_to_honor.json',
    ]);
  });

  test('strategy requiring a newer app is not installed', () async {
    final temp = createTempDirectory('themeshift-strategy-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final json = strategyJsonWithVersion('2026.12.24.1');
    final fetcher = _serve('2026.12.24.1', json, minAppVersion: '2.0.0');
    final service = StrategySyncService(
      fetcher: fetcher,
      manifestUrls: [_manifestUrl],
      appVersion: '1.3.0',
    );

    final result = await service.sync(
      dataDir: temp,
      current: bundledStrategySnapshot(loadMappingJson()),
    );
    expect(result.updated, isFalse);
    expect(result.snapshot, isNull);
    expect(result.message, contains('ThemeShift 2.0.0 或更高版本'));
    expect(fetcher.requested, hasLength(1));
  });

  test('same version with a different digest is rejected', () async {
    final temp = createTempDirectory('themeshift-strategy-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final json = strategyJsonWithVersion('2026.12.23.1');
    final fetcher = _serve('2026.12.23.1', json);
    final service = StrategySyncService(
      fetcher: fetcher,
      manifestUrls: [_manifestUrl],
    );

    await expectLater(
      service.sync(
        dataDir: temp,
        current: bundledStrategySnapshot(loadMappingJson()),
      ),
      throwsA(
        isA<StrategySyncException>().having(
          (error) => error.message,
          'message',
          contains('校验值不同'),
        ),
      ),
    );
    expect(fetcher.requested, hasLength(1));
  });

  test('older cloud strategy never downgrades the current one', () async {
    final temp = createTempDirectory('themeshift-strategy-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final json = strategyJsonWithVersion('2026.12.22.1');
    final fetcher = _serve('2026.12.22.1', json);
    final service = StrategySyncService(
      fetcher: fetcher,
      manifestUrls: [_manifestUrl],
    );

    final result = await service.sync(
      dataDir: temp,
      current: bundledStrategySnapshot(loadMappingJson()),
    );
    expect(result.updated, isFalse);
    expect(result.message, contains('已比云端版本'));
    expect(fetcher.requested, hasLength(1));
  });

  test('invalid cached metadata falls back to the bundled strategy', () async {
    final temp = createTempDirectory('themeshift-strategy-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final json = strategyJsonWithVersion('2026.12.24.1');
    final service = StrategySyncService(
      fetcher: _serve('2026.12.24.1', json),
      manifestUrls: [_manifestUrl],
    );
    await service.sync(
      dataDir: temp,
      current: bundledStrategySnapshot(loadMappingJson()),
    );
    expect(await service.readCache(temp), isNotNull);

    final metaFile = File(p.join(temp.path, 'strategy', 'active_meta.json'));
    final meta = (jsonDecode(await metaFile.readAsString()) as Map)
        .cast<String, Object?>();
    await metaFile.writeAsString(jsonEncode({...meta, 'sha256': '0' * 64}));
    expect(await service.readCache(temp), isNull);
  });

  test('controller applies a synced strategy for later jobs only', () async {
    final temp = createTempDirectory('themeshift-strategy-controller-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final mapping = loadMapping();
    final json = loadMappingJson();
    final nextJson = strategyJsonWithVersion(
      '2026.12.26.1',
      appMap: {
        'com.hihonor.demo': ['com.miui.demo'],
      },
    );
    final gateway = FakeDeviceFileGateway(
      dataDir: Directory(p.join(temp.path, 'data')),
    );
    final controller = ThemeShiftController(
      runner: DirectConversionRunner(mapping),
      gateway: gateway,
      mapping: mapping,
      mappingJson: json,
      autoSyncStrategy: false,
      strategySync: StrategySyncService(
        fetcher: _serve('2026.12.26.1', nextJson),
        manifestUrls: [_manifestUrl],
        appVersion: ServiceCatalog.builtIn.version,
      ),
    );
    addTearDown(controller.dispose);
    await controller.bootstrap();
    expect(controller.strategy.version, '2026.12.23.1');
    expect(controller.strategy.origin, StrategyOrigin.bundled);

    await controller.syncStrategy();
    expect(controller.checkingStrategy, isFalse);
    expect(controller.strategyMessageIsError, isFalse);
    expect(controller.strategyMessage, contains('2026.12.26.1'));
    expect(controller.strategy.origin, StrategyOrigin.cloud);
    expect(controller.strategy.version, '2026.12.26.1');
    expect(controller.mapping.systemAppMap['com.hihonor.demo'], [
      'com.miui.demo',
    ]);
    expect(controller.mappingJson, nextJson);
  });

  test('controller keeps its strategy when sync fails', () async {
    final temp = createTempDirectory('themeshift-strategy-controller-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final mapping = loadMapping();
    final json = loadMappingJson();
    final gateway = FakeDeviceFileGateway(
      dataDir: Directory(p.join(temp.path, 'data')),
    );
    final fetcher = FakeStrategyFetcher();
    final controller = ThemeShiftController(
      runner: DirectConversionRunner(mapping),
      gateway: gateway,
      mapping: mapping,
      mappingJson: json,
      autoSyncStrategy: false,
      strategySync: StrategySyncService(
        fetcher: fetcher,
        manifestUrls: [_manifestUrl],
      ),
    );
    addTearDown(controller.dispose);
    await controller.bootstrap();
    await controller.syncStrategy();
    expect(controller.strategyMessageIsError, isTrue);
    expect(controller.strategyMessage, '无法连接云端策略服务，请检查网络后重试。');
    expect(controller.strategy.version, '2026.12.23.1');
    expect(controller.strategy.origin, StrategyOrigin.bundled);
    expect(controller.mappingJson, json);
    expect(controller.mapping, same(mapping));
  });

  test(
    'bootstrap restores the cached strategy before using the cloud',
    () async {
      final temp = createTempDirectory('themeshift-strategy-cache-');
      addTearDown(() => temp.deleteSync(recursive: true));
      final mapping = loadMapping();
      final json = loadMappingJson();
      final nextJson = strategyJsonWithVersion(
        '2026.12.27.1',
        appMap: {
          'com.hihonor.cached': ['com.miui.cached'],
        },
      );
      final seed = StrategySyncService(
        fetcher: _serve('2026.12.27.1', nextJson),
        manifestUrls: [_manifestUrl],
      );
      await seed.sync(dataDir: temp, current: bundledStrategySnapshot(json));

      final gateway = FakeDeviceFileGateway(dataDir: temp);
      final controller = ThemeShiftController(
        runner: DirectConversionRunner(mapping),
        gateway: gateway,
        mapping: mapping,
        mappingJson: json,
        autoSyncStrategy: false,
        strategySync: StrategySyncService(
          fetcher: FakeStrategyFetcher(),
          manifestUrls: [_manifestUrl],
        ),
      );
      addTearDown(controller.dispose);
      await controller.bootstrap();
      expect(controller.strategy.origin, StrategyOrigin.cache);
      expect(controller.strategy.version, '2026.12.27.1');
      expect(controller.mappingJson, nextJson);
      expect(controller.mapping.systemAppMap['com.hihonor.cached'], [
        'com.miui.cached',
      ]);
    },
  );

  test('bootstrap automatically checks the cloud strategy', () async {
    final temp = createTempDirectory('themeshift-strategy-auto-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final mapping = loadMapping();
    final json = loadMappingJson();
    final nextJson = strategyJsonWithVersion('2026.12.28.1');
    final gateway = FakeDeviceFileGateway(
      dataDir: Directory(p.join(temp.path, 'data')),
    );
    final fetcher = _serve('2026.12.28.1', nextJson);
    final controller = ThemeShiftController(
      runner: DirectConversionRunner(mapping),
      gateway: gateway,
      mapping: mapping,
      mappingJson: json,
      strategySync: StrategySyncService(
        fetcher: fetcher,
        manifestUrls: [_manifestUrl],
        appVersion: ServiceCatalog.builtIn.version,
      ),
    );
    addTearDown(controller.dispose);
    await controller.bootstrap();
    for (
      var i = 0;
      i < 100 && controller.strategy.version != '2026.12.28.1';
      i++
    ) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(controller.bootstrapping, isFalse);
    expect(controller.strategy.version, '2026.12.28.1');
    expect(controller.strategy.origin, StrategyOrigin.cloud);
    expect(controller.checkingStrategy, isFalse);
    expect(fetcher.requested, isNotEmpty);
  });
}
