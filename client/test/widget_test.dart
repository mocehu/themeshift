import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:path/path.dart' as p;
import 'package:themeshift_client/app.dart';
import 'package:themeshift_client/core/mapping.dart';
import 'package:themeshift_client/core/models.dart';
import 'package:themeshift_client/core/strategy_sync.dart';
import 'package:themeshift_client/core/theme_shift_controller.dart';
import 'package:themeshift_client/core/update_check.dart';
import 'package:themeshift_client/core/update_download.dart';

import 'test_support.dart';

Future<String?> loadTestFont() async {
  const path = r'C:\Windows\Fonts\simhei.ttf';
  if (!File(path).existsSync()) return null;
  final bytes = await File(path).readAsBytes();
  // Register the deterministic test font under the family Forui's stock
  // typography uses, so no app-side theme override is needed for tests.
  final loader = FontLoader(FTypeface.defaultFontFamily)
    ..addFont(Future.value(ByteData.sublistView(bytes)));
  await loader.load();
  return FTypeface.defaultFontFamily;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late PackageMap mapping;
  late String mappingJson;
  late Directory resultTemp;
  late ConversionResult demoResult;

  setUpAll(() async {
    await loadTestFont();
    mapping = loadMapping();
    mappingJson = loadMappingJson();
    resultTemp = createTempDirectory('themeshift-widget-result-');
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
      Directory temp,
    })
  >
  createHarness(
    WidgetTester tester, {
    bool pickDemo = true,
    ControlledConversionRunner? runner,
    StrategySyncService? strategySync,
    bool autoSyncStrategy = false,
    UpdateChecker? updateChecker,
    UpdateDownloader? updateDownloader,
  }) async {
    final temp = createTempDirectory('themeshift-widget-');
    addTearDown(() {
      if (temp.existsSync()) temp.deleteSync(recursive: true);
    });
    final gateway = FakeDeviceFileGateway(
      dataDir: Directory(p.join(temp.path, 'data')),
      pickedFile: pickDemo ? selectedFileFor('test/fixtures/demo.mtz') : null,
    );
    final controller = ThemeShiftController(
      runner: runner ?? (ControlledConversionRunner()..nextResult = demoResult),
      gateway: gateway,
      mapping: mapping,
      mappingJson: mappingJson,
      strategySync: strategySync,
      autoSyncStrategy: autoSyncStrategy,
      updateChecker: updateChecker,
      updateDownloader: updateDownloader,
    );
    addTearDown(controller.dispose);
    await tester.runAsync(() => controller.bootstrap());
    return (controller: controller, gateway: gateway, temp: temp);
  }

  Future<void> setPhoneSize(
    WidgetTester tester, {
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<void> pickAndSubmitDemo(
    WidgetTester tester,
    ThemeShiftController controller,
  ) async {
    await tester.runAsync(() => controller.pickFile());
    await tester.pumpAndSettle();
    await tester.runAsync(() => controller.submitJob());
    await tester.pumpAndSettle();
  }

  testWidgets('workbench starts from a single page and shows the local result', (
    tester,
  ) async {
    await setPhoneSize(tester);
    final harness = await createHarness(tester);
    final controller = harness.controller;
    await tester.pumpWidget(ThemeShiftApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('图标移植'), findsOneWidget);
    expect(find.text('选择小米主题文件'), findsOneWidget);
    expect(find.byKey(const Key('pick_file_button')), findsOneWidget);
    // Advanced options and the primary action only appear after a file is ready.
    expect(find.byKey(const Key('submit_job_button')), findsNothing);
    expect(find.text('图标与输出'), findsNothing);
    expect(find.byKey(const Key('next_step_button')), findsNothing);

    await tester.tap(find.byKey(const Key('pick_file_button')));
    await _pumpUntil(
      tester,
      () =>
          !controller.checkingFile &&
          controller.selectedFile != null &&
          find.byKey(const Key('selected_file_card')).evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('selected_file_card')), findsOneWidget);
    expect(find.text('demo.mtz'), findsOneWidget);
    expect(find.textContaining('· 已就绪'), findsOneWidget);
    expect(find.textContaining('→ HONOR'), findsOneWidget);
    expect(find.byKey(const Key('source_select')), findsNothing);
    expect(find.byKey(const Key('target_select')), findsNothing);
    // Collapsed accordion children stay mounted but are not tappable.
    expect(
      find.byKey(const Key('icon_margin_slider')).hitTestable(),
      findsNothing,
    );

    await tester.ensureVisible(find.text('图标与输出'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('图标与输出'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('icon_margin_slider')), findsOneWidget);
    expect(
      find.byKey(const Key('icon_margin_slider')).hitTestable(),
      findsOneWidget,
    );
    expect(find.byKey(const Key('dry_run_switch')), findsOneWidget);
    expect(find.byKey(const Key('submit_job_button')), findsOneWidget);
    controller.setIconMargin(6);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('icon_margin_slider')).hitTestable(),
      findsOneWidget,
    );

    await tester.ensureVisible(find.text('主题信息'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('主题信息'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('metadata_title')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('metadata_title')), '新名称');
    await tester.pump();
    expect(controller.metadata['title'], '新名称');

    await tester.ensureVisible(find.byKey(const Key('submit_job_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('submit_job_button')));
    await _pumpUntil(
      tester,
      () =>
          controller.job?.status == 'succeeded' &&
          controller.selectedFile == null &&
          find.text('移植结果').evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();

    expect(controller.job?.status, 'succeeded');
    expect(controller.activeTab, 1);
    expect(find.text('移植结果'), findsOneWidget);
    expect(find.text('系统映射'), findsOneWidget);
    expect(find.text('输出自校验通过'), findsOneWidget);
    expect(find.byKey(const Key('share_theme_button')), findsOneWidget);
    expect(find.byKey(const Key('share_report_button')), findsOneWidget);
    expect(find.text('theme_honor_icons.hnt'), findsOneWidget);
    expect(find.text('theme_honor_icon_mapping.txt'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('share_theme_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('share_theme_button')));
    await tester.pumpAndSettle();
    expect(harness.gateway.sharedPath, demoResult.artifactFor('theme')!.path);
    expect(harness.gateway.sharedSubject, 'theme_honor_icons.hnt');
    expect(harness.gateway.sharedMimeType, 'application/octet-stream');

    await tester.runAsync(() => controller.newTask());
    await tester.pumpAndSettle();
    expect(controller.job, isNull);
    expect(controller.history, hasLength(1));
    expect(controller.activeTab, 0);
    expect(find.text('选择小米主题文件'), findsOneWidget);
  });

  testWidgets('all pages fit a small phone without layout overflow', (
    tester,
  ) async {
    await setPhoneSize(tester, size: const Size(360, 800));
    final harness = await createHarness(tester);
    final controller = harness.controller;
    await tester.pumpWidget(ThemeShiftApp(controller: controller));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('选择小米主题文件'), findsOneWidget);

    await tester.runAsync(() => controller.pickFile());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('图标与输出'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('图标与输出'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('dry_run_switch')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('主题信息'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('主题信息'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('metadata_brief_en')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    controller.selectTab(2);
    await tester.pumpAndSettle();
    expect(find.text('设置'), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('转换引擎与支持范围'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('转换引擎与支持范围'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('已注册平台'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    controller.selectTab(1);
    await tester.pumpAndSettle();
    expect(find.text('还没有进行中的任务'), findsOneWidget);
    expect(tester.takeException(), isNull);

    controller.selectTab(0);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('completed task returns to the task list and reopens from it', (
    tester,
  ) async {
    await setPhoneSize(tester);
    final harness = await createHarness(tester);
    final controller = harness.controller;
    await tester.pumpWidget(ThemeShiftApp(controller: controller));
    await tester.pumpAndSettle();
    await pickAndSubmitDemo(tester, controller);
    expect(controller.job?.status, 'succeeded');
    expect(find.byKey(const Key('task_list_button')), findsOneWidget);

    await tester.tap(find.byKey(const Key('task_list_button')));
    await _pumpUntil(
      tester,
      () =>
          controller.job == null &&
          controller.history.length == 1 &&
          find.text('最近完成的任务').evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();

    expect(controller.job, isNull);
    expect(controller.activeTab, 1);
    expect(controller.history, hasLength(1));
    final archivedId = controller.history.single.id;
    expect(find.text('最近完成的任务'), findsOneWidget);
    expect(find.text('晨光图标'), findsOneWidget);
    expect(find.byKey(const Key('task_list_button')), findsNothing);
    expect(find.byKey(const Key('new_task_from_history')), findsOneWidget);

    await tester.tap(find.text('晨光图标'));
    await _pumpUntil(
      tester,
      () =>
          controller.job?.id == archivedId &&
          find.text('移植结果').evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();

    expect(controller.job?.id, archivedId);
    expect(controller.activeTab, 1);
    expect(controller.history, isEmpty);
    expect(find.text('移植结果'), findsOneWidget);
    expect(find.byKey(const Key('task_list_button')), findsOneWidget);
  });

  testWidgets('about sheet explains local processing and strategy sync', (
    tester,
  ) async {
    await setPhoneSize(tester);
    final harness = await createHarness(tester, pickDemo: false);
    await tester.pumpWidget(ThemeShiftApp(controller: harness.controller));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('local_info_button')));
    await tester.pumpAndSettle();
    expect(find.text('主题文件只在本机处理'), findsOneWidget);
    expect(find.textContaining('只通过 HTTPS 下载移植匹配策略'), findsOneWidget);
    expect(find.textContaining('不会上传你的文件'), findsOneWidget);
    expect(find.textContaining('商标归各自权利人'), findsOneWidget);
    final surface = tester.widget<DecoratedBox>(
      find.byKey(const Key('about_sheet_surface')),
    );
    final decoration = surface.decoration as BoxDecoration;
    final theme = tester.element(find.text('关于 ThemeShift')).theme;
    expect(decoration.color, theme.colors.background);
    expect(decoration.border, isNotNull);
    final closeButton = tester.getRect(find.widgetWithText(FButton, '知道了'));
    expect(closeButton.bottom, lessThanOrEqualTo(844));
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    expect(find.text('主题文件只在本机处理'), findsNothing);
  });

  testWidgets('a controlled running job updates progress and reports errors', (
    tester,
  ) async {
    await setPhoneSize(tester);
    final runner = ControlledConversionRunner();
    final completer = Completer<ConversionResult>();
    runner.completer = completer;
    final harness = await createHarness(tester, runner: runner);
    final controller = harness.controller;
    await tester.pumpWidget(ThemeShiftApp(controller: controller));
    await tester.pumpAndSettle();
    await tester.runAsync(() => controller.pickFile());
    await tester.pumpAndSettle();

    await tester.runAsync(() async {
      unawaited(controller.submitJob());
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(controller.job?.status, 'running');
    expect(find.text('处理中'), findsWidgets);
    expect(find.text('读取源主题 (Xiaomi / MIUI)'), findsOneWidget);
    expect(find.text('10%'), findsOneWidget);
    expect(find.text('清理任务文件'), findsNothing);
    expect(find.byKey(const Key('task_list_button')), findsNothing);

    completer.completeError(
      const ConversionException('source_format', '源主题包已损坏。'),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    expect(controller.job?.status, 'failed');
    expect(find.text('转换未能完成'), findsOneWidget);
    expect(find.textContaining('源主题包已损坏。'), findsOneWidget);
    expect(find.text('未能完成'), findsWidgets);
    expect(find.byKey(const Key('new_task_button')), findsOneWidget);
    expect(find.byKey(const Key('task_list_button')), findsOneWidget);
  });

  testWidgets('delete confirmation uses Forui dialog layout and styles', (
    tester,
  ) async {
    await setPhoneSize(tester);
    final harness = await createHarness(tester);
    final controller = harness.controller;
    await tester.pumpWidget(ThemeShiftApp(controller: controller));
    await tester.pumpAndSettle();
    await pickAndSubmitDemo(tester, controller);
    expect(controller.job?.status, 'succeeded');
    expect(controller.activeTab, 1);

    await tester.ensureVisible(find.byKey(const Key('delete_job_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete_job_button')));
    await tester.pumpAndSettle();

    expect(find.byType(FDialog), findsOneWidget);
    final title = find.text('清理任务文件？');
    final body = find.text('清理将删除本机的主题包、映射报告与任务记录，无法恢复。确定继续吗？');
    expect(title, findsOneWidget);
    expect(body, findsOneWidget);

    final dialogStyle = tester.element(find.byType(FDialog)).theme.dialogStyle;
    final titleStyle = DefaultTextStyle.of(tester.element(title)).style;
    expect(titleStyle.fontWeight, dialogStyle.titleTextStyle.fontWeight);
    expect(titleStyle.fontSize, dialogStyle.titleTextStyle.fontSize);
    expect(titleStyle.color, dialogStyle.titleTextStyle.color);
    final bodyStyle = DefaultTextStyle.of(tester.element(body)).style;
    expect(bodyStyle.fontSize, dialogStyle.bodyTextStyle.fontSize);
    expect(bodyStyle.color, dialogStyle.bodyTextStyle.color);

    final confirm = find.widgetWithText(FButton, '确认清理');
    final cancel = find.widgetWithText(FButton, '取消');
    expect(confirm, findsOneWidget);
    expect(cancel, findsOneWidget);
    expect(tester.widget<FButton>(confirm).variant, FButtonVariant.destructive);
    expect(tester.widget<FButton>(confirm).size, FButtonSizeVariant.sm);
    expect(tester.widget<FButton>(cancel).variant, FButtonVariant.outline);
    expect(tester.widget<FButton>(cancel).size, FButtonSizeVariant.sm);
    expect(
      tester.getTopLeft(confirm).dy,
      lessThan(tester.getTopLeft(cancel).dy),
    );

    await tester.tap(cancel);
    await tester.pumpAndSettle();
    expect(find.byType(FDialog), findsNothing);
    expect(controller.job, isNotNull);

    await tester.ensureVisible(find.byKey(const Key('delete_job_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete_job_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FButton, '确认清理'));
    // Let the dialog finish closing, then let the real file deletion complete
    // outside the fake-async zone (the task page shows a spinner while it runs).
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(FDialog), findsNothing);
    await _pumpUntil(
      tester,
      () =>
          controller.job == null && find.text('选择小米主题文件').evaluate().isNotEmpty,
    );
    expect(controller.job, isNull);
    expect(controller.activeTab, 0);
    expect(find.text('选择小米主题文件'), findsOneWidget);
    // Drain the success toast so no timer is left pending at test teardown.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  testWidgets('history removal uses the Forui confirmation dialog', (
    tester,
  ) async {
    await setPhoneSize(tester);
    final harness = await createHarness(tester);
    final controller = harness.controller;
    await tester.pumpWidget(ThemeShiftApp(controller: controller));
    await tester.pumpAndSettle();
    await pickAndSubmitDemo(tester, controller);
    await tester.runAsync(() => controller.newTask());
    await tester.pumpAndSettle();
    expect(controller.history, hasLength(1));
    final id = controller.history.single.id;

    controller.selectTab(1);
    await tester.pumpAndSettle();
    expect(find.text('最近完成的任务'), findsOneWidget);
    await tester.tap(find.byKey(Key('delete_history_$id')));
    await tester.pumpAndSettle();

    expect(find.byType(FDialog), findsOneWidget);
    expect(find.text('移除历史任务？'), findsOneWidget);
    expect(find.textContaining('将移除“'), findsOneWidget);
    final confirm = find.widgetWithText(FButton, '确认移除');
    expect(confirm, findsOneWidget);
    expect(tester.widget<FButton>(confirm).variant, FButtonVariant.destructive);
    expect(tester.widget<FButton>(confirm).size, FButtonSizeVariant.sm);

    await tester.tap(find.widgetWithText(FButton, '取消'));
    await tester.pumpAndSettle();
    expect(find.byType(FDialog), findsNothing);
    expect(controller.history, hasLength(1));

    await tester.tap(find.byKey(Key('delete_history_$id')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FButton, '确认移除'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(FDialog), findsNothing);
    await _pumpUntil(
      tester,
      () => find.text('还没有进行中的任务').evaluate().isNotEmpty,
    );
    expect(controller.history, isEmpty);
    expect(find.text('还没有进行中的任务'), findsOneWidget);
  });

  testWidgets('confirmation dialog adapts to wide layouts', (tester) async {
    await setPhoneSize(tester, size: const Size(800, 900));
    final harness = await createHarness(tester);
    final controller = harness.controller;
    await tester.pumpWidget(ThemeShiftApp(controller: controller));
    await tester.pumpAndSettle();
    await pickAndSubmitDemo(tester, controller);

    await tester.ensureVisible(find.byKey(const Key('delete_job_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete_job_button')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(FDialog), findsOneWidget);

    final confirm = find.widgetWithText(FButton, '确认清理');
    final cancel = find.widgetWithText(FButton, '取消');
    expect(confirm, findsOneWidget);
    expect(cancel, findsOneWidget);
    expect(tester.getTopLeft(confirm).dy, tester.getTopLeft(cancel).dy);
    expect(
      tester.getTopLeft(confirm).dx,
      lessThan(tester.getTopLeft(cancel).dx),
    );

    await tester.tap(cancel);
    await tester.pumpAndSettle();
    expect(find.byType(FDialog), findsNothing);
    expect(controller.job, isNotNull);
  });

  testWidgets('settings page syncs the latest cloud strategy', (tester) async {
    await setPhoneSize(tester);
    const manifestUrl = 'https://strategy.test/manifest.json';
    final nextJson = strategyJsonWithVersion('2026.12.29.1');
    final fetcher = FakeStrategyFetcher()..hold = Completer<void>();
    fetcher.putText(
      manifestUrl,
      strategyManifestJson(version: '2026.12.29.1', strategyJson: nextJson),
    );
    fetcher.putText('https://strategy.test/xiaomi_to_honor.json', nextJson);
    final harness = await createHarness(
      tester,
      strategySync: StrategySyncService(
        fetcher: fetcher,
        manifestUrls: [manifestUrl],
        appVersion: ServiceCatalog.builtIn.version,
      ),
    );
    final controller = harness.controller;
    await tester.pumpWidget(ThemeShiftApp(controller: controller));
    await tester.pumpAndSettle();
    controller.selectTab(2);
    await tester.pumpAndSettle();

    expect(find.text('策略版本 2026.12.23.1'), findsOneWidget);
    expect(find.text('应用内置'), findsOneWidget);
    await tester.tap(find.byKey(const Key('strategy_sync_button')));
    await tester.pump();
    expect(find.text('正在检查更新…'), findsOneWidget);
    expect(find.text('应用内置'), findsOneWidget);

    fetcher.hold!.complete();
    await _pumpUntil(
      tester,
      () => find.text('策略版本 2026.12.29.1').evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
    expect(find.text('策略版本 2026.12.29.1'), findsOneWidget);
    expect(find.text('云端已同步'), findsOneWidget);
    expect(find.textContaining('已同步最新策略（2026.12.29.1）'), findsOneWidget);
    expect(controller.mapping.systemAppMap, isNotEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings page downloads an update and opens the installer', (
    tester,
  ) async {
    await setPhoneSize(tester);
    const manifestUrl = 'https://updates.test/android.json';
    final fetcher = FakeStrategyFetcher()..hold = Completer<void>();
    fetcher.putText(
      manifestUrl,
      updateManifestJson(
        version: '1.7.0',
        versionCode: 8,
        mirrorUrls: const ['https://mirror.test/app.apk'],
      ),
    );
    final downloader = FakeUpdateDownloader()..hold = Completer<void>();
    final harness = await createHarness(
      tester,
      updateChecker: UpdateChecker(
        fetcher: fetcher,
        manifestUrls: [manifestUrl],
        appVersion: ServiceCatalog.builtIn.version,
      ),
      updateDownloader: downloader,
    );
    final controller = harness.controller;
    await tester.pumpWidget(ThemeShiftApp(controller: controller));
    await tester.pumpAndSettle();
    controller.selectTab(2);
    await tester.pumpAndSettle();

    await tester.ensureVisible(
      find.byKey(const Key('app_update_check_button')),
    );
    await tester.pumpAndSettle();
    expect(find.text('当前版本 v1.6.0'), findsOneWidget);
    expect(find.byKey(const Key('app_update_download_button')), findsNothing);

    await tester.tap(find.byKey(const Key('app_update_check_button')));
    await tester.pump();
    expect(find.text('正在检查更新…'), findsOneWidget);

    fetcher.hold!.complete();
    await _pumpUntil(tester, () => controller.updateMessage != null);
    await tester.pumpAndSettle();
    expect(find.textContaining('发现新版本 1.7.0'), findsOneWidget);
    expect(find.text('可更新'), findsOneWidget);
    await tester.ensureVisible(
      find.byKey(const Key('app_update_download_button')),
    );
    await tester.pumpAndSettle();
    expect(find.text('下载新版本 1.7.0'), findsOneWidget);
    expect(find.text('改用浏览器下载'), findsOneWidget);

    await tester.tap(find.byKey(const Key('app_update_download_button')));
    await tester.pump();
    await _pumpUntil(tester, () => controller.updateDownloadProgress == 0.5);
    await tester.pump();
    expect(find.text('正在下载更新…'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    expect(controller.downloadingUpdate, isTrue);
    expect(downloader.downloadCount, 1);
    expect(downloader.releases.single.downloadUrls, hasLength(2));

    downloader.hold!.complete();
    await _pumpUntil(
      tester,
      () => controller.updateDownloaded && !controller.downloadingUpdate,
    );
    await tester.pumpAndSettle();
    expect(controller.updateMessage, '安装包下载并校验完成，可以安装更新。');
    expect(find.text('安装新版本 1.7.0'), findsOneWidget);
    expect(find.byKey(const Key('app_update_download_button')), findsNothing);
    await tester.ensureVisible(
      find.byKey(const Key('app_update_install_button')),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('app_update_install_button')));
    await tester.pumpAndSettle();
    expect(harness.gateway.installedPaths, hasLength(1));
    expect(downloader.directories.single.path, contains('update-cache'));
    expect(controller.updateMessage, '已打开系统安装程序，请按提示完成安装。');

    await tester.ensureVisible(
      find.byKey(const Key('app_update_browser_button')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('app_update_browser_button')));
    await tester.pumpAndSettle();
    expect(harness.gateway.openedUrls, [
      'https://github.com/mocehu/themeshift/releases/download/'
          'v1.7.0/ThemeShift-Android-1.7.0.apk',
    ]);
    expect(tester.takeException(), isNull);
  });
}

/// Pumps frames while also giving real file I/O a chance to complete.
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
