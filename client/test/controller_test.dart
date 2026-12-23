import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:themeshift_client/core/mapping.dart';
import 'package:themeshift_client/core/models.dart';
import 'package:themeshift_client/core/strategy_sync.dart';
import 'package:themeshift_client/core/theme_shift_controller.dart';

import 'test_support.dart';

void main() {
  late PackageMap mapping;
  late String mappingJson;

  setUpAll(() {
    mapping = loadMapping();
    mappingJson = loadMappingJson();
  });

  ThemeShiftController makeController({
    required Directory dataDir,
    required FakeDeviceFileGateway gateway,
    ControlledConversionRunner? runner,
    StrategySyncService? strategySync,
    bool autoSyncStrategy = false,
  }) {
    return ThemeShiftController(
      runner: runner ?? DirectConversionRunner(mapping),
      gateway: gateway,
      mapping: mapping,
      mappingJson: mappingJson,
      strategySync: strategySync,
      autoSyncStrategy: autoSyncStrategy,
    );
  }

  test('bootstrap starts clean without saved jobs', () async {
    final temp = createTempDirectory('themeshift-bootstrap-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final gateway = FakeDeviceFileGateway(
      dataDir: Directory(p.join(temp.path, 'data')),
    );
    final controller = makeController(
      dataDir: gateway.dataDir,
      gateway: gateway,
    );
    addTearDown(controller.dispose);

    expect(controller.bootstrapping, isTrue);
    await controller.bootstrap();
    expect(controller.bootstrapping, isFalse);
    expect(controller.job, isNull);
    expect(controller.history, isEmpty);
    expect(controller.activeTab, 0);
    expect(controller.step, 1);
    expect(controller.source, 'auto');
    expect(controller.target, 'honor');
    expect(controller.iconMargin, 10);
    expect(controller.direction.summary, 'Xiaomi / MIUI → HONOR .hnt');
  });

  test(
    'runs a full offline conversion, shares output, archives and restores history',
    () async {
      final temp = createTempDirectory('themeshift-flow-');
      addTearDown(() => temp.deleteSync(recursive: true));
      final gateway = FakeDeviceFileGateway(
        dataDir: Directory(p.join(temp.path, 'data')),
        pickedFile: selectedFileFor('test/fixtures/browser-fixture.mtz'),
      );
      final controller = makeController(
        dataDir: gateway.dataDir,
        gateway: gateway,
      );
      addTearDown(controller.dispose);
      await controller.bootstrap();

      await controller.pickFile();
      expect(controller.selectedFile?.name, 'browser-fixture.mtz');
      expect(controller.fileError, isNull);
      expect(controller.canContinueFromFile, isTrue);
      expect(controller.direction.targets.map((item) => item.id), ['honor']);
      controller.nextStep();
      expect(controller.step, 2);

      controller.setIconMargin(6);
      expect(controller.iconMargin, 6);
      controller.setMetadata('title', '本地新主题');
      controller.setMetadata('designer', '手机端');
      controller.setDryRun(false);
      await controller.submitJob();

      final job = controller.job!;
      expect(job.status, 'succeeded');
      expect(job.progress, 100);
      expect(job.stage, '转换完成');
      expect(job.result?.meta.title, '本地新主题');
      expect(job.result?.meta.designer, '手机端');
      expect(job.result?.iconMargin, 6);
      expect(job.result?.validation?.ok, isTrue);
      expect(controller.activeTab, 1);
      final theme = job.result!.artifactFor('theme')!;
      final report = job.result!.artifactFor('report')!;
      expect(theme.filename, 'theme_honor_icons.hnt');
      expect(report.filename, 'theme_honor_icon_mapping.txt');
      expect(File(theme.path).existsSync(), isTrue);
      expect(File(report.path).existsSync(), isTrue);
      expect(
        File(p.join(gateway.dataDir.path, 'last_job.json')).existsSync(),
        isTrue,
      );
      expect(
        Directory(
          p.join(gateway.dataDir.path, 'jobs', job.id, 'work'),
        ).existsSync(),
        isFalse,
      );

      expect(await controller.shareArtifact('theme'), isTrue);
      expect(gateway.sharedPath, theme.path);
      expect(gateway.sharedSubject, theme.filename);
      expect(gateway.sharedSubject, 'theme_honor_icons.hnt');
      expect(gateway.sharedMimeType, 'application/octet-stream');
      expect(await controller.shareArtifact('report'), isTrue);
      expect(gateway.sharedMimeType, 'text/plain');

      await controller.newTask();
      expect(controller.job, isNull);
      expect(controller.activeTab, 0);
      expect(controller.step, 1);
      expect(controller.selectedFile, isNull);
      expect(controller.history, hasLength(1));
      expect(controller.history.single.id, job.id);
      expect(controller.iconMargin, 10);
      expect(
        File(p.join(gateway.dataDir.path, 'last_job.json')).existsSync(),
        isFalse,
      );
      expect(
        File(
          p.join(gateway.dataDir.path, 'history', '${job.id}.json'),
        ).existsSync(),
        isTrue,
      );

      await controller.openHistoryJob(job.id);
      expect(controller.job?.id, job.id);
      expect(controller.activeTab, 1);
      expect(controller.history, isEmpty);
      expect(
        File(p.join(gateway.dataDir.path, 'last_job.json')).existsSync(),
        isTrue,
      );

      final jobDir = Directory(p.join(gateway.dataDir.path, 'jobs', job.id));
      expect(jobDir.existsSync(), isTrue);
      expect(await controller.deleteJob(), isTrue);
      expect(controller.job, isNull);
      expect(controller.activeTab, 0);
      expect(controller.history, isEmpty);
      expect(jobDir.existsSync(), isFalse);
      expect(
        File(p.join(gateway.dataDir.path, 'last_job.json')).existsSync(),
        isFalse,
      );
    },
  );

  test('supports analysis-only jobs without producing artifacts', () async {
    final temp = createTempDirectory('themeshift-dry-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final gateway = FakeDeviceFileGateway(
      dataDir: Directory(p.join(temp.path, 'data')),
      pickedFile: selectedFileFor('test/fixtures/browser-fixture.mtz'),
    );
    final controller = makeController(
      dataDir: gateway.dataDir,
      gateway: gateway,
    );
    addTearDown(controller.dispose);
    await controller.bootstrap();
    await controller.pickFile();
    controller.nextStep();
    controller.setDryRun(true);
    await controller.submitJob();
    final job = controller.job!;
    expect(job.status, 'succeeded');
    expect(job.dryRun, isTrue);
    expect(job.stage, '分析完成（未生成主题包）');
    expect(job.result?.artifacts, isEmpty);
    expect(job.result?.validation, isNull);
    expect(controller.isLocked, isFalse);
    await controller.newTask();
    expect(controller.history, hasLength(1));
    expect(controller.history.single.dryRun, isTrue);
  });

  test('returns to the task list and reopens the archived result', () async {
    final temp = createTempDirectory('themeshift-task-list-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final gateway = FakeDeviceFileGateway(
      dataDir: Directory(p.join(temp.path, 'data')),
      pickedFile: selectedFileFor('test/fixtures/browser-fixture.mtz'),
    );
    final controller = makeController(
      dataDir: gateway.dataDir,
      gateway: gateway,
    );
    addTearDown(controller.dispose);
    await controller.bootstrap();
    await controller.pickFile();
    controller.setIconMargin(6);
    await controller.submitJob();
    final job = controller.job!;
    expect(job.status, 'succeeded');
    expect(controller.activeTab, 1);

    await controller.showTaskList();
    expect(controller.job, isNull);
    expect(controller.activeTab, 1);
    expect(controller.history, hasLength(1));
    expect(controller.history.single.id, job.id);
    expect(controller.selectedFile, isNull);
    expect(
      File(p.join(gateway.dataDir.path, 'last_job.json')).existsSync(),
      isFalse,
    );

    await controller.openHistoryJob(job.id);
    expect(controller.job?.id, job.id);
    expect(controller.activeTab, 1);
    expect(controller.history, isEmpty);
    expect(controller.job?.result?.iconMargin, 6);
  });

  test('persists failures and lets the user start a fresh task', () async {
    final temp = createTempDirectory('themeshift-fail-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final gateway = FakeDeviceFileGateway(
      dataDir: Directory(p.join(temp.path, 'data')),
      pickedFile: selectedFileFor('test/fixtures/browser-fixture.mtz'),
    );
    final runner = ControlledConversionRunner()
      ..nextError = const ConversionException('source_format', '坏包，无法解析。');
    final controller = makeController(
      dataDir: gateway.dataDir,
      gateway: gateway,
      runner: runner,
    );
    addTearDown(controller.dispose);
    await controller.bootstrap();
    await controller.pickFile();
    controller.nextStep();
    await controller.submitJob();
    final failed = controller.job!;
    expect(failed.status, 'failed');
    expect(failed.stage, '转换失败');
    expect(failed.error?.code, 'source_format');
    expect(failed.error?.message, '坏包，无法解析。');
    expect(controller.isLocked, isFalse);
    expect(controller.activeTab, 1);
    expect(
      File(p.join(gateway.dataDir.path, 'last_job.json')).existsSync(),
      isTrue,
    );

    await controller.newTask();
    expect(controller.job, isNull);
    expect(controller.history, isEmpty);
    expect(controller.activeTab, 0);
    expect(
      Directory(p.join(gateway.dataDir.path, 'jobs', failed.id)).existsSync(),
      isFalse,
    );
  });

  test(
    'restores the last job and marks interrupted conversions as failed',
    () async {
      final temp = createTempDirectory('themeshift-restore-');
      addTearDown(() => temp.deleteSync(recursive: true));
      final dataDir = Directory(p.join(temp.path, 'data'));
      final gateway = FakeDeviceFileGateway(
        dataDir: dataDir,
        pickedFile: selectedFileFor('test/fixtures/browser-fixture.mtz'),
      );
      final first = makeController(dataDir: dataDir, gateway: gateway);
      await first.bootstrap();
      await first.pickFile();
      first.nextStep();
      await first.submitJob();
      final completed = first.job!;
      first.dispose();

      final second = makeController(dataDir: dataDir, gateway: gateway);
      addTearDown(second.dispose);
      await second.bootstrap();
      expect(second.job?.id, completed.id);
      expect(second.job?.status, 'succeeded');
      expect(second.job?.result?.meta.title, '测试主题');
      expect(second.activeTab, 1);
      expect(second.canContinueFromFile, isFalse);

      final lastFile = File(p.join(dataDir.path, 'last_job.json'));
      final record =
          jsonDecode(lastFile.readAsStringSync()) as Map<String, dynamic>;
      record['status'] = 'running';
      record['completed_at'] = null;
      lastFile.writeAsStringSync(jsonEncode(record));
      final workDir = Directory(
        p.join(dataDir.path, 'jobs', completed.id, 'work'),
      )..createSync(recursive: true);
      File(p.join(workDir.path, 'partial.txt')).writeAsStringSync('partial');

      final third = makeController(dataDir: dataDir, gateway: gateway);
      addTearDown(third.dispose);
      await third.bootstrap();
      expect(third.job?.status, 'failed');
      expect(third.job?.error?.code, 'interrupted');
      expect(third.job?.error?.message, contains('应用退出时中断'));
      expect(third.job?.stage, '转换已中断');
      expect(workDir.existsSync(), isFalse);
      expect(third.activeTab, 1);
    },
  );

  test('validates selected files and surfaces actionable errors', () async {
    final temp = createTempDirectory('themeshift-validate-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final gateway = FakeDeviceFileGateway(
      dataDir: Directory(p.join(temp.path, 'data')),
    );
    final controller = makeController(
      dataDir: gateway.dataDir,
      gateway: gateway,
    );
    addTearDown(controller.dispose);
    await controller.bootstrap();

    gateway.pickedFile = selectedFileFor(
      'test/fixtures/browser-fixture.mtz',
      name: 'not-a-theme.zip',
    );
    await controller.pickFile();
    expect(controller.selectedFile, isNull);
    expect(controller.fileError, contains('当前仅支持 .mtz'));

    final corrupt = File(p.join(temp.path, 'corrupt.mtz'))
      ..writeAsStringSync('broken');
    gateway.pickedFile = selectedFileFor(corrupt.path);
    await controller.pickFile();
    expect(controller.fileError, contains('缺少 ZIP 容器签名'));

    final empty = File(p.join(temp.path, 'empty.mtz'))..writeAsBytesSync([]);
    gateway.pickedFile = selectedFileFor(empty.path);
    await controller.pickFile();
    expect(controller.fileError, contains('所选文件为空'));

    gateway.pickedFile = SelectedThemeFile(
      path: 'test/fixtures/browser-fixture.mtz',
      name: 'huge.mtz',
      size: LocalEngineLimits.maxInputBytes + 1,
    );
    await controller.pickFile();
    expect(controller.fileError, contains('本地处理上限'));

    gateway.pickedFile = selectedFileFor('test/fixtures/browser-fixture.mtz');
    await controller.pickFile();
    expect(controller.selectedFile, isNotNull);
    expect(controller.fileError, isNull);
    controller.removeFile();
    expect(controller.selectedFile, isNull);
    expect(controller.canContinueFromFile, isFalse);
  });

  test('sharing failures become a task notice without crashing', () async {
    final temp = createTempDirectory('themeshift-share-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final gateway = FakeDeviceFileGateway(
      dataDir: Directory(p.join(temp.path, 'data')),
      pickedFile: selectedFileFor('test/fixtures/browser-fixture.mtz'),
    );
    final controller = makeController(
      dataDir: gateway.dataDir,
      gateway: gateway,
    );
    addTearDown(controller.dispose);
    await controller.bootstrap();
    await controller.pickFile();
    controller.nextStep();
    await controller.submitJob();
    gateway.failShare = true;
    expect(await controller.shareArtifact('theme'), isFalse);
    expect(controller.taskNotice, '系统分享面板不可用。');
    controller.clearTaskNotice();
    expect(controller.taskNotice, isNull);
  });

  test(
    'releases app-owned temporary selections on replacement and task end',
    () async {
      final temp = createTempDirectory('themeshift-picked-');
      addTearDown(() => temp.deleteSync(recursive: true));
      final firstFile = File(p.join(temp.path, 'first.mtz'))
        ..writeAsBytesSync(
          File('test/fixtures/browser-fixture.mtz').readAsBytesSync(),
        );
      final secondFile = File(p.join(temp.path, 'second.mtz'))
        ..writeAsBytesSync(
          File('test/fixtures/browser-fixture.mtz').readAsBytesSync(),
        );
      final gateway = FakeDeviceFileGateway(
        dataDir: Directory(p.join(temp.path, 'data')),
        pickedFile: SelectedThemeFile(
          path: firstFile.path,
          name: 'first.mtz',
          size: firstFile.lengthSync(),
          isTemporary: true,
        ),
      );
      final controller = makeController(
        dataDir: gateway.dataDir,
        gateway: gateway,
      );
      addTearDown(controller.dispose);
      await controller.bootstrap();

      await controller.pickFile();
      expect(gateway.discardedPaths, isEmpty);
      gateway.pickedFile = SelectedThemeFile(
        path: secondFile.path,
        name: 'second.mtz',
        size: secondFile.lengthSync(),
        isTemporary: true,
      );
      await controller.pickFile();
      expect(gateway.discardedPaths, [firstFile.path]);

      await controller.removeFile();
      expect(controller.selectedFile, isNull);
      expect(gateway.discardedPaths, contains(secondFile.path));

      gateway.pickedFile = SelectedThemeFile(
        path: secondFile.path,
        name: 'second.mtz',
        size: secondFile.lengthSync(),
        isTemporary: true,
      );
      await controller.pickFile();
      controller.nextStep();
      await controller.submitJob();
      expect(controller.selectedFile, isNull);
      expect(
        gateway.discardedPaths.where((path) => path == secondFile.path),
        hasLength(2),
      );
    },
  );
}
