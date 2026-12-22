import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart' hide ZLibDecoder, ZLibEncoder;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:themeshift_client/core/conversion_runner.dart';
import 'package:themeshift_client/core/converter.dart';
import 'package:themeshift_client/core/imaging.dart';
import 'package:themeshift_client/core/mapping.dart';
import 'package:themeshift_client/core/models.dart';
import 'package:themeshift_client/core/zip_safety.dart';

import 'test_support.dart';

void main() {
  late PackageMap mapping;
  late LocalConversionEngine engine;

  setUpAll(() {
    mapping = loadMapping();
    engine = LocalConversionEngine(mapping);
  });

  Future<({ConversionResult result, Directory root, String outputDir})>
  convertFixture({
    String fixture = 'test/fixtures/browser-fixture.mtz',
    bool dryRun = false,
    int? margin,
    MetadataOverrides metadata = const MetadataOverrides(),
  }) async {
    final root = createTempDirectory('themeshift-engine-');
    addTearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });
    final outputDir = p.join(root.path, 'out');
    final result = await engine.convert(
      ConversionRequest(
        inputPath: fixture,
        outputDir: outputDir,
        workDir: p.join(root.path, 'work'),
        dryRun: dryRun,
        iconMargin: margin,
        metadata: metadata,
      ),
    );
    return (result: result, root: root, outputDir: outputDir);
  }

  test(
    'converts the browser fixture with reference statistics and structure',
    () async {
      final run = await convertFixture();
      final result = run.result;
      expect(result.meta.title, '测试主题');
      expect(result.meta.designer, '测试作者');
      expect(result.stats.mapped, 1);
      expect(result.stats.skipped, 31);
      expect(result.stats.passthrough, 2);
      expect(result.stats.dynamic, 0);
      expect(result.staticIcons, 3);
      expect(result.dynamicAssets, 0);
      expect(result.iconMargin, 10);
      expect(result.contentSize, 172);
      expect(result.validation?.ok, isTrue);
      expect(
        result.validation?.summary.first,
        '静态图标=3 动态资源=0 画布异常=0 内容区=172px 越界=0',
      );
      expect(result.warnings, ['仅转换已协商的模块；主题内其他内容不会自动复制。']);
      expect(result.artifacts, hasLength(2));
      final theme = result.artifactFor('theme')!;
      final report = result.artifactFor('report')!;
      expect(theme.filename, 'theme_honor_icons.hnt');
      expect(report.filename, 'theme_honor_icon_mapping.txt');
      expect(RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(theme.filename), isTrue);
      expect(RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(report.filename), isTrue);
      expect(File(theme.path).existsSync(), isTrue);
      expect(File(report.path).existsSync(), isTrue);
      expect(theme.size, File(theme.path).lengthSync());

      final outer = SafeZip.open(File(theme.path).readAsBytesSync());
      expect(outer.names.toList(), [
        'description.xml',
        'icons',
        'preview/icon_small.jpg',
        'preview/icon_small_1.jpg',
        'preview/preview_icons_0.jpg',
        'preview/preview_icons_1.jpg',
      ]);
      expect(
        outer.inspection.entries.every((entry) => entry.hasDosAttributes),
        isTrue,
      );
      final description = outer.read('description.xml');
      expect(description.contains(13), isFalse);
      expect(description.take(3).toList(), isNot([0xEF, 0xBB, 0xBF]));
      final text = utf8.decode(description);
      expect(text, contains('<title>测试主题</title>'));
      expect(text, contains('<designer>测试作者</designer>'));
      expect(text, contains('"extraContentFlag": "5"'));
      expect(text, contains('"briefInfo": "Icon theme for HONOR."'));

      final icons = SafeZip.open(
        outer.read('icons', maxBytes: LocalEngineLimits.maxArchiveBytes),
      );
      expect(
        icons.names.where((name) => name.endsWith('.png')).toList()..sort(),
        [
          'com.hihonor.calculator.png',
          'com.taobao.taobao.png',
          'com.tencent.mm.png',
        ],
      );
      expect(
        icons.inspection.entries.every((entry) => entry.hasDosAttributes),
        isTrue,
      );
      for (final name in icons.names.where((name) => name.endsWith('.png'))) {
        final image = decodeRgba(icons.read(name), name: name);
        expect((image.width, image.height), (192, 192), reason: name);
        expect(alphaBoundingBox(image), (
          left: 10,
          top: 10,
          right: 182,
          bottom: 182,
        ));
      }
      final previewSizes = <String, ({int width, int height})>{
        for (final spec in HonorProfile.previews)
          'preview/${spec.filename}': imageDimensions(
            outer.read('preview/${spec.filename}'),
            name: spec.filename,
          ),
      };
      expect(previewSizes['preview/icon_small.jpg'], (width: 510, height: 345));
      expect(previewSizes['preview/icon_small_1.jpg'], (
        width: 640,
        height: 640,
      ));
      expect(previewSizes['preview/preview_icons_0.jpg'], (
        width: 1080,
        height: 2160,
      ));
      expect(previewSizes['preview/preview_icons_1.jpg'], (
        width: 1080,
        height: 2160,
      ));

      final reportLines = File(report.path).readAsLinesSync();
      expect(
        reportLines,
        contains('com.miui.calculator -> com.hihonor.calculator'),
      );
      expect(reportLines, contains('third-party passthrough: 2'));
      expect(reportLines.last, '仅转换已协商的模块；主题内其他内容不会自动复制。');
    },
  );

  test('honors custom icon margin and metadata overrides', () async {
    final root = createTempDirectory('themeshift-margin-');
    addTearDown(() => root.deleteSync(recursive: true));
    final mtz = await buildMtz(
      root,
      name: 'solid.mtz',
      icons: {'com.miui.calculator': solidPng()},
    );
    final output = p.join(root.path, 'out');
    final result = await engine.convert(
      ConversionRequest(
        inputPath: mtz,
        outputDir: output,
        workDir: p.join(root.path, 'work'),
        iconMargin: 72,
        metadata: const MetadataOverrides(
          title: '新主题',
          titleEn: 'New Theme',
          designer: '测试设计师',
          version: '2.1.0',
          briefInfo: '新的简介',
          briefInfoEn: 'New brief',
        ),
      ),
    );
    expect(result.iconMargin, 72);
    expect(result.contentSize, 48);
    expect(result.validation?.ok, isTrue);
    expect(result.artifacts.first.filename, 'theme_honor_icons.hnt');
    final outer = SafeZip.open(
      File(result.artifacts.first.path).readAsBytesSync(),
    );
    final text = utf8.decode(outer.read('description.xml'));
    expect(text, contains('<title>新主题</title>'));
    expect(text, contains('<designer>测试设计师</designer>'));
    expect(text, contains('<version>2.1.0</version>'));
    expect(text, contains('<briefInfo>新的简介</briefInfo>'));
    expect(text, contains('"title": "New Theme"'));
    expect(text, contains('"briefInfo": "New brief"'));
    final icons = SafeZip.open(
      outer.read('icons', maxBytes: LocalEngineLimits.maxArchiveBytes),
    );
    final image = decodeRgba(
      icons.read('com.hihonor.calculator.png'),
      name: 'com.hihonor.calculator.png',
    );
    expect(alphaBoundingBox(image), (
      left: 72,
      top: 72,
      right: 120,
      bottom: 120,
    ));
    expect(
      result.validation?.summary.first,
      '静态图标=1 动态资源=0 画布异常=0 内容区=48px 越界=0',
    );
  });

  test(
    'export file names use an ASCII title slug when the title has one',
    () async {
      final run = await convertFixture(
        metadata: const MetadataOverrides(title: '晨光 Icons 2.0 / 样机'),
      );
      final result = run.result;
      expect(result.meta.title, '晨光 Icons 2.0 / 样机');
      expect(
        result.artifactFor('theme')!.filename,
        'Icons_2.0_honor_icons.hnt',
      );
      expect(
        result.artifactFor('report')!.filename,
        'Icons_2.0_honor_icon_mapping.txt',
      );
      expect(
        result.artifacts.every(
          (artifact) =>
              RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(artifact.filename) &&
              File(artifact.path).existsSync(),
        ),
        isTrue,
      );
    },
  );

  test('maps dynamic assets and duplicate source packages', () async {
    final run = await convertFixture(
      fixture: 'test/fixtures/demo.mtz',
      margin: 6,
    );
    final result = run.result;
    expect(result.stats.mapped, 8);
    expect(result.stats.skipped, 24);
    expect(result.stats.passthrough, 5);
    expect(result.stats.dynamic, 2);
    expect(result.staticIcons, 13);
    expect(result.dynamicAssets, 2);
    expect(result.iconMargin, 6);
    expect(result.contentSize, 180);
    expect(result.warnings, hasLength(2));
    expect(result.validation?.ok, isTrue);
    final outer = SafeZip.open(
      File(result.artifactFor('theme')!.path).readAsBytesSync(),
    );
    final icons = SafeZip.open(
      outer.read('icons', maxBytes: LocalEngineLimits.maxArchiveBytes),
    );
    final names = icons.names.toList();
    expect(names, contains('com.hihonor.music.png'));
    expect(names, contains('com.hihonor.cloudmusic.png'));
    expect(names, contains('com.honor.browser.png'));
    expect(names, isNot(contains('com.miui.browser.png')));
    expect(names, contains('com.xiaomi.smarthome.png'));
    expect(names, contains('com.hihonor.photos.png'));
    expect(names, contains('com.example.square.png'));
    expect(
      names,
      contains('dynamic_icons/com.android.calendar/ic_calendar_background.png'),
    );
    expect(
      names,
      contains(
        'dynamic_icons/com.hihonor.android.totemweather/ic_weather_background.png',
      ),
    );
    expect(
      names,
      isNot(contains('dynamic_icons/com.example.unused/unused.png')),
    );
    expect(
      File(result.artifactFor('report')!.path).readAsStringSync(),
      contains(
        'dynamic com.android.calendar/icon_bg.png -> com.android.calendar/ic_calendar_background.png',
      ),
    );
  });

  test('dry run returns stats without writing artifacts', () async {
    final run = await convertFixture(dryRun: true, margin: 12);
    final result = run.result;
    expect(result.dryRun, isTrue);
    expect(result.validation, isNull);
    expect(result.artifacts, isEmpty);
    expect(result.staticIcons, 3);
    expect(result.stats.mapped, 1);
    expect(result.iconMargin, 12);
    expect(result.warnings.last, '分析模式不构建目标包，尚未执行目标图像归一化与输出自检。');
    final files = Directory(run.outputDir).listSync();
    expect(files, isEmpty);
  });

  test('dry run still validates the icon margin', () async {
    await expectLater(
      convertFixture(dryRun: true, margin: 73),
      throwsA(
        isA<ConversionException>().having(
          (error) => error.message,
          'message',
          contains('0–72'),
        ),
      ),
    );
  });

  test('a publication preflight failure preserves existing outputs', () async {
    final first = await convertFixture();
    final outputDir = Directory(first.outputDir);
    final themeArtifact = first.result.artifactFor('theme')!;
    final reportArtifact = first.result.artifactFor('report')!;
    final oldThemeBytes = File(themeArtifact.path).readAsBytesSync();
    File(reportArtifact.path).deleteSync();
    Directory(reportArtifact.path).createSync();

    await expectLater(
      engine.convert(
        ConversionRequest(
          inputPath: 'test/fixtures/browser-fixture.mtz',
          outputDir: first.outputDir,
          workDir: p.join(first.root.path, 'work-second'),
        ),
      ),
      throwsA(
        isA<ConversionException>().having(
          (error) => error.code,
          'code',
          'storage_error',
        ),
      ),
    );

    expect(File(themeArtifact.path).readAsBytesSync(), oldThemeBytes);
    expect(Directory(reportArtifact.path).existsSync(), isTrue);
    expect(
      outputDir.listSync().where(
        (entity) => p.basename(entity.path).startsWith('.themeshift-'),
      ),
      isEmpty,
    );
  });

  test(
    'accepts an icons directory and falls back to scanning non-standard layouts',
    () async {
      final root = createTempDirectory('themeshift-layout-');
      addTearDown(() => root.deleteSync(recursive: true));
      final directoryMtz = await buildMtz(
        root,
        name: 'directory.mtz',
        nestedIcons: false,
      );
      final directoryResult = await engine.convert(
        ConversionRequest(
          inputPath: directoryMtz,
          outputDir: p.join(root.path, 'out-directory'),
          workDir: p.join(root.path, 'work-directory'),
        ),
      );
      expect(directoryResult.staticIcons, 3);
      expect(directoryResult.validation?.ok, isTrue);

      final customMtz = await buildMtz(
        root,
        name: 'custom.mtz',
        iconPrefix: 'assets/custom-icons',
        icons: {'com.example.notes': solidPng()},
      );
      final customResult = await engine.convert(
        ConversionRequest(
          inputPath: customMtz,
          outputDir: p.join(root.path, 'out-custom'),
          workDir: p.join(root.path, 'work-custom'),
        ),
      );
      expect(customResult.staticIcons, 1);
      expect(customResult.stats.passthrough, 1);
      expect(customResult.validation?.ok, isTrue);
    },
  );

  test(
    'rejects bad extensions, corrupt containers, unsafe paths and bad margins',
    () async {
      final root = createTempDirectory('themeshift-errors-');
      addTearDown(() => root.deleteSync(recursive: true));
      Future<ConversionException> errorFor(
        String inputPath, {
        int? margin,
        MetadataOverrides metadata = const MetadataOverrides(),
      }) async {
        try {
          await engine.convert(
            ConversionRequest(
              inputPath: inputPath,
              outputDir: p.join(root.path, 'out'),
              workDir: p.join(root.path, 'work'),
              iconMargin: margin,
              metadata: metadata,
            ),
          );
        } on ConversionException catch (error) {
          return error;
        }
        fail('expected ConversionException');
      }

      final wrongExtension = File(p.join(root.path, 'theme.zip'))
        ..writeAsBytesSync(solidPng());
      expect((await errorFor(wrongExtension.path)).code, 'invalid_request');

      final empty = File(p.join(root.path, 'empty.mtz'))..writeAsBytesSync([]);
      expect((await errorFor(empty.path)).code, 'invalid_request');

      final corrupt = File(p.join(root.path, 'corrupt.mtz'))
        ..writeAsStringSync('not a zip');
      final corruptError = await errorFor(corrupt.path);
      expect(corruptError.code, 'source_format');
      expect(corruptError.message, contains('ZIP 容器签名'));

      final unsafeArchive = Archive()
        ..add(ArchiveFile.bytes('description.xml', utf8.encode('<theme/>')))
        ..add(ArchiveFile.bytes('../escape.png', solidPng()));
      final unsafePath = p.join(root.path, 'unsafe.mtz');
      File(
        unsafePath,
      ).writeAsBytesSync(ZipEncoder().encodeBytes(unsafeArchive));
      final unsafeError = await errorFor(unsafePath);
      expect(unsafeError.code, 'source_format');
      expect(unsafeError.message, contains('不安全或已损坏'));

      final valid = await buildMtz(root, name: 'valid.mtz');
      final marginError = await errorFor(valid, margin: 73);
      expect(marginError.code, 'invalid_request');
      expect(marginError.message, contains('0–72'));

      final metadataError = await errorFor(
        valid,
        metadata: const MetadataOverrides(title: 'bad\u0001title'),
      );
      expect(metadataError.code, 'invalid_request');
      expect(metadataError.message, contains('XML 不允许的控制字符'));
    },
  );

  test('produces deterministic theme and report bytes', () async {
    final first = await convertFixture();
    final second = await convertFixture();
    final firstTheme = File(
      first.result.artifactFor('theme')!.path,
    ).readAsBytesSync();
    final secondTheme = File(
      second.result.artifactFor('theme')!.path,
    ).readAsBytesSync();
    expect(firstTheme, secondTheme);
    final firstReport = File(
      first.result.artifactFor('report')!.path,
    ).readAsBytesSync();
    final secondReport = File(
      second.result.artifactFor('report')!.path,
    ).readAsBytesSync();
    expect(firstReport, secondReport);
    expect(Uint8List.fromList(firstTheme), Uint8List.fromList(secondTheme));
  });

  test(
    'isolate runner performs the conversion off the caller isolate',
    () async {
      final root = createTempDirectory('themeshift-isolate-');
      addTearDown(() => root.deleteSync(recursive: true));
      final events = <(int, String)>[];
      final result = await const IsolateConversionRunner().run(
        request: ConversionRequest(
          inputPath: 'test/fixtures/browser-fixture.mtz',
          outputDir: p.join(root.path, 'out'),
          workDir: p.join(root.path, 'work'),
        ),
        mappingJson: loadMappingJson(),
        onProgress: (percent, stage) => events.add((percent, stage)),
      );
      expect(result.validation?.ok, isTrue);
      expect(result.staticIcons, 3);
      expect(result.stats.mapped, 1);
      expect(result.artifacts, hasLength(2));
      expect(events.first, (8, '读取源主题 (Xiaomi / MIUI)'));
      expect(events.last, (100, '转换完成'));
      expect(
        result.artifacts.every((artifact) => File(artifact.path).existsSync()),
        isTrue,
      );
    },
  );
}
