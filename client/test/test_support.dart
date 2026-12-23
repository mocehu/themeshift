import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:themeshift_client/core/conversion_runner.dart';
import 'package:themeshift_client/core/converter.dart';
import 'package:themeshift_client/core/file_gateway.dart';
import 'package:themeshift_client/core/mapping.dart';
import 'package:themeshift_client/core/models.dart';
import 'package:themeshift_client/core/strategy_sync.dart';
import 'package:themeshift_client/core/update_check.dart';
import 'package:themeshift_client/core/update_download.dart';
import 'package:themeshift_client/core/zip_safety.dart';

String loadMappingJson() =>
    File('assets/mappings/xiaomi_to_honor.json').readAsStringSync();

PackageMap loadMapping() => PackageMap.fromJson(jsonDecode(loadMappingJson()));

String strategyJsonWithVersion(
  String version, {
  Map<String, List<String>>? appMap,
}) {
  final data = (jsonDecode(loadMappingJson()) as Map).cast<String, Object?>();
  data['version'] = version;
  if (appMap != null) {
    final existing = (data['system_app_map'] as Map).cast<String, Object?>();
    existing.addAll(appMap);
    data['system_app_map'] = existing;
  }
  return jsonEncode(data);
}

String strategyManifestJson({
  required String version,
  required String strategyJson,
  String url = 'xiaomi_to_honor.json',
  String minAppVersion = '1.3.0',
  String? sha256,
  int? size,
}) {
  final bytes = utf8.encode(strategyJson);
  return jsonEncode({
    'schema': 1,
    'updated_at': '2026-12-23T00:00:00Z',
    'strategies': [
      {
        'id': strategyId,
        'version': version,
        'url': url,
        'sha256': sha256 ?? sha256Hex(bytes),
        'size': size ?? bytes.length,
        'min_app_version': minAppVersion,
        'notes': '测试策略',
      },
    ],
  });
}

String updateManifestJson({
  String version = '1.5.1',
  int versionCode = 6,
  String apkUrl = '',
  String? sha256,
  int size = 38000000,
  String notes = '测试版本',
  List<String> mirrorUrls = const [],
}) {
  return jsonEncode({
    'schema': 1,
    'platform': 'android',
    'version': version,
    'version_code': versionCode,
    'apk_url': apkUrl.isEmpty
        ? 'https://github.com/mocehu/themeshift/releases/download/'
              'v$version/ThemeShift-Android-$version.apk'
        : apkUrl,
    'sha256': sha256 ?? 'a' * 64,
    'size': size,
    'published_at': '2026-12-23T08:00:00Z',
    'notes': notes,
    if (mirrorUrls.isNotEmpty) 'apk_mirrors': mirrorUrls,
  });
}

Directory createTempDirectory([String prefix = 'themeshift-test-']) =>
    Directory.systemTemp.createTempSync(prefix);

class DirectConversionRunner implements ConversionRunner {
  DirectConversionRunner(this.mapping);

  final PackageMap mapping;

  @override
  Future<ConversionResult> run({
    required ConversionRequest request,
    required String mappingJson,
    required ProgressCallback onProgress,
  }) {
    return LocalConversionEngine(
      mapping,
    ).convert(request, onProgress: onProgress);
  }
}

class ControlledConversionRunner implements ConversionRunner {
  Completer<ConversionResult>? completer;
  ConversionResult? nextResult;
  ConversionException? nextError;
  final List<(int, String)> progressEvents = [];
  ConversionRequest? lastRequest;

  @override
  Future<ConversionResult> run({
    required ConversionRequest request,
    required String mappingJson,
    required ProgressCallback onProgress,
  }) async {
    lastRequest = request;
    onProgress(10, '读取源主题 (Xiaomi / MIUI)');
    progressEvents.add((10, '读取源主题 (Xiaomi / MIUI)'));
    if (nextError != null) throw nextError!;
    if (completer != null) {
      return completer!.future;
    }
    return nextResult!;
  }
}

/// Serves canned strategy responses so tests never touch the network.
class FakeStrategyFetcher implements StrategyFetcher {
  final Map<String, Uint8List> responses = {};
  final List<Uri> requested = [];
  Object? error;
  Completer<void>? hold;

  void putText(String url, String body) {
    responses[url] = Uint8List.fromList(utf8.encode(body));
  }

  @override
  Future<Uint8List> fetch(Uri uri, {required int maxBytes}) async {
    requested.add(uri);
    if (hold != null) await hold!.future;
    final response = responses[uri.toString()];
    if (response != null) return response;
    throw error ?? const StrategySyncException('无法连接云端策略服务，请检查网络后重试。');
  }
}

class FakeDeviceFileGateway implements DeviceFileGateway {
  FakeDeviceFileGateway({required this.dataDir, this.pickedFile});

  Directory dataDir;
  SelectedThemeFile? pickedFile;
  bool openUrlResult = true;
  bool failShare = false;
  int pickCount = 0;
  int cleanupCount = 0;
  final List<String> discardedPaths = [];
  final List<String> openedUrls = [];
  String? sharedPath;
  String? sharedSubject;
  String? sharedMimeType;
  ApkInstallOutcome installOutcome = ApkInstallOutcome.started;
  final List<String> installedPaths = [];
  Directory? _updateDirectory;

  @override
  Future<Directory> appDataDirectory() async {
    await dataDir.create(recursive: true);
    return dataDir;
  }

  @override
  Future<bool> openExternalUrl(String url) async {
    openedUrls.add(url);
    return openUrlResult;
  }

  @override
  Future<SelectedThemeFile?> pickThemeFile() async {
    pickCount++;
    return pickedFile;
  }

  @override
  Future<void> discardPickedFile(SelectedThemeFile file) async {
    discardedPaths.add(file.path);
  }

  @override
  Future<void> cleanupPickedFiles() async {
    cleanupCount++;
  }

  @override
  Future<void> shareFile({
    required String path,
    required String subject,
    required String mimeType,
  }) async {
    if (failShare) {
      throw const ConversionException('invalid_request', '系统分享面板不可用。');
    }
    sharedPath = path;
    sharedSubject = subject;
    sharedMimeType = mimeType;
  }

  @override
  Future<Directory> updateDownloadDirectory() async {
    final directory =
        _updateDirectory ??
        Directory(p.join(dataDir.parent.path, 'update-cache'));
    _updateDirectory = directory;
    await directory.create(recursive: true);
    return directory;
  }

  @override
  Future<ApkInstallOutcome> installUpdateApk(String path) async {
    installedPaths.add(path);
    return installOutcome;
  }
}

/// Simulates mirror download progress without network or disk writes.
class FakeUpdateDownloader implements UpdateDownloader {
  final List<AppRelease> releases = [];
  final List<Directory> directories = [];
  int downloadCount = 0;
  Completer<void>? hold;
  Object? error;

  @override
  Future<String> download(
    AppRelease release, {
    required Directory directory,
    required UpdateProgressCallback onProgress,
  }) async {
    downloadCount++;
    releases.add(release);
    directories.add(directory);
    final sourceCount = release.downloadUrls.length;
    onProgress(
      UpdateDownloadProgress(
        received: 0,
        total: release.size,
        sourceIndex: 0,
        sourceCount: sourceCount,
      ),
    );
    onProgress(
      UpdateDownloadProgress(
        received: release.size ~/ 2,
        total: release.size,
        sourceIndex: 0,
        sourceCount: sourceCount,
      ),
    );
    if (hold != null) await hold!.future;
    if (error != null) throw error!;
    await directory.create(recursive: true);
    final file = File(
      p.join(directory.path, 'ThemeShift-Android-${release.version}.apk'),
    );
    await file.writeAsBytes(List<int>.filled(1024, 1));
    onProgress(
      UpdateDownloadProgress(
        received: release.size,
        total: release.size,
        sourceIndex: 0,
        sourceCount: sourceCount,
      ),
    );
    return file.path;
  }
}

Uint8List solidPng({
  int width = 240,
  int height = 240,
  int r = 220,
  int g = 60,
  int b = 60,
  int a = 255,
}) {
  final image = img.Image(
    width: width,
    height: height,
    format: img.Format.uint8,
    numChannels: 4,
  );
  img.fill(image, color: img.ColorRgba8(r, g, b, a));
  return img.encodePng(image);
}

String _xmlEscape(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');

/// Build a synthetic Xiaomi-shaped MTZ with the same bounded ZIP writer the app
/// uses. Useful for margin, dynamic-asset and archive-layout tests.
Future<String> buildMtz(
  Directory root, {
  String name = 'demo.mtz',
  String title = '测试主题',
  String designer = '测试作者',
  Map<String, Uint8List>? icons,
  Map<String, Uint8List>? dynamic = const {},
  bool nestedIcons = true,
  String iconPrefix = 'res/drawable-xxhdpi',
  String? descriptionXml,
}) async {
  final iconMap =
      icons ??
      {
        'com.miui.calculator': solidPng(),
        'com.tencent.mm': solidPng(r: 42, g: 168, b: 98),
        'com.taobao.taobao': solidPng(r: 255, g: 132, b: 36),
      };
  final description =
      descriptionXml ??
      '<?xml version="1.0" encoding="utf-8"?>\n'
          '<theme>\n'
          '  <title>${_xmlEscape(title)}</title>\n'
          '  <author>${_xmlEscape(designer)}</author>\n'
          '</theme>\n';
  final outer = p.join(root.path, name);
  if (nestedIcons) {
    final inner = p.join(
      root.path,
      'inner-${DateTime.now().microsecondsSinceEpoch}.zip',
    );
    await writeZip(inner, [
      for (final entry in iconMap.entries)
        ZipWriteEntry.file('$iconPrefix/${entry.key}.png', bytes: entry.value),
      for (final entry in (dynamic ?? {}).entries)
        ZipWriteEntry.file('dynamic_icons/${entry.key}', bytes: entry.value),
    ]);
    await writeZip(outer, [
      ZipWriteEntry.file('description.xml', bytes: utf8.encode(description)),
      ZipWriteEntry.file('icons', sourcePath: inner),
    ]);
  } else {
    await writeZip(outer, [
      ZipWriteEntry.file('description.xml', bytes: utf8.encode(description)),
      for (final entry in iconMap.entries)
        ZipWriteEntry.file(
          'icons/$iconPrefix/${entry.key}.png',
          bytes: entry.value,
        ),
      for (final entry in (dynamic ?? {}).entries)
        ZipWriteEntry.file(
          'icons/dynamic_icons/${entry.key}',
          bytes: entry.value,
        ),
    ]);
  }
  return outer;
}

SelectedThemeFile selectedFileFor(String path, {String? name}) {
  final file = File(path);
  return SelectedThemeFile(
    path: path,
    name: name ?? p.basename(path),
    size: file.lengthSync(),
  );
}
