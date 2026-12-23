/// In-app update checks backed by a static manifest in the GitHub repository.
///
/// The manifest is served by GitHub raw with jsDelivr as a mirror, so checking
/// for updates never depends on the rate-limited GitHub REST API. Releases are
/// built and published by the Android GitHub Actions workflow. The manifest
/// may also list HTTPS download mirrors; the app verifies the APK's size and
/// SHA-256 before handing it to Android's system installer.
library;

import 'dart:async';
import 'dart:convert';

import 'strategy_sync.dart';

const appUpdateManifestSchema = 1;
const maxUpdateManifestBytes = 64 * 1024;
const maxUpdateNotesLength = 2000;
const maxUpdateMirrors = 6;

const defaultUpdateManifestUrls = <String>[
  'https://raw.githubusercontent.com/mocehu/themeshift/main/updates/android.json',
  'https://cdn.jsdelivr.net/gh/mocehu/themeshift@main/updates/android.json',
];

final _versionPattern = RegExp(r'^[0-9]+(\.[0-9]+){1,3}$');
final _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');

/// A user-readable failure while checking for an application update.
class UpdateCheckException implements Exception {
  const UpdateCheckException(this.message);

  final String message;

  @override
  String toString() => 'UpdateCheckException: $message';
}

/// A published Android build described by the cloud update manifest.
class AppRelease {
  const AppRelease({
    required this.version,
    required this.versionCode,
    required this.apkUrl,
    required this.sha256,
    required this.size,
    this.mirrors = const [],
    this.publishedAt,
    this.notes = '',
  });

  final String version;
  final int versionCode;
  final Uri apkUrl;

  /// Extra HTTPS download sources in preference order. Older manifests have
  /// no mirrors and keep working with [apkUrl] alone.
  final List<Uri> mirrors;
  final String sha256;
  final int size;
  final DateTime? publishedAt;
  final String notes;

  /// Every download source, primary first, without duplicate URLs.
  List<Uri> get downloadUrls {
    final seen = <String>{};
    return [
      for (final uri in [apkUrl, ...mirrors])
        if (seen.add(uri.toString())) uri,
    ];
  }

  factory AppRelease.fromJson(Object? value) {
    if (value is! Map) {
      throw const UpdateCheckException('更新清单格式无效。');
    }
    final map = value.map((key, item) => MapEntry(key.toString(), item));
    if (map['schema'] != appUpdateManifestSchema) {
      throw const UpdateCheckException('更新清单格式版本不受支持，请稍后重试。');
    }
    if (map['platform'] != 'android') {
      throw const UpdateCheckException('更新清单与当前平台不匹配。');
    }
    final version = map['version'];
    if (version is! String || !_versionPattern.hasMatch(version)) {
      throw const UpdateCheckException('更新清单缺少有效的版本号。');
    }
    final versionCode = map['version_code'];
    if (versionCode is! int || versionCode <= 0) {
      throw const UpdateCheckException('更新清单缺少有效的构建编号。');
    }
    final rawUrl = map['apk_url'];
    if (rawUrl is! String || rawUrl.length > 1024) {
      throw const UpdateCheckException('更新清单缺少有效的安装包地址。');
    }
    final apkUrl = Uri.tryParse(rawUrl);
    if (apkUrl == null || apkUrl.scheme != 'https' || apkUrl.host.isEmpty) {
      throw const UpdateCheckException('更新清单缺少有效的安装包地址。');
    }
    final rawMirrors = map['apk_mirrors'];
    final mirrors = <Uri>[];
    if (rawMirrors != null) {
      if (rawMirrors is! List || rawMirrors.length > maxUpdateMirrors) {
        throw const UpdateCheckException('更新清单的安装包镜像地址无效。');
      }
      final seen = <String>{apkUrl.toString()};
      for (final item in rawMirrors) {
        if (item is! String || item.length > 1024) {
          throw const UpdateCheckException('更新清单的安装包镜像地址无效。');
        }
        final mirror = Uri.tryParse(item);
        if (mirror == null || mirror.scheme != 'https' || mirror.host.isEmpty) {
          throw const UpdateCheckException('更新清单的安装包镜像地址无效。');
        }
        if (seen.add(mirror.toString())) mirrors.add(mirror);
      }
    }
    final hash = map['sha256'];
    if (hash is! String || !_sha256Pattern.hasMatch(hash)) {
      throw const UpdateCheckException('更新清单缺少有效的校验值。');
    }
    final size = map['size'];
    if (size is! int || size <= 0 || size > 300 * 1024 * 1024) {
      throw const UpdateCheckException('更新清单的安装包大小无效。');
    }
    final publishedAtRaw = map['published_at'];
    DateTime? publishedAt;
    if (publishedAtRaw != null) {
      if (publishedAtRaw is! String) {
        throw const UpdateCheckException('更新清单的发布时间无效。');
      }
      publishedAt = DateTime.tryParse(publishedAtRaw);
      if (publishedAt == null) {
        throw const UpdateCheckException('更新清单的发布时间无效。');
      }
    }
    final notes = map['notes'];
    if (notes != null &&
        (notes is! String || notes.length > maxUpdateNotesLength)) {
      throw const UpdateCheckException('更新清单的版本说明无效。');
    }
    return AppRelease(
      version: version,
      versionCode: versionCode,
      apkUrl: apkUrl,
      mirrors: List.unmodifiable(mirrors),
      sha256: hash,
      size: size,
      publishedAt: publishedAt,
      notes: notes is String ? notes : '',
    );
  }
}

class UpdateCheckResult {
  const UpdateCheckResult({
    required this.release,
    required this.updateAvailable,
    required this.message,
    required this.checkedAt,
  });

  final AppRelease release;
  final bool updateAvailable;
  final String message;
  final DateTime checkedAt;
}

/// Fetches the signed update manifest and compares it to the running version.
class UpdateChecker {
  UpdateChecker({
    StrategyFetcher? fetcher,
    this.manifestUrls = defaultUpdateManifestUrls,
    this.appVersion = '1.6.0',
    DateTime Function()? now,
  }) : fetcher = fetcher ?? const HttpStrategyFetcher(),
       _now = now ?? DateTime.now;

  /// Reuses the same bounded HTTPS downloader as the strategy sync.
  final StrategyFetcher fetcher;
  final List<String> manifestUrls;
  final String appVersion;
  final DateTime Function() _now;

  /// Tries each manifest mirror in order. Throws [UpdateCheckException] when
  /// no mirror returned a valid manifest.
  Future<UpdateCheckResult> check() async {
    final checkedAt = _now();
    Object? lastError;
    for (final rawUrl in manifestUrls) {
      try {
        final manifestUri = Uri.tryParse(rawUrl);
        if (manifestUri == null || manifestUri.scheme != 'https') {
          throw const UpdateCheckException('应用更新地址必须使用 HTTPS。');
        }
        final List<int> bytes;
        try {
          bytes = await fetcher.fetch(
            manifestUri,
            maxBytes: maxUpdateManifestBytes,
          );
        } on StrategySyncException {
          throw const UpdateCheckException('无法连接应用更新服务，请检查网络后重试。');
        }
        Object? decoded;
        try {
          decoded = jsonDecode(utf8.decode(bytes));
        } catch (_) {
          throw const UpdateCheckException('更新清单不是有效的文本。');
        }
        final release = AppRelease.fromJson(decoded);
        final comparison = compareStrategyVersions(release.version, appVersion);
        if (comparison > 0) {
          return UpdateCheckResult(
            release: release,
            updateAvailable: true,
            message: '发现新版本 ${release.version}，可以下载并安装更新。',
            checkedAt: checkedAt,
          );
        }
        return UpdateCheckResult(
          release: release,
          updateAvailable: false,
          message: '当前已是最新版本（$appVersion）。',
          checkedAt: checkedAt,
        );
      } on UpdateCheckException catch (error) {
        lastError = error;
      } catch (_) {
        lastError = const UpdateCheckException('应用更新服务暂时不可用，请稍后重试。');
      }
    }
    throw lastError is UpdateCheckException
        ? lastError
        : const UpdateCheckException('应用更新服务暂时不可用，请稍后重试。');
  }
}
