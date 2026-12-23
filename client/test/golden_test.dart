import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:path/path.dart' as p;
import 'package:themeshift_client/app.dart';
import 'package:themeshift_client/core/mapping.dart';
import 'package:themeshift_client/core/models.dart';
import 'package:themeshift_client/core/theme_shift_controller.dart';

import 'test_support.dart';

const _fontCandidates = [
  r'C:\Windows\Fonts\msyh.ttc',
  r'C:\Windows\Fonts\simhei.ttf',
];
const _goldenDir = '../../docs/screenshots';

String? _findMaterialIconFont() {
  final config = File('.dart_tool/package_config.json');
  if (!config.existsSync()) return null;
  try {
    final packages =
        (jsonDecode(config.readAsStringSync())
                as Map<String, dynamic>)['packages']
            as List<dynamic>;
    for (final package in packages.cast<Map<String, dynamic>>()) {
      if (package['name'] != 'flutter') continue;
      final rootUri = Uri.parse(package['rootUri'] as String);
      final root = rootUri.isScheme('file')
          ? rootUri.toFilePath()
          : p.normalize(p.join(config.parent.path, rootUri.path));
      final sdkRoot = p.dirname(p.dirname(root));
      final font = File(
        p.join(
          sdkRoot,
          'bin',
          'cache',
          'artifacts',
          'material_fonts',
          'materialicons-regular.otf',
        ),
      );
      return font.existsSync() ? font.path : null;
    }
  } catch (_) {
    return null;
  }
  return null;
}

/// Forui widgets draw their icons from forui_assets' bundled icon font.
/// flutter_test only registers fonts explicitly, so load it under the same
/// package-qualified family name the theme uses.
Future<void> loadForuiIconFont() async {
  final config = File('.dart_tool/package_config.json');
  if (!config.existsSync()) return;
  final packages =
      (jsonDecode(config.readAsStringSync())
              as Map<String, dynamic>)['packages']
          as List<dynamic>;
  for (final package in packages.cast<Map<String, dynamic>>()) {
    if (package['name'] != 'forui_assets') continue;
    final rootUri = Uri.parse(package['rootUri'] as String);
    final root = rootUri.isScheme('file')
        ? rootUri.toFilePath()
        : p.normalize(p.join(config.parent.path, rootUri.path));
    final file = File(p.join(root, 'assets', 'lucide.ttf'));
    if (!file.existsSync()) continue;
    final loader = FontLoader(
      'packages/forui_assets/ForuiLucideIcons',
    )..addFont(file.readAsBytes().then((value) => ByteData.sublistView(value)));
    await loader.load();
  }
}

Future<void> withShadows(Future<void> Function() body) async {
  final previous = debugDisableShadows;
  debugDisableShadows = false;
  try {
    await body();
  } finally {
    debugDisableShadows = previous;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final fontPath = _fontCandidates
      .where((path) => File(path).existsSync())
      .firstOrNull;
  final iconFontPath = _findMaterialIconFont();
  final hasFont = fontPath != null && iconFontPath != null;
  late PackageMap mapping;
  late String mappingJson;
  late Directory resultTemp;
  late ConversionResult demoResult;
  setUpAll(() async {
    if (fontPath != null && iconFontPath != null) {
      final bytes = await File(fontPath).readAsBytes();
      // Forui's stock typography uses this family; loading the test font under
      // it keeps the app on the unmodified neutral touch theme.
      final loader = FontLoader(FTypeface.defaultFontFamily)
        ..addFont(Future.value(ByteData.sublistView(bytes)));
      await loader.load();
      await loadForuiIconFont();
      final iconLoader = FontLoader('MaterialIcons')
        ..addFont(
          File(
            iconFontPath,
          ).readAsBytes().then((value) => ByteData.sublistView(value)),
        );
      await iconLoader.load();
    }
    mapping = loadMapping();
    mappingJson = loadMappingJson();
    resultTemp = createTempDirectory('themeshift-golden-result-');
    demoResult = await DirectConversionRunner(mapping).run(
      request: ConversionRequest(
        inputPath: 'test/fixtures/demo.mtz',
        outputDir: p.join(resultTemp.path, 'out'),
        workDir: p.join(resultTemp.path, 'work'),
        iconMargin: 6,
      ),
      mappingJson: mappingJson,
      onProgress: (_, _) {},
    );
  });

  tearDownAll(() {
    if (resultTemp.existsSync()) resultTemp.deleteSync(recursive: true);
  });

  Future<
    ({
      ThemeShiftController controller,
      FakeDeviceFileGateway gateway,
      ControlledConversionRunner runner,
    })
  >
  harness(WidgetTester tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final temp = createTempDirectory('themeshift-golden-');
    addTearDown(() {
      if (temp.existsSync()) temp.deleteSync(recursive: true);
    });
    final gateway = FakeDeviceFileGateway(
      dataDir: Directory(p.join(temp.path, 'data')),
      pickedFile: selectedFileFor('test/fixtures/demo.mtz'),
    );
    final runner = ControlledConversionRunner()..nextResult = demoResult;
    final controller = ThemeShiftController(
      runner: runner,
      gateway: gateway,
      mapping: mapping,
      mappingJson: mappingJson,
      autoSyncStrategy: false,
      jobIdGenerator: () => 'demo0001-0000000000000000',
      now: () => DateTime(2026, 12, 22, 16, 30),
    );
    addTearDown(controller.dispose);
    await tester.runAsync(() => controller.bootstrap());
    await tester.pumpWidget(ThemeShiftApp(controller: controller));
    await tester.pumpAndSettle();
    return (controller: controller, gateway: gateway, runner: runner);
  }

  testWidgets('golden: workbench empty, selected and options', (tester) async {
    await withShadows(() async {
      final setup = await harness(tester);
      final controller = setup.controller;
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('$_goldenDir/mobile-workbench.png'),
      );

      await tester.runAsync(() => controller.pickFile());
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('$_goldenDir/mobile-workbench-selected.png'),
      );

      await tester.ensureVisible(find.text('图标与输出'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('图标与输出'));
      await tester.pumpAndSettle();
      controller.setIconMargin(6);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('dry_run_switch')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('$_goldenDir/mobile-workbench-options.png'),
      );

      await tester.ensureVisible(find.text('主题信息'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('主题信息'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('metadata_designer')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('$_goldenDir/mobile-workbench-metadata.png'),
      );
    });
  }, skip: !hasFont);

  testWidgets('golden: running task and completed result', (tester) async {
    await withShadows(() async {
      final setup = await harness(tester);
      final controller = setup.controller;
      final runner = setup.runner;
      final completer = Completer<ConversionResult>();
      runner.completer = completer;
      await tester.runAsync(() => controller.pickFile());
      await tester.pumpAndSettle();
      controller.setIconMargin(6);
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        unawaited(controller.submitJob());
        await Future<void>.delayed(const Duration(milliseconds: 80));
      });
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('$_goldenDir/mobile-task-running.png'),
      );

      completer.complete(demoResult);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('$_goldenDir/mobile-task-result.png'),
      );

      await tester.ensureVisible(find.byKey(const Key('share_theme_button')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('$_goldenDir/mobile-task-artifacts.png'),
      );

      await tester.ensureVisible(find.byKey(const Key('task_list_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('task_list_button')));
      await _pumpUntil(
        tester,
        () =>
            controller.job == null &&
            controller.history.length == 1 &&
            find.text('最近完成的任务').evaluate().isNotEmpty,
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('$_goldenDir/mobile-task-history.png'),
      );
    });
  }, skip: !hasFont);

  testWidgets('golden: settings page', (tester) async {
    await withShadows(() async {
      final setup = await harness(tester);
      setup.controller.selectTab(2);
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('$_goldenDir/mobile-settings.png'),
      );

      await tester.ensureVisible(find.text('转换引擎与支持范围'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('转换引擎与支持范围'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('已注册平台'));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('$_goldenDir/mobile-settings-engine.png'),
      );
    });
  }, skip: !hasFont);

  testWidgets('golden: about sheet and delete confirmation', (tester) async {
    await withShadows(() async {
      final setup = await harness(tester);
      final controller = setup.controller;

      await tester.tap(find.byKey(const Key('local_info_button')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('$_goldenDir/mobile-about-sheet.png'),
      );
      await tester.tap(find.text('知道了'));
      await tester.pumpAndSettle();

      await tester.runAsync(() => controller.pickFile());
      await tester.pumpAndSettle();
      controller.setIconMargin(6);
      await tester.pumpAndSettle();
      await tester.runAsync(controller.submitJob);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('delete_job_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('delete_job_button')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('$_goldenDir/mobile-confirm-dialog.png'),
      );
    });
  }, skip: !hasFont);
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  int maxAttempts = 80,
}) async {
  for (var attempt = 0; attempt < maxAttempts; attempt++) {
    if (condition()) return;
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
  }
  await tester.pump();
}
