/// Offline application state for the mobile workbench.
///
/// All conversion happens on-device via [ConversionRunner]. This controller
/// owns form state, local job persistence, recent-task history and UI actions.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'atomic_file.dart';
import 'conversion_runner.dart';
import 'file_gateway.dart';
import 'mapping.dart';
import 'models.dart';
import 'strategy_sync.dart';
import 'update_check.dart';
import 'update_download.dart';

class DirectionInfo {
  const DirectionInfo({
    required this.sources,
    required this.routes,
    required this.targets,
    required this.mismatch,
    required this.ambiguous,
    required this.hint,
    required this.summary,
  });

  final List<PlatformInfo> sources;
  final List<MigrationRoute> routes;
  final List<PlatformInfo> targets;
  final bool mismatch;
  final bool ambiguous;
  final String hint;
  final String summary;
}

class ThemeShiftController extends ChangeNotifier {
  ThemeShiftController({
    required this.runner,
    required this.gateway,
    required PackageMap mapping,
    required String mappingJson,
    ServiceCatalog? catalog,
    this.jobIdGenerator,
    this.now,
    StrategySyncService? strategySync,
    this.autoSyncStrategy = true,
    UpdateChecker? updateChecker,
    UpdateDownloader? updateDownloader,
  }) : catalog = catalog ?? ServiceCatalog.builtIn,
       _strategy = bundledStrategySnapshot(mappingJson),
       _strategySync =
           strategySync ??
           StrategySyncService(
             fetcher: const HttpStrategyFetcher(),
             appVersion: ServiceCatalog.builtIn.version,
           ),
       _updateChecker =
           updateChecker ??
           UpdateChecker(
             fetcher: const HttpStrategyFetcher(),
             appVersion: (catalog ?? ServiceCatalog.builtIn).version,
           ),
       _updateDownloader = updateDownloader ?? const HttpUpdateDownloader() {
    _mapping = mapping;
    _mappingJson = mappingJson;
    _iconMargin = _targetPlatform?.margin?.defaultValue;
  }

  final ConversionRunner runner;
  final DeviceFileGateway gateway;
  final ServiceCatalog catalog;
  final String Function()? jobIdGenerator;
  final DateTime Function()? now;
  final bool autoSyncStrategy;
  final StrategySyncService _strategySync;
  final UpdateChecker _updateChecker;
  final UpdateDownloader _updateDownloader;
  late PackageMap _mapping;
  late String _mappingJson;
  StrategySnapshot _strategy;
  bool _checkingStrategy = false;
  String? _strategyMessage;
  bool _strategyMessageIsError = false;
  DateTime? _strategyCheckedAt;
  bool _checkingUpdate = false;
  String? _updateMessage;
  bool _updateMessageIsError = false;
  DateTime? _updateCheckedAt;
  AppRelease? _availableUpdate;
  bool _downloadingUpdate = false;
  double? _updateDownloadProgress;
  String? _downloadedUpdatePath;

  /// Mapping used for new conversions. It starts as the bundled strategy and
  /// is replaced by a validated cached or freshly downloaded cloud strategy.
  PackageMap get mapping => _mapping;
  String get mappingJson => _mappingJson;
  StrategySnapshot get strategy => _strategy;
  bool get checkingStrategy => _checkingStrategy;
  String? get strategyMessage => _strategyMessage;
  bool get strategyMessageIsError => _strategyMessageIsError;
  DateTime? get strategyCheckedAt => _strategyCheckedAt;
  bool get checkingUpdate => _checkingUpdate;
  String? get updateMessage => _updateMessage;
  bool get updateMessageIsError => _updateMessageIsError;
  DateTime? get updateCheckedAt => _updateCheckedAt;
  AppRelease? get availableUpdate => _availableUpdate;
  bool get downloadingUpdate => _downloadingUpdate;
  double? get updateDownloadProgress => _updateDownloadProgress;
  bool get updateDownloaded => _downloadedUpdatePath != null;

  static const metadataKeys = [
    'title',
    'titleEn',
    'designer',
    'version',
    'briefInfo',
    'briefInfoEn',
  ];

  bool _bootstrapping = true;
  bool _disposed = false;
  Directory? _dataDir;

  JobSnapshot? _job;
  final List<JobSnapshot> _history = [];
  bool _deleting = false;
  bool _preparing = false;
  String? _taskNotice;

  int _activeTab = 0;
  int _step = 1;
  SelectedThemeFile? _selectedFile;
  bool _checkingFile = false;
  String? _fileError;
  String? _formError;
  String _source = 'auto';
  String _target = 'honor';
  int? _iconMargin;
  bool _dryRun = false;
  final Map<String, String> _metadata = {};
  int _formGeneration = 0;

  // -------------------------------------------------------------- getters
  bool get bootstrapping => _bootstrapping;
  JobSnapshot? get job => _job;
  List<JobSnapshot> get history => List.unmodifiable(_history);
  bool get deleting => _deleting;
  String? get taskNotice => _taskNotice;
  int get activeTab => _activeTab;
  int get step => _step;
  SelectedThemeFile? get selectedFile => _selectedFile;
  bool get checkingFile => _checkingFile;
  String? get fileError => _fileError;
  String? get formError => _formError;
  String get source => _source;
  String get target => _target;
  bool get dryRun => _dryRun;
  Map<String, String> get metadata => Map.unmodifiable(_metadata);
  int get formGeneration => _formGeneration;
  bool get isRunning => _job?.isActive ?? false;
  bool get isLocked => isRunning || _deleting || _preparing;
  bool get hasJob => _job != null;

  PlatformInfo? get _targetPlatform => catalog.byId(_target);

  MarginSpec? get marginSpec => _targetPlatform?.margin;

  int? get iconMargin {
    final spec = marginSpec;
    if (spec == null) return null;
    final value = _iconMargin ?? spec.defaultValue;
    return value.clamp(spec.min, spec.max);
  }

  String platformName(String id) {
    if (id == 'auto') return '自动识别';
    return catalog.byId(id)?.name ?? (id.isEmpty ? '自动识别' : id);
  }

  List<PlatformInfo> get readablePlatforms => catalog.readers;

  List<PlatformInfo> get sourceOptions => catalog.readers;

  DirectionInfo get direction {
    final readers = catalog.readers;
    final file = _selectedFile;
    final sources = readers
        .where(
          (platform) =>
              (_source == 'auto' || platform.id == _source) &&
              (file == null || _matchesExtension(file.name, platform)),
        )
        .toList(growable: false);
    final routes = catalog.routes
        .where(
          (route) => sources.any((platform) => platform.id == route.source),
        )
        .toList(growable: false);
    final targetIds = routes.map((route) => route.target).toSet();
    final targets = catalog.writers
        .where((platform) => targetIds.contains(platform.id))
        .toList(growable: false);
    final mismatch = file != null && sources.isEmpty;
    final ambiguous = file != null && _source == 'auto' && sources.length > 1;

    var hint = '选择 .mtz 后，将按内置的转换方向筛选目标平台。';
    if (mismatch) {
      hint = '文件类型与所选来源不匹配。请切换为自动识别，或重新选择主题文件。';
    } else if (ambiguous) {
      hint =
          '此扩展名同时匹配 ${sources.map((item) => item.name).join('、')}。请在“源平台”中明确选择来源，不能使用自动识别。';
    } else if (routes.isEmpty) {
      hint = '当前来源没有可用的转换方向；可读取不代表能够写出到其他平台。';
    } else if (file != null && _source == 'auto') {
      hint =
          '按扩展名匹配：${sources.map((item) => item.name).join('、')}。主题结构将在本机解析验证。';
    } else if (_source != 'auto') {
      hint = '已指定源平台；目标仅列出内置引擎为此来源提供的转换方向。';
    }

    final target = catalog.byId(_target);
    final routeSources = routes
        .where((route) => route.target == target?.id)
        .map((route) => platformName(route.source))
        .toSet();
    final summary = target != null
        ? '${routeSources.join(' / ')} → ${target.name}${target.outputExtension.isNotEmpty ? ' ${target.outputExtension}' : ''}'
        : ambiguous
        ? '请先指定源平台，再确认移植方向'
        : '仅支持下方实际可选的转换方向';

    return DirectionInfo(
      sources: sources,
      routes: routes,
      targets: targets,
      mismatch: mismatch,
      ambiguous: ambiguous,
      hint: hint,
      summary: summary,
    );
  }

  bool get canContinueFromFile {
    if (_selectedFile == null || _checkingFile) return false;
    final info = direction;
    if (info.mismatch || info.ambiguous) return false;
    if (info.routes.isEmpty) return false;
    return info.targets.any((platform) => platform.id == _target);
  }

  bool get canSubmit => !isLocked && !_checkingFile && canContinueFromFile;

  String get fileStepHint {
    if (isLocked) return '当前有任务正在进行，完成或清理后才能新建任务。';
    if (_checkingFile) return '正在检查文件类型、大小与基础签名…';
    if (_selectedFile == null) {
      return _fileError != null ? '请重新选择可用的 .mtz 主题文件。' : '先选择一个源主题文件，再确认移植设置。';
    }
    final info = direction;
    if (info.mismatch || info.ambiguous) return '请先确认源平台与目标平台。';
    if (info.routes.isEmpty) return '当前没有可用的移植方向。';
    if (!info.targets.any((platform) => platform.id == _target)) {
      return '请选择目标平台。';
    }
    return '文件已就绪，确认方向后继续。';
  }

  String get uploadLimitLabel {
    final extensions = <String>{
      for (final platform in catalog.readers) ...platform.extensions,
    };
    final ext = extensions.isEmpty ? '源主题' : extensions.join(' / ');
    return '$ext · 单个文件不超过 ${formatBytes(LocalEngineLimits.maxInputBytes)}';
  }

  // -------------------------------------------------------------- bootstrap
  Future<void> bootstrap() async {
    _bootstrapping = true;
    _notify();
    try {
      await gateway.cleanupPickedFiles();
    } catch (_) {}
    try {
      final dataDir = await gateway.appDataDirectory();
      _dataDir = dataDir;
      await Directory(p.join(dataDir.path, 'jobs')).create(recursive: true);
      await Directory(p.join(dataDir.path, 'history')).create(recursive: true);
      final cached = await _strategySync.readCache(dataDir);
      if (cached != null &&
          compareStrategyVersions(cached.version, _strategy.version) >= 0) {
        _applyStrategy(cached);
      }

      final lastFile = File(p.join(dataDir.path, 'last_job.json'));
      JobSnapshot? current;
      if (await lastFile.exists()) {
        try {
          current = JobSnapshot.fromJson(
            jsonDecode(await lastFile.readAsString()),
          );
          if (!_isValidJobId(current.id)) current = null;
        } catch (_) {
          current = null;
        }
      }
      if (current != null) {
        if (current.isActive) {
          current = current.copyWith(
            status: 'failed',
            stage: '转换已中断',
            completedAt: _now(),
            error: const JobErrorInfo(
              code: 'interrupted',
              message: '上次转换在应用退出时中断，未生成完整结果。请重新创建任务。',
            ),
          );
          await _deleteWorkDir(current.id);
          await _saveCurrentRecord(current);
        }
        if (_jobOutputsExist(current)) {
          _job = current;
          _activeTab = 1;
        } else {
          await _deleteJobDirectory(current.id);
          await _clearCurrentRecord();
        }
      }

      final historyDir = Directory(p.join(dataDir.path, 'history'));
      final historyFiles = historyDir
          .listSync()
          .whereType<File>()
          .where((file) => file.path.endsWith('.json'))
          .toList();
      for (final file in historyFiles) {
        JobSnapshot? item;
        try {
          item = JobSnapshot.fromJson(jsonDecode(await file.readAsString()));
        } catch (_) {
          item = null;
        }
        if (item == null ||
            !_isValidJobId(item.id) ||
            !_jobOutputsExist(item)) {
          await file.delete().catchError((_) => file);
          if (item != null && _isValidJobId(item.id)) {
            await _deleteJobDirectory(item.id);
          }
          continue;
        }
        if (item.isActive) {
          item = item.copyWith(
            status: 'failed',
            stage: '转换已中断',
            completedAt: _now(),
            error: const JobErrorInfo(
              code: 'interrupted',
              message: '上次转换在应用退出时中断，未生成完整结果。',
            ),
          );
          await _writeJsonAtomic(file.path, item.toJson());
        }
        _history.add(item);
      }
      _history.sort(
        (a, b) => (b.completedAt ?? b.createdAt).compareTo(
          a.completedAt ?? a.createdAt,
        ),
      );
      while (_history.length > LocalEngineLimits.historyLimit) {
        final removed = _history.removeLast();
        await _removeHistoryRecord(removed.id);
      }

      final keepIds = <String>{
        if (_job != null) _job!.id,
        for (final item in _history) item.id,
      };
      final jobsDir = Directory(p.join(dataDir.path, 'jobs'));
      for (final entity in jobsDir.listSync()) {
        if (entity is! Directory) continue;
        final id = p.basename(entity.path);
        if (!keepIds.contains(id)) {
          await entity.delete(recursive: true);
        } else {
          await _deleteWorkDir(id);
        }
      }
    } catch (_) {
      // Storage unavailable: the app still opens, and the workbench surfaces
      // a readable error when an action needs local storage.
    }
    _bootstrapping = false;
    _notify();
    if (autoSyncStrategy && !_disposed) {
      unawaited(syncStrategy());
    }
  }

  /// Downloads and verifies the latest migration strategy. Only a fully
  /// validated strategy replaces the one used for subsequent jobs; any
  /// failure keeps the current mapping and exposes a readable message.
  Future<void> syncStrategy() async {
    if (_checkingStrategy) return;
    _checkingStrategy = true;
    _strategyMessage = null;
    _strategyMessageIsError = false;
    _notify();
    try {
      final dataDir = _dataDir ?? await gateway.appDataDirectory();
      _dataDir = dataDir;
      final result = await _strategySync.sync(
        dataDir: dataDir,
        current: _strategy,
      );
      _strategyCheckedAt = result.checkedAt;
      _strategyMessage = result.message;
      final updated = result.snapshot;
      if (result.updated && updated != null) {
        _applyStrategy(updated);
      }
    } on StrategySyncException catch (error) {
      _strategyMessage = error.message;
      _strategyMessageIsError = true;
      _strategyCheckedAt = _now();
    } catch (_) {
      _strategyMessage = '云端策略暂时不可用，请稍后重试。';
      _strategyMessageIsError = true;
      _strategyCheckedAt = _now();
    }
    _checkingStrategy = false;
    _notify();
  }

  void _applyStrategy(StrategySnapshot snapshot) {
    final document = parseStrategyDocument(
      snapshot.json,
      expectedVersion: snapshot.version,
    );
    _mapping = document.mapping;
    _mappingJson = snapshot.json;
    _strategy = snapshot;
  }

  /// Checks the cloud update manifest for a newer Android release. Checking is
  /// manual; downloading and installing each require a separate explicit tap.
  Future<void> checkForUpdate() async {
    if (_checkingUpdate || _downloadingUpdate) return;
    _checkingUpdate = true;
    _updateMessage = null;
    _updateMessageIsError = false;
    _availableUpdate = null;
    _downloadedUpdatePath = null;
    _updateDownloadProgress = null;
    _notify();
    try {
      final result = await _updateChecker.check();
      _updateCheckedAt = result.checkedAt;
      _updateMessage = result.message;
      _availableUpdate = result.updateAvailable ? result.release : null;
    } on UpdateCheckException catch (error) {
      _updateMessage = error.message;
      _updateMessageIsError = true;
      _updateCheckedAt = _now();
    } catch (_) {
      _updateMessage = '应用更新服务暂时不可用，请稍后重试。';
      _updateMessageIsError = true;
      _updateCheckedAt = _now();
    }
    _checkingUpdate = false;
    _notify();
  }

  /// Opens the release download page in the system browser.
  Future<bool> openUpdateDownload() async {
    final release = _availableUpdate;
    if (release == null) return false;
    var opened = false;
    try {
      opened = await gateway.openExternalUrl(release.apkUrl.toString());
    } catch (_) {
      opened = false;
    }
    if (!opened) {
      _updateMessage = '无法打开下载页面，请检查网络后重试。';
      _updateMessageIsError = true;
      _notify();
    }
    return opened;
  }

  /// Downloads the available update package with mirror fallback and verifies
  /// its size and SHA-256. Nothing is installed without another user tap.
  Future<bool> downloadUpdate() async {
    final release = _availableUpdate;
    if (release == null || _downloadingUpdate) return false;
    _downloadingUpdate = true;
    _updateDownloadProgress = 0;
    _downloadedUpdatePath = null;
    _updateMessage = null;
    _updateMessageIsError = false;
    _notify();
    try {
      final directory = await gateway.updateDownloadDirectory();
      final path = await _updateDownloader.download(
        release,
        directory: directory,
        onProgress: (progress) {
          if (_disposed) return;
          if (_updateDownloadProgress == progress.fraction) return;
          _updateDownloadProgress = progress.fraction;
          _notify();
        },
      );
      _downloadedUpdatePath = path;
      _updateDownloadProgress = 1;
      _updateMessage = '安装包下载并校验完成，可以安装更新。';
      _updateMessageIsError = false;
    } on UpdateDownloadException catch (error) {
      _updateMessage = error.message;
      _updateMessageIsError = true;
    } catch (_) {
      _updateMessage = '下载更新失败，请稍后重试。';
      _updateMessageIsError = true;
    }
    _downloadingUpdate = false;
    _updateDownloadProgress = null;
    _notify();
    return _downloadedUpdatePath != null;
  }

  /// Opens Android's system installer for the verified update package.
  Future<bool> installDownloadedUpdate() async {
    final path = _downloadedUpdatePath;
    if (path == null || _downloadingUpdate) return false;
    ApkInstallOutcome outcome;
    try {
      outcome = await gateway.installUpdateApk(path);
    } catch (_) {
      outcome = ApkInstallOutcome.failed;
    }
    switch (outcome) {
      case ApkInstallOutcome.started:
        _updateMessage = '已打开系统安装程序，请按提示完成安装。';
        _updateMessageIsError = false;
      case ApkInstallOutcome.permissionRequired:
        _updateMessage = '请在系统设置中允许 ThemeShift 安装未知应用，返回后再点“安装更新”。';
        _updateMessageIsError = true;
      case ApkInstallOutcome.failed:
        _updateMessage = '无法打开系统安装程序，请稍后重试，或在浏览器中打开下载页。';
        _updateMessageIsError = true;
    }
    _notify();
    return outcome == ApkInstallOutcome.started;
  }

  // --------------------------------------------------------------- form state
  Future<void> pickFile() async {
    if (isLocked || _checkingFile) return;
    _formError = null;
    _fileError = null;
    SelectedThemeFile? picked;
    try {
      picked = await gateway.pickThemeFile();
    } on ConversionException catch (error) {
      _fileError = error.message;
      _notify();
      return;
    } catch (_) {
      _fileError = '无法打开文件选择器，请重试。';
      _notify();
      return;
    }
    if (picked == null) return;

    final previous = _selectedFile;
    _selectedFile = null;
    _checkingFile = true;
    _fileError = null;
    _syncTarget();
    _notify();
    try {
      await _validateFile(picked);
      _selectedFile = picked;
      _fileError = null;
      _syncTarget();
      await _discardPickedFile(previous);
    } on ConversionException catch (error) {
      _selectedFile = null;
      _fileError = error.message;
      _syncTarget();
      await _discardPickedFile(picked);
      await _discardPickedFile(previous);
    } catch (_) {
      _selectedFile = null;
      _fileError = '无法读取此文件，请重新选择。';
      _syncTarget();
      await _discardPickedFile(picked);
      await _discardPickedFile(previous);
    } finally {
      _checkingFile = false;
      _notify();
    }
  }

  Future<void> _validateFile(SelectedThemeFile file) async {
    final readers = catalog.readers;
    if (!readers.any((platform) => _matchesExtension(file.name, platform))) {
      final extensions = <String>{
        for (final platform in readers) ...platform.extensions,
      };
      throw ConversionException(
        'invalid_request',
        '当前仅支持 ${extensions.join('、')} 图标主题。请选择原始主题包，不要通过修改扩展名伪装格式。',
      );
    }
    if (file.size <= 0) {
      throw const ConversionException(
        'invalid_request',
        '所选文件为空，无法读取主题。请重新导出或选择完整的主题文件。',
      );
    }
    if (file.size > LocalEngineLimits.maxInputBytes) {
      throw ConversionException(
        'invalid_request',
        '文件为 ${formatBytes(file.size)}，超过 ${formatBytes(LocalEngineLimits.maxInputBytes)} 的本地处理上限。请选择较小的完整主题。',
      );
    }
    if (file.name.toLowerCase().endsWith('.mtz')) {
      final source = File(file.path);
      if (!await source.exists()) {
        throw const ConversionException('invalid_request', '无法读取所选文件，请重新选择。');
      }
      final handle = await source.open();
      try {
        final header = await handle.read(4);
        final signature =
            header.length == 4 &&
            header[0] == 0x50 &&
            header[1] == 0x4B &&
            ((header[2] == 0x03 && header[3] == 0x04) ||
                (header[2] == 0x05 && header[3] == 0x06) ||
                (header[2] == 0x07 && header[3] == 0x08));
        if (!signature) {
          throw const ConversionException(
            'source_format',
            '此 .mtz 文件缺少 ZIP 容器签名，可能已损坏或只是改了扩展名。请选择原始主题包。',
          );
        }
      } finally {
        await handle.close();
      }
    }
  }

  Future<void> removeFile() async {
    if (isLocked || _checkingFile) return;
    final previous = _selectedFile;
    _selectedFile = null;
    _fileError = null;
    _formError = null;
    _syncTarget();
    _notify();
    await _discardPickedFile(previous);
  }

  void setSource(String id) {
    if (isLocked || _checkingFile) return;
    if (id != 'auto' && !catalog.readers.any((platform) => platform.id == id)) {
      return;
    }
    if (_source == id) return;
    _source = id;
    _formError = null;
    _syncTarget();
    _notify();
  }

  void setTarget(String id) {
    if (isLocked || _checkingFile) return;
    final targets = direction.targets;
    if (!targets.any((platform) => platform.id == id)) return;
    if (_target == id) return;
    _target = id;
    _iconMargin = catalog.byId(id)?.margin?.defaultValue;
    _formError = null;
    _notify();
  }

  void _syncTarget() {
    final targets = direction.targets;
    final previous = _target;
    if (!targets.any((platform) => platform.id == _target)) {
      _target = targets.length == 1 ? targets.first.id : '';
    }
    if (_target != previous) {
      _iconMargin = _targetPlatform?.margin?.defaultValue;
    }
    final spec = marginSpec;
    if (spec == null) {
      _iconMargin = null;
    } else if (_iconMargin != null) {
      _iconMargin = _iconMargin!.clamp(spec.min, spec.max);
    }
  }

  void setIconMargin(double value) {
    if (isLocked) return;
    final spec = marginSpec;
    if (spec == null) return;
    final next = value.round().clamp(spec.min, spec.max);
    if (_iconMargin == next) return;
    _iconMargin = next;
    _notify();
  }

  void setDryRun(bool value) {
    if (isLocked) return;
    if (_dryRun == value) return;
    _dryRun = value;
    _notify();
  }

  void setMetadata(String key, String value) {
    if (isLocked || !metadataKeys.contains(key)) return;
    _metadata[key] = value;
  }

  void nextStep() {
    if (!canContinueFromFile || isLocked) return;
    _formError = null;
    _step = 2;
    _notify();
  }

  void previousStep() {
    if (_step == 1) return;
    _formError = null;
    _step = 1;
    _notify();
  }

  void goToStep(int step) {
    if (step == 2) {
      nextStep();
    } else if (step == 1) {
      previousStep();
    }
  }

  void selectTab(int index) {
    if (index < 0 || index > 2 || _activeTab == index) return;
    _activeTab = index;
    _notify();
  }

  Future<bool> openSourceSite() async {
    try {
      return await gateway.openExternalUrl('https://www.mtztheme.com/');
    } catch (_) {
      return false;
    }
  }

  // ------------------------------------------------------------- conversion
  Future<void> submitJob() async {
    if (isLocked || _checkingFile) return;
    if (!canSubmit) {
      _formError = fileStepHint;
      _notify();
      return;
    }
    final dataDir = _dataDir;
    if (dataDir == null) {
      _formError = '本地存储尚未准备好，请稍后重试。';
      _notify();
      return;
    }
    final file = _selectedFile!;
    final strategyJson = _mappingJson;
    final overrides = MetadataOverrides(
      title: _metadata['title'] ?? '',
      titleEn: _metadata['titleEn'] ?? '',
      designer: _metadata['designer'] ?? '',
      version: _metadata['version'] ?? '',
      briefInfo: _metadata['briefInfo'] ?? '',
      briefInfoEn: _metadata['briefInfoEn'] ?? '',
    );
    final id = _newJobId();
    final jobDir = Directory(p.join(dataDir.path, 'jobs', id));
    final artifactsDir = Directory(p.join(jobDir.path, 'artifacts'));
    final workDir = Directory(p.join(jobDir.path, 'work'));
    _preparing = true;
    _formError = null;
    _notify();
    try {
      await artifactsDir.create(recursive: true);
      await workDir.create(recursive: true);
    } catch (_) {
      _preparing = false;
      _formError = '无法创建本地任务目录，请检查设备存储空间后重试。';
      _notify();
      return;
    }
    final job = JobSnapshot(
      id: id,
      status: 'running',
      progress: 0,
      stage: '准备本地转换',
      filename: file.name,
      source: 'xiaomi',
      target: _target,
      dryRun: _dryRun,
      createdAt: _now(),
    );
    _preparing = false;
    _taskNotice = null;
    _formError = null;
    _job = job;
    _activeTab = 1;
    _notify();
    try {
      await _saveCurrentRecord(job);
    } catch (_) {
      await _failJob(job, 'storage_error', '无法写入本地任务记录，请检查设备存储空间。');
      return;
    }

    try {
      final result = await runner.run(
        request: ConversionRequest(
          inputPath: file.path,
          outputDir: artifactsDir.path,
          workDir: workDir.path,
          dryRun: job.dryRun,
          metadata: overrides,
          iconMargin: marginSpec == null ? null : iconMargin,
        ),
        mappingJson: strategyJson,
        onProgress: (percent, stage) {
          if (_disposed) return;
          final current = _job;
          if (current == null || current.id != id || !current.isActive) return;
          _job = current.copyWith(
            progress: percent.clamp(0, 100),
            stage: stage,
          );
          _notify();
        },
      );
      if (_disposed) return;
      final missing = result.dryRun
          ? false
          : result.artifacts.isEmpty ||
                result.artifacts.any(
                  (artifact) => !File(artifact.path).existsSync(),
                );
      if (missing) {
        await _failJob(job, 'validation_failed', '输出文件未生成完整，请重试。');
        return;
      }
      final completed = job.copyWith(
        status: 'succeeded',
        progress: 100,
        stage: result.dryRun ? '分析完成（未生成主题包）' : '转换完成',
        completedAt: _now(),
        result: result,
        clearError: true,
      );
      _job = completed;
      await _saveCurrentRecord(completed);
      await _deleteWorkDir(id);
      _selectedFile = null;
      _fileError = null;
      _syncTarget();
      await _discardPickedFile(file);
      _notify();
    } on ConversionException catch (error) {
      if (_disposed) return;
      await _failJob(job, error.code, error.message);
    } catch (_) {
      if (_disposed) return;
      await _failJob(job, 'internal_error', '转换失败，请检查主题格式或重试。');
    }
  }

  Future<void> _failJob(JobSnapshot base, String code, String message) async {
    final current = _job;
    final source = current != null && current.id == base.id ? current : base;
    final failed = source.copyWith(
      status: 'failed',
      stage: '转换失败',
      completedAt: _now(),
      error: JobErrorInfo(code: code, message: message),
    );
    _job = failed;
    try {
      await _saveCurrentRecord(failed);
    } catch (_) {
      // The in-memory failure state is still shown even if storage is full.
    }
    try {
      await _deleteWorkDir(base.id);
    } catch (_) {}
    final selected = _selectedFile;
    _selectedFile = null;
    _fileError = null;
    _syncTarget();
    await _discardPickedFile(selected);
    _notify();
  }

  Future<void> _discardPickedFile(SelectedThemeFile? file) async {
    if (file == null) return;
    try {
      await gateway.discardPickedFile(file);
    } catch (_) {}
  }

  Future<bool> shareArtifact(String kind) async {
    final artifact = _job?.result?.artifactFor(kind);
    if (artifact == null) return false;
    _taskNotice = null;
    _notify();
    try {
      await gateway.shareFile(
        path: artifact.path,
        subject: artifact.filename,
        mimeType: kind == 'report' ? 'text/plain' : 'application/octet-stream',
      );
      return true;
    } on ConversionException catch (error) {
      _taskNotice = error.message;
      _notify();
      return false;
    } catch (_) {
      _taskNotice = '无法打开系统分享面板，请稍后重试。';
      _notify();
      return false;
    }
  }

  Future<bool> deleteJob() async {
    final job = _job;
    if (job == null || job.isActive || _deleting) return false;
    _deleting = true;
    _taskNotice = null;
    _notify();
    try {
      await _deleteJobDirectory(job.id);
      await _clearCurrentRecord();
      final previous = _selectedFile;
      _job = null;
      _resetForm();
      await _discardPickedFile(previous);
      _activeTab = 0;
      _deleting = false;
      _notify();
      return true;
    } catch (_) {
      _deleting = false;
      _taskNotice = '清理本地任务文件失败，请稍后重试。';
      _notify();
      return false;
    }
  }

  /// Archives the current task and returns to the task list without leaving
  /// the task tab. A finished task stays available as the newest history entry
  /// and can be reopened from the list. Active tasks cannot be closed.
  Future<void> showTaskList() => _closeTask(goToWorkbench: false);

  /// Archives the current task and opens a fresh conversion on the workbench.
  Future<void> newTask() => _closeTask(goToWorkbench: true);

  Future<void> _closeTask({required bool goToWorkbench}) async {
    if (isLocked) return;
    final job = _job;
    var previous = _selectedFile;
    if (job != null) {
      try {
        if (job.isSucceeded) {
          _history.removeWhere((item) => item.id == job.id);
          _history.insert(0, job);
          await _writeHistoryRecord(job);
          await _trimHistory();
        } else {
          await _deleteJobDirectory(job.id);
        }
        await _clearCurrentRecord();
      } catch (_) {
        _taskNotice = '无法保存当前任务记录，请稍后重试。';
        _notify();
        return;
      }
      previous = _selectedFile;
    }
    _job = null;
    _taskNotice = null;
    _resetForm();
    await _discardPickedFile(previous);
    _activeTab = goToWorkbench ? 0 : 1;
    _notify();
  }

  Future<void> openHistoryJob(String id) async {
    if (_job != null || isLocked) return;
    final index = _history.indexWhere((item) => item.id == id);
    if (index < 0) return;
    final job = _history[index];
    final previous = _selectedFile;
    _history.removeAt(index);
    try {
      await _removeHistoryFile(id);
      await _saveCurrentRecord(job);
    } catch (_) {
      _history.insert(index, job);
      _taskNotice = '无法打开历史任务，请稍后重试。';
      _notify();
      return;
    }
    _job = job;
    _taskNotice = null;
    _resetForm();
    await _discardPickedFile(previous);
    _activeTab = 1;
    _notify();
  }

  Future<void> deleteHistoryJob(String id) async {
    final index = _history.indexWhere((item) => item.id == id);
    if (index < 0) return;
    final removed = _history.removeAt(index);
    try {
      await _removeHistoryFile(id);
      await _deleteJobDirectory(removed.id);
    } catch (_) {
      _taskNotice = '清理历史任务失败，请稍后重试。';
    }
    _notify();
  }

  void clearTaskNotice() {
    if (_taskNotice == null) return;
    _taskNotice = null;
    _notify();
  }

  void _resetForm() {
    _selectedFile = null;
    _checkingFile = false;
    _fileError = null;
    _formError = null;
    _source = 'auto';
    _target = catalog.writers.isNotEmpty ? catalog.writers.first.id : '';
    _iconMargin = catalog.byId(_target)?.margin?.defaultValue;
    _dryRun = false;
    _metadata.clear();
    _formGeneration++;
    _step = 1;
    _syncTarget();
  }

  // -------------------------------------------------------------- persistence
  String _newJobId() {
    final custom = jobIdGenerator;
    if (custom != null) return custom();
    final random = Random.secure();
    final suffix = List.generate(
      8,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    return '${_now().millisecondsSinceEpoch.toRadixString(16)}-$suffix';
  }

  DateTime _now() => now?.call() ?? DateTime.now();

  bool _isValidJobId(String id) => RegExp(r'^[0-9a-z-]{8,64}$').hasMatch(id);

  Future<void> _saveCurrentRecord(JobSnapshot job) async {
    final dataDir = _dataDir;
    if (dataDir == null) return;
    await _writeJsonAtomic(p.join(dataDir.path, 'last_job.json'), job.toJson());
  }

  Future<void> _clearCurrentRecord() async {
    final dataDir = _dataDir;
    if (dataDir == null) return;
    final file = File(p.join(dataDir.path, 'last_job.json'));
    if (await file.exists()) await file.delete();
  }

  Future<void> _writeHistoryRecord(JobSnapshot job) async {
    final dataDir = _dataDir;
    if (dataDir == null) return;
    final path = p.join(dataDir.path, 'history', '${job.id}.json');
    await _writeJsonAtomic(path, job.toJson());
  }

  Future<void> _removeHistoryFile(String id) async {
    final dataDir = _dataDir;
    if (dataDir == null) return;
    final file = File(p.join(dataDir.path, 'history', '$id.json'));
    if (await file.exists()) await file.delete();
  }

  Future<void> _writeJsonAtomic(String path, Object? value) async {
    final target = File(path);
    await target.parent.create(recursive: true);
    final temporary = File('$path.tmp');
    await temporary.writeAsString(jsonEncode(value), flush: true);
    await replaceFile(temporary, target);
  }

  Future<void> _trimHistory() async {
    while (_history.length > LocalEngineLimits.historyLimit) {
      final removed = _history.removeLast();
      await _removeHistoryRecord(removed.id);
    }
  }

  Future<void> _removeHistoryRecord(String id) async {
    await _removeHistoryFile(id);
    await _deleteJobDirectory(id);
  }

  Future<void> _deleteJobDirectory(String id) async {
    final dataDir = _dataDir;
    if (dataDir == null || !_isValidJobId(id)) return;
    final dir = Directory(p.join(dataDir.path, 'jobs', id));
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  Future<void> _deleteWorkDir(String id) async {
    final dataDir = _dataDir;
    if (dataDir == null || !_isValidJobId(id)) return;
    final dir = Directory(p.join(dataDir.path, 'jobs', id, 'work'));
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  bool _jobOutputsExist(JobSnapshot job) {
    if (job.status == 'failed') return true;
    final result = job.result;
    if (result == null) return job.isActive;
    if (result.dryRun) return true;
    final artifacts = result.artifacts;
    if (artifacts.isEmpty) return false;
    return artifacts.every((artifact) => File(artifact.path).existsSync());
  }

  bool _matchesExtension(String filename, PlatformInfo platform) {
    final lower = filename.toLowerCase();
    return platform.extensions.any(
      (extension) => lower.endsWith(extension.toLowerCase()),
    );
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

String formatBytes(int? value) {
  if (value == null || value < 0) return '大小未知';
  if (value < 1024) return '$value B';
  const units = ['KB', 'MB', 'GB', 'TB'];
  var amount = value / 1024;
  var unit = 0;
  while (amount >= 1024 && unit < units.length - 1) {
    amount /= 1024;
    unit++;
  }
  final digits = amount < 10 ? 1 : 0;
  return '${_withThousands(amount, digits)} ${units[unit]}';
}

String _withThousands(double value, int fractionDigits) {
  final fixed = value.toStringAsFixed(fractionDigits);
  final parts = fixed.split('.');
  final whole = parts.first;
  final buffer = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) buffer.write(',');
    buffer.write(whole[i]);
  }
  if (parts.length > 1) buffer.write('.${parts[1]}');
  return buffer.toString();
}
