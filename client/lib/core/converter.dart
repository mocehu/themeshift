/// The offline conversion engine: Xiaomi `.mtz` icons -> HONOR `.hnt`.
///
/// This is a Dart port of the Python toolkit's transport-independent core. It
/// performs all reads, mappings, image work, packaging and self-verification on
/// the device; no server or network access is involved.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import 'imaging.dart';
import 'mapping.dart';
import 'models.dart';
import 'naming.dart';
import 'zip_safety.dart';

class PreviewSpec {
  const PreviewSpec({
    required this.filename,
    required this.width,
    required this.height,
    required this.columns,
    required this.rows,
    required this.iconSize,
    this.start = 0,
  });

  final String filename;
  final int width;
  final int height;
  final int columns;
  final int rows;
  final int iconSize;
  final int start;
}

class HonorProfile {
  static const canvas = 192;
  static const defaultContent = 172;
  static const defaultMargin = 10;
  static const minMargin = 0;
  static const maxMargin = 72;
  static const outputExtension = '.hnt';
  // Exported file names stay ASCII so every share/save target can handle them.
  static const outputSuffix = '_honor_icons';
  static const reportSuffix = '_honor_icon_mapping';
  static const descriptionVersion = '1.0.0';
  static const defaultBriefEn = 'Icon theme for HONOR.';
  static const extraContentFlag = '5';
  static const previewBackground = '#F6F7FB';
  static const previews = <PreviewSpec>[
    PreviewSpec(
      filename: 'icon_small.jpg',
      width: 510,
      height: 345,
      columns: 3,
      rows: 2,
      iconSize: 100,
    ),
    PreviewSpec(
      filename: 'icon_small_1.jpg',
      width: 640,
      height: 640,
      columns: 2,
      rows: 2,
      iconSize: 200,
    ),
    PreviewSpec(
      filename: 'preview_icons_0.jpg',
      width: 1080,
      height: 2160,
      columns: 4,
      rows: 8,
      iconSize: 190,
    ),
    PreviewSpec(
      filename: 'preview_icons_1.jpg',
      width: 1080,
      height: 2160,
      columns: 4,
      rows: 8,
      iconSize: 190,
      start: 32,
    ),
  ];
}

class LocalConversionEngine {
  LocalConversionEngine(this.mapping);

  final PackageMap mapping;

  Future<ConversionResult> convert(
    ConversionRequest request, {
    void Function(int percent, String stage)? onProgress,
  }) async {
    void emit(int percent, String stage) => onProgress?.call(percent, stage);

    final input = File(request.inputPath);
    if (!input.existsSync()) {
      throw const ConversionException('invalid_request', '找不到所选的主题文件，请重新选择。');
    }
    final lowerName = request.inputPath.toLowerCase();
    if (!lowerName.endsWith('.mtz')) {
      throw const ConversionException(
        'invalid_request',
        '当前仅支持小米 .mtz 图标主题，请选择扩展名为 .mtz 的原始主题包。',
      );
    }
    final inputLength = input.lengthSync();
    if (inputLength <= 0) {
      throw const ConversionException('invalid_request', '所选文件为空，无法读取主题。');
    }
    if (inputLength > LocalEngineLimits.maxInputBytes) {
      throw ConversionException(
        'invalid_request',
        '主题文件为 ${_mibText(inputLength)}，超过 ${_mibText(LocalEngineLimits.maxInputBytes)} 的本地处理上限，请选择较小的主题。',
      );
    }
    Uint8List inputBytes;
    try {
      inputBytes = input.readAsBytesSync();
    } on FileSystemException {
      throw const ConversionException('invalid_request', '无法读取所选文件，请重新选择。');
    }
    if (!_hasZipSignature(inputBytes)) {
      throw const ConversionException(
        'source_format',
        '此 .mtz 文件缺少 ZIP 容器签名，可能已损坏或只是修改了扩展名。',
      );
    }

    final work = Directory(request.workDir);
    if (work.existsSync()) work.deleteSync(recursive: true);
    work.createSync(recursive: true);
    Directory(request.outputDir).createSync(recursive: true);

    emit(8, '读取源主题 (Xiaomi / MIUI)');
    final outer = SafeZip.open(inputBytes);
    final sourceMeta = _readSourceMeta(outer);
    final iconStore = _openIconStore(outer);
    emit(25, '解析图标与元数据');
    final theme = SourceTheme(
      meta: sourceMeta,
      staticIcons: _readStaticIcons(iconStore),
      dynamicAssets: _readDynamicAssets(iconStore),
    );
    final meta = request.metadata.apply(theme.meta);

    emit(35, '转换应用包名与模块资源');
    final normalized = applyPackageMap(theme, mapping);
    final warnings = <String>[
      '仅转换已协商的模块；主题内其他内容不会自动复制。',
      if (theme.dynamicAssets.length > normalized.stats.dynamic)
        '部分动态图标未匹配到目标角色，未复制；动态行为不保证跨厂商等价。',
    ];
    if (normalized.staticIcons.isEmpty && normalized.dynamicAssets.isEmpty) {
      throw const ConversionException(
        'invalid_request',
        '没有可输出的资源，请检查主题内容、映射与所选模块。',
      );
    }
    final contentSize = _resolveContentSize(request.iconMargin);
    final effectiveMargin = (HonorProfile.canvas - contentSize) ~/ 2;

    if (request.dryRun) {
      warnings.add('分析模式不构建目标包，尚未执行目标图像归一化与输出自检。');
      emit(100, '分析完成（未生成主题包）');
      return ConversionResult(
        meta: meta,
        stats: normalized.stats,
        staticIcons: normalized.staticIcons.length,
        dynamicAssets: normalized.dynamicAssets.length,
        warnings: warnings,
        report: normalized.report,
        dryRun: true,
        iconMargin: effectiveMargin,
      );
    }

    if (normalized.staticIcons.isEmpty) {
      throw const ConversionException('invalid_request', '没有可输出的图标，已中止打包。');
    }
    emit(55, '生成目标主题 (HONOR)');
    final iconsFilesDir = Directory(p.join(request.workDir, 'icon-files'))
      ..createSync(recursive: true);
    final dynamicDir = Directory(p.join(request.workDir, 'dynamic-icons'))
      ..createSync(recursive: true);
    final previewDir = Directory(p.join(request.workDir, 'preview'))
      ..createSync(recursive: true);
    final iconEntries = <ZipWriteEntry>[];
    final renderedStatic = <String>[];

    final sortedStaticPackages = normalized.staticIcons.keys.toList()..sort();
    final dynamicAssets = normalized.dynamicAssets;
    final sourceReferences = <String, int>{};
    for (final entry in normalized.staticIcons.values) {
      sourceReferences[entry] = (sourceReferences[entry] ?? 0) + 1;
    }
    for (final asset in dynamicAssets) {
      sourceReferences[asset.sourceEntryPath] =
          (sourceReferences[asset.sourceEntryPath] ?? 0) + 1;
    }
    void releaseIfLast(String sourceEntry) {
      final remaining = (sourceReferences[sourceEntry] ?? 1) - 1;
      sourceReferences[sourceEntry] = remaining;
      if (remaining <= 0) iconStore.release(sourceEntry);
    }

    final totalJobs = sortedStaticPackages.length + dynamicAssets.length;
    var completedJobs = 0;

    for (final package in sortedStaticPackages) {
      _requireSafe(package, '应用包名');
      final sourceEntry = normalized.staticIcons[package]!;
      final destination = p.join(iconsFilesDir.path, '$package.png');
      _normalizeEntry(
        iconStore: iconStore,
        sourceEntry: sourceEntry,
        destination: destination,
        contentSize: contentSize,
      );
      releaseIfLast(sourceEntry);
      iconEntries.add(
        ZipWriteEntry.file('$package.png', sourcePath: destination),
      );
      renderedStatic.add(destination);
      completedJobs++;
      emit(
        55 + ((completedJobs / totalJobs) * 24).round(),
        '归一化图标 $completedJobs/$totalJobs',
      );
    }
    for (final asset in dynamicAssets) {
      _requireSafe(asset.targetPackage, '动态图标包名');
      _requireSafe(asset.targetFilename, '动态图标文件名');
      final destination = p.join(
        dynamicDir.path,
        asset.targetPackage,
        asset.targetFilename,
      );
      Directory(p.dirname(destination)).createSync(recursive: true);
      _normalizeEntry(
        iconStore: iconStore,
        sourceEntry: asset.sourceEntryPath,
        destination: destination,
        contentSize: contentSize,
      );
      releaseIfLast(asset.sourceEntryPath);
      iconEntries.add(
        ZipWriteEntry.file(
          'dynamic_icons/${asset.targetPackage}/${asset.targetFilename}',
          sourcePath: destination,
        ),
      );
      completedJobs++;
      emit(
        55 + ((completedJobs / totalJobs) * 24).round(),
        '归一化图标 $completedJobs/$totalJobs',
      );
    }

    emit(80, '打包图标资源');
    final iconsArchive = p.join(request.workDir, 'icons');
    await writeZip(iconsArchive, iconEntries);

    final descriptionPath = p.join(request.workDir, 'description.xml');
    await writeTextLf(descriptionPath, _buildDescription(meta));

    emit(82, '渲染主题预览');
    renderedStatic.sort();
    for (var index = 0; index < HonorProfile.previews.length; index++) {
      final spec = HonorProfile.previews[index];
      renderGrid(
        iconPaths: renderedStatic,
        destination: p.join(previewDir.path, spec.filename),
        width: spec.width,
        height: spec.height,
        columns: spec.columns,
        rows: spec.rows,
        iconSize: spec.iconSize,
        start: spec.start,
        background: HonorProfile.previewBackground,
      );
      emit(
        82 + (((index + 1) / HonorProfile.previews.length) * 7).round(),
        '渲染主题预览 ${index + 1}/${HonorProfile.previews.length}',
      );
    }

    final previewFiles =
        previewDir
            .listSync()
            .whereType<File>()
            .where((file) => file.path.toLowerCase().endsWith('.jpg'))
            .toList()
          ..sort((a, b) => p.basename(a.path).compareTo(p.basename(b.path)));
    final stagedOutput = p.join(request.workDir, 'result.hnt');
    await writeZip(stagedOutput, [
      ZipWriteEntry.file('description.xml', sourcePath: descriptionPath),
      ZipWriteEntry.file('icons', sourcePath: iconsArchive),
      for (final preview in previewFiles)
        ZipWriteEntry.file(
          'preview/${p.basename(preview.path)}',
          sourcePath: preview.path,
        ),
    ]);

    emit(90, '验证目标主题');
    final validation = _verifyHonor(stagedOutput, contentSize: contentSize);
    if (!validation.ok) {
      throw ConversionException(
        'validation_failed',
        '目标主题自检失败，未发布输出。${validation.summary.join('；')}',
      );
    }

    final slug = truncateRunes(slugify(meta.title, asciiOnly: true), 80);
    final themeFilename =
        '$slug${HonorProfile.outputSuffix}${HonorProfile.outputExtension}';
    final reportFilename = '$slug${HonorProfile.reportSuffix}.txt';
    final themeOutput = p.join(request.outputDir, themeFilename);
    final reportOutput = p.join(request.outputDir, reportFilename);
    await _publishOutputs(
      outputDir: Directory(request.outputDir),
      stagedThemePath: stagedOutput,
      themeFilename: themeFilename,
      reportFilename: reportFilename,
      reportText: '${[...normalized.report, ...warnings].join('\n')}\n',
    );
    final themeSize = File(themeOutput).lengthSync();
    final reportSize = File(reportOutput).lengthSync();
    final result = ConversionResult(
      meta: meta,
      stats: normalized.stats,
      staticIcons: normalized.staticIcons.length,
      dynamicAssets: normalized.dynamicAssets.length,
      warnings: warnings,
      report: normalized.report,
      dryRun: false,
      iconMargin: effectiveMargin,
      canvasSize: HonorProfile.canvas,
      contentSize: contentSize,
      validation: validation,
      artifacts: [
        ArtifactInfo(
          kind: 'theme',
          filename: themeFilename,
          size: themeSize,
          path: themeOutput,
        ),
        ArtifactInfo(
          kind: 'report',
          filename: reportFilename,
          size: reportSize,
          path: reportOutput,
        ),
      ],
    );
    emit(100, '转换完成');
    return result;
  }
}

int _resolveContentSize(int? margin) {
  if (margin == null) return HonorProfile.defaultContent;
  if (margin < HonorProfile.minMargin || margin > HonorProfile.maxMargin) {
    throw ConversionException(
      'invalid_request',
      '图标边距必须是 ${HonorProfile.minMargin}–${HonorProfile.maxMargin} 之间的整数像素。',
    );
  }
  final content = HonorProfile.canvas - 2 * margin;
  final minimumContent = math.max(32, HonorProfile.canvas ~/ 4);
  if (content < minimumContent) {
    throw ConversionException(
      'invalid_request',
      '图标边距 ${margin}px 超出画布 ${HonorProfile.canvas}px 的可用范围，内容区至少保留 ${minimumContent}px。',
    );
  }
  return content;
}

void _requireSafe(String value, String label) {
  if (!isSafeComponent(value)) {
    throw ConversionException('invalid_request', '非法的$label：$value');
  }
}

void _normalizeEntry({
  required _IconStore iconStore,
  required String sourceEntry,
  required String destination,
  required int contentSize,
}) {
  final bytes = iconStore.read(sourceEntry);
  final png = normalizeIconToPng(
    bytes,
    sourceName: p.posix.basename(sourceEntry),
    canvasSize: HonorProfile.canvas,
    contentSize: contentSize,
  );
  final file = File(destination);
  file.parent.createSync(recursive: true);
  file.writeAsBytesSync(png, flush: true);
}

Future<void> _publishOutputs({
  required Directory outputDir,
  required String stagedThemePath,
  required String themeFilename,
  required String reportFilename,
  required String reportText,
}) async {
  final staging = await outputDir.createTemp('.themeshift-publish-');
  final themeTarget = File(p.join(outputDir.path, themeFilename));
  final reportTarget = File(p.join(outputDir.path, reportFilename));
  final targets = [themeTarget, reportTarget];
  final backups = <File, File>{};
  final installed = <File>[];
  try {
    final stagedTheme = File(p.join(staging.path, themeFilename));
    await File(stagedThemePath).copy(stagedTheme.path);
    final stagedReport = File(p.join(staging.path, reportFilename));
    await writeTextLf(stagedReport.path, reportText);

    for (final target in targets) {
      final type = await FileSystemEntity.type(target.path, followLinks: false);
      if (type != FileSystemEntityType.notFound &&
          type != FileSystemEntityType.file) {
        throw const ConversionException(
          'storage_error',
          '无法发布输出文件，请检查设备存储空间后重试。',
        );
      }
    }

    final suffix = p.basename(staging.path);
    for (final target in targets) {
      if (!await target.exists()) continue;
      final backup = File('${target.path}.themeshift-backup-$suffix');
      await target.rename(backup.path);
      backups[target] = backup;
    }
    final stagedFiles = [stagedTheme, stagedReport];
    for (var index = 0; index < targets.length; index++) {
      await stagedFiles[index].rename(targets[index].path);
      installed.add(targets[index]);
    }
    for (final backup in backups.values) {
      try {
        await backup.delete();
      } catch (_) {}
    }
  } catch (error) {
    for (final target in installed.reversed) {
      try {
        if (await target.exists()) await target.delete();
      } catch (_) {}
    }
    for (final entry in backups.entries) {
      try {
        if (await entry.key.exists()) await entry.key.delete();
        if (await entry.value.exists()) {
          await entry.value.rename(entry.key.path);
        }
      } catch (_) {}
    }
    if (error is ConversionException) rethrow;
    throw const ConversionException('storage_error', '无法发布输出文件，请检查设备存储空间后重试。');
  } finally {
    try {
      await staging.delete(recursive: true);
    } catch (_) {}
  }
}

String _mibText(int bytes) {
  final mib = bytes / (1024 * 1024);
  return mib == mib.roundToDouble()
      ? '${mib.round()} MB'
      : '${mib.toStringAsFixed(1)} MB';
}

bool _hasZipSignature(Uint8List bytes) {
  if (bytes.length < 4) return false;
  return bytes[0] == 0x50 &&
      bytes[1] == 0x4B &&
      ((bytes[2] == 3 && bytes[3] == 4) ||
          (bytes[2] == 5 && bytes[3] == 6) ||
          (bytes[2] == 7 && bytes[3] == 8));
}

// ---------------------------------------------------------------------------
// MTZ reading

abstract class _IconStore {
  Iterable<String> get names;
  Uint8List read(String name);
  void release(String name);
}

class _SafeZipIconStore implements _IconStore {
  _SafeZipIconStore(this._zip);

  final SafeZip _zip;

  @override
  Iterable<String> get names => _zip.names;

  @override
  Uint8List read(String name) => _zip.read(name);

  @override
  void release(String name) => _zip.release(name);
}

class _MemoryIconStore implements _IconStore {
  _MemoryIconStore(this._files);

  final Map<String, Uint8List> _files;

  @override
  Iterable<String> get names => _files.keys;

  @override
  Uint8List read(String name) {
    final bytes = _files[name];
    if (bytes == null) {
      throw ConversionException('source_format', '图标资源缺少条目 $name。');
    }
    return bytes;
  }

  @override
  void release(String name) {}
}

ThemeMeta _readSourceMeta(SafeZip outer) {
  if (!outer.contains('description.xml')) {
    throw const ConversionException(
      'source_format',
      '缺少条目 description.xml，它可能不是受支持的 MTZ 主题包。',
    );
  }
  final bytes = outer.read(
    'description.xml',
    maxBytes: LocalEngineLimits.maxTextBytes,
  );
  final text = _decodeText(bytes);
  XmlDocument document;
  try {
    document = XmlDocument.parse(text);
  } catch (error) {
    throw ConversionException(
      'source_format',
      'description.xml 不是合法 XML：$error',
    );
  }
  final elements = <XmlElement>[
    document.rootElement,
    ...document.rootElement.descendants.whereType<XmlElement>(),
  ];
  String pick(List<String> names) {
    for (final name in names) {
      for (final element in elements) {
        if (element.name.local != name) continue;
        final value = element.innerText.trim();
        if (value.isNotEmpty) return value;
      }
    }
    return '';
  }

  return ThemeMeta(
    title: pick(const ['title']),
    designer: pick(const ['designer', 'author']),
    version: pick(const ['version']),
    titleEn: pick(const ['title-en', 'titleEn', 'title_en']),
    briefInfo: pick(const ['description', 'briefInfo']),
    briefInfoEn: pick(const ['description-en', 'briefInfoEn']),
  );
}

String _decodeText(Uint8List bytes) {
  if (bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF) {
    return utf8.decode(Uint8List.sublistView(bytes, 3));
  }
  if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
    return _decodeUtf16(bytes, 2, littleEndian: true);
  }
  if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
    return _decodeUtf16(bytes, 2, littleEndian: false);
  }
  try {
    return utf8.decode(bytes).replaceFirst('\uFEFF', '');
  } on FormatException {
    return latin1.decode(bytes);
  }
}

String _decodeUtf16(Uint8List bytes, int start, {required bool littleEndian}) {
  final units = <int>[];
  for (var i = start; i + 1 < bytes.length; i += 2) {
    final value = littleEndian
        ? bytes[i] | (bytes[i + 1] << 8)
        : (bytes[i] << 8) | bytes[i + 1];
    units.add(value);
  }
  return String.fromCharCodes(units);
}

_IconStore _openIconStore(SafeZip outer) {
  if (outer.contains('icons')) {
    final bytes = outer.read(
      'icons',
      maxBytes: LocalEngineLimits.maxArchiveBytes,
    );
    return _SafeZipIconStore(SafeZip.open(bytes));
  }
  final files = <String, Uint8List>{};
  final names =
      outer.names
          .where((name) => name.startsWith('icons/') && !name.endsWith('/'))
          .toList()
        ..sort();
  for (final name in names) {
    files[name.substring('icons/'.length)] = outer.read(name);
  }
  if (files.isEmpty) {
    throw const ConversionException(
      'source_format',
      '缺少 icons 图标包或 icons/ 图标目录，它可能不是受支持的 MTZ 图标主题。',
    );
  }
  return _MemoryIconStore(files);
}

bool _fnmatch(String name, String pattern) {
  final buffer = StringBuffer('^');
  for (final rune in pattern.runes) {
    final char = String.fromCharCode(rune);
    if (char == '*') {
      buffer.write('.*');
    } else if (char == '?') {
      buffer.write('.');
    } else {
      buffer.write(RegExp.escape(char));
    }
  }
  buffer.write(r'$');
  return RegExp(buffer.toString(), dotAll: true).hasMatch(name);
}

String _stemOf(String path) {
  final base = p.posix.basename(path);
  final dot = base.lastIndexOf('.');
  return dot <= 0 ? base : base.substring(0, dot);
}

List<SourceStaticIcon> _readStaticIcons(_IconStore store) {
  final names = store.names.where((name) => name.endsWith('.png')).toList()
    ..sort();
  final icons = <SourceStaticIcon>[];
  final seen = <String>{};
  for (final path in names) {
    final parent = p.posix.dirname(path) == '.' ? '' : p.posix.dirname(path);
    if (parent == 'dynamic_icons' || parent.startsWith('dynamic_icons/')) {
      continue;
    }
    if (!_fnmatch(parent, 'res/drawable*')) continue;
    final stem = _stemOf(path);
    if (!seen.add(stem)) continue;
    icons.add(SourceStaticIcon(package: stem, entryPath: path));
  }
  if (icons.isNotEmpty) return icons;

  // Fallback scan for themes with a non-standard drawable layout.
  for (final path in names) {
    if (path.startsWith('dynamic_icons/')) continue;
    final stem = _stemOf(path);
    if (!seen.add(stem)) continue;
    icons.add(SourceStaticIcon(package: stem, entryPath: path));
  }
  return icons;
}

List<SourceDynamicAsset> _readDynamicAssets(_IconStore store) {
  final names =
      store.names
          .where(
            (name) =>
                name.startsWith('dynamic_icons/') && name.endsWith('.png'),
          )
          .toList()
        ..sort();
  final assets = <SourceDynamicAsset>[];
  for (final path in names) {
    final parts = path.split('/');
    if (parts.length < 3) continue;
    assets.add(
      SourceDynamicAsset(
        package: parts[parts.length - 2],
        filename: parts.last,
        entryPath: path,
      ),
    );
  }
  return assets;
}

// ---------------------------------------------------------------------------
// HONOR writing

String _escapeXml(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');

String _buildDescription(ThemeMeta meta) {
  final title = meta.title.isEmpty ? 'Icon' : meta.title;
  final titleEn = meta.titleEn.isNotEmpty
      ? meta.titleEn
      : (meta.title.isNotEmpty ? meta.title : 'Icon');
  final briefZh = meta.briefInfo.isNotEmpty ? meta.briefInfo : '$title荣耀图标主题。';
  final briefEn = meta.briefInfoEn.isNotEmpty
      ? meta.briefInfoEn
      : HonorProfile.defaultBriefEn;
  final version = meta.version.isNotEmpty
      ? meta.version
      : HonorProfile.descriptionVersion;
  final extra = <String, Object?>{
    'extraContentFlag': HonorProfile.extraContentFlag,
    'zh': <String, String>{'title': title, 'briefInfo': briefZh},
    'en': <String, String>{'title': titleEn, 'briefInfo': briefEn},
  };
  final extraJson = const JsonEncoder.withIndent('  ').convert(extra);
  return '<?xml version="1.0" encoding="utf-8"?>\n'
      '<HnTheme>\n'
      '  <title>${_escapeXml(title)}</title>\n'
      '  <designer>${_escapeXml(meta.designer)}</designer>\n'
      '  <version>${_escapeXml(version)}</version>\n'
      '  <briefInfo>${_escapeXml(briefZh)}</briefInfo>\n'
      '  <extra>\n'
      '${_escapeXml(extraJson)}\n'
      '  </extra>\n'
      '</HnTheme>\n';
}

ValidationReport _verifyHonor(String outputPath, {required int contentSize}) {
  final bytes = File(outputPath).readAsBytesSync();
  final outer = SafeZip.open(bytes);
  var dosAnomalies = 0;
  for (final entry in outer.inspection.entries) {
    if (!entry.hasDosAttributes) dosAnomalies++;
  }

  if (!outer.contains('icons')) {
    return ValidationReport(
      ok: false,
      summary: [
        '输出缺少 icons 图标归档',
        '预览图匹配=false 描述LF换行=false 无BOM=false extraContentFlag=null',
        'DOS属性异常=$dosAnomalies',
      ],
    );
  }
  final iconsBytes = outer.read(
    'icons',
    maxBytes: LocalEngineLimits.maxArchiveBytes,
  );
  final icons = SafeZip.open(iconsBytes);
  for (final entry in icons.inspection.entries) {
    if (!entry.hasDosAttributes) dosAnomalies++;
  }
  final pngNames = icons.names.where((name) => name.endsWith('.png')).toList()
    ..sort();
  var wrongCanvas = 0;
  var outsideContent = 0;
  final margin = (HonorProfile.canvas - contentSize) ~/ 2;
  final low = margin;
  final high = HonorProfile.canvas - margin;
  for (final name in pngNames) {
    final image = decodeRgba(icons.read(name), name: name);
    if (image.width != HonorProfile.canvas ||
        image.height != HonorProfile.canvas) {
      wrongCanvas++;
      continue;
    }
    final box = alphaBoundingBox(image);
    if (box != null &&
        (box.left < low ||
            box.top < low ||
            box.right > high ||
            box.bottom > high)) {
      outsideContent++;
    }
  }

  final previewSizes = <String, ({int width, int height})>{};
  for (final name in outer.names) {
    if (!name.startsWith('preview/') || name.endsWith('/')) continue;
    previewSizes[name] = imageDimensions(
      outer.read(name),
      name: p.posix.basename(name),
    );
  }
  final expected = <String, ({int width, int height})>{
    for (final spec in HonorProfile.previews)
      'preview/${spec.filename}': (width: spec.width, height: spec.height),
  };
  var previewsMatch = previewSizes.length == expected.length;
  if (previewsMatch) {
    for (final entry in expected.entries) {
      final actual = previewSizes[entry.key];
      if (actual == null ||
          actual.width != entry.value.width ||
          actual.height != entry.value.height) {
        previewsMatch = false;
        break;
      }
    }
  }

  final description = outer.contains('description.xml')
      ? outer.read('description.xml', maxBytes: LocalEngineLimits.maxTextBytes)
      : Uint8List(0);
  final descriptionLf = !description.contains(13);
  final descriptionBom =
      description.length >= 3 &&
      description[0] == 0xEF &&
      description[1] == 0xBB &&
      description[2] == 0xBF;
  String? extraFlag;
  try {
    final document = XmlDocument.parse(utf8.decode(description));
    XmlElement? extra;
    for (final element in document.descendants.whereType<XmlElement>()) {
      if (element.name.local == 'extra') {
        extra = element;
        break;
      }
    }
    if (extra != null) {
      final decoded = jsonDecode(extra.innerText.trim());
      if (decoded is Map && decoded['extraContentFlag'] != null) {
        extraFlag = decoded['extraContentFlag'].toString();
      }
    }
  } catch (_) {
    extraFlag = null;
  }

  final staticIcons = pngNames
      .where((name) => !name.startsWith('dynamic_icons/'))
      .length;
  final dynamicAssets = pngNames
      .where((name) => name.startsWith('dynamic_icons/'))
      .length;
  final ok =
      wrongCanvas == 0 &&
      outsideContent == 0 &&
      dosAnomalies == 0 &&
      previewsMatch &&
      descriptionLf &&
      !descriptionBom &&
      extraFlag != null;
  return ValidationReport(
    ok: ok,
    summary: [
      '静态图标=$staticIcons 动态资源=$dynamicAssets 画布异常=$wrongCanvas 内容区=${contentSize}px 越界=$outsideContent',
      '预览图匹配=$previewsMatch 描述LF换行=$descriptionLf 无BOM=${!descriptionBom} extraContentFlag=${extraFlag ?? 'null'}',
      'DOS属性异常=$dosAnomalies',
    ],
  );
}
