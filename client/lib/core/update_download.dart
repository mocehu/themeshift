/// Verified in-app download of Android update packages.
///
/// Every configured source is tried in order. A file is only handed to the
/// Android installer after its byte size and SHA-256 both match the update
/// manifest. Partial downloads stay under private app cache and are never
/// executed.
library;

import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'update_check.dart';

const maxUpdateApkBytes = 300 * 1024 * 1024;

/// A user-readable failure while downloading or verifying an update package.
class UpdateDownloadException implements Exception {
  const UpdateDownloadException(this.message);

  final String message;

  @override
  String toString() => 'UpdateDownloadException: $message';
}

class UpdateDownloadProgress {
  const UpdateDownloadProgress({
    required this.received,
    required this.total,
    required this.sourceIndex,
    required this.sourceCount,
  });

  final int received;
  final int total;
  final int sourceIndex;
  final int sourceCount;

  double get fraction {
    if (total <= 0) return 0;
    return (received / total).clamp(0.0, 1.0);
  }
}

typedef UpdateProgressCallback = void Function(UpdateDownloadProgress progress);

/// Downloads and verifies an update package. Injected so tests never touch the
/// network or the Android installer.
abstract class UpdateDownloader {
  /// Returns the path of a fully downloaded and verified APK.
  Future<String> download(
    AppRelease release, {
    required Directory directory,
    required UpdateProgressCallback onProgress,
  });
}

class HttpUpdateDownloader implements UpdateDownloader {
  const HttpUpdateDownloader({
    this.connectTimeout = const Duration(seconds: 8),
    this.readTimeout = const Duration(seconds: 18),
    this.createHttpClient,
  });

  final Duration connectTimeout;
  final Duration readTimeout;

  /// Overrides how each source creates its HTTP client. Production uses the
  /// platform default; local HTTPS tests can inject a client with a test CA.
  final HttpClient Function()? createHttpClient;

  @override
  Future<String> download(
    AppRelease release, {
    required Directory directory,
    required UpdateProgressCallback onProgress,
  }) async {
    if (release.size <= 0 || release.size > maxUpdateApkBytes) {
      throw const UpdateDownloadException('更新清单的安装包大小无效。');
    }
    final sources = release.downloadUrls;
    if (sources.isEmpty) {
      throw const UpdateDownloadException('更新清单缺少可用的安装包地址。');
    }
    try {
      await directory.create(recursive: true);
    } on FileSystemException {
      throw const UpdateDownloadException('无法在本机创建更新缓存目录，请检查存储空间后重试。');
    }
    final target = File(
      p.join(directory.path, 'ThemeShift-Android-${release.version}.apk'),
    );
    // Reuse an earlier verified download when the user retries installing.
    try {
      if (await target.exists() &&
          await target.length() == release.size &&
          await _sha256OfFile(target) == release.sha256) {
        onProgress(
          UpdateDownloadProgress(
            received: release.size,
            total: release.size,
            sourceIndex: 0,
            sourceCount: sources.length,
          ),
        );
        return target.path;
      }
      if (await target.exists()) await target.delete();
    } on FileSystemException {
      throw const UpdateDownloadException('无法访问本机的更新缓存，请检查存储空间后重试。');
    }

    for (var index = 0; index < sources.length; index++) {
      final source = sources[index];
      if (source.scheme != 'https' || source.host.isEmpty) continue;
      final part = File('${target.path}.$index.part');
      try {
        if (await part.exists()) await part.delete();
        await _downloadToFile(source, part, release, (received) {
          onProgress(
            UpdateDownloadProgress(
              received: received,
              total: release.size,
              sourceIndex: index,
              sourceCount: sources.length,
            ),
          );
        });
        if (await part.length() != release.size) {
          throw const UpdateDownloadException('安装包大小与清单不一致。');
        }
        if (await _sha256OfFile(part) != release.sha256) {
          throw const UpdateDownloadException('安装包校验失败。');
        }
        if (await target.exists()) await target.delete();
        await part.rename(target.path);
        return target.path;
      } on FileSystemException {
        await _deleteQuietly(part);
        throw const UpdateDownloadException('无法在本机保存安装包，请检查存储空间后重试。');
      } on Object {
        await _deleteQuietly(part);
        // Try the next mirror when this source failed, redirected badly,
        // timed out or returned bytes that did not verify.
      }
    }
    throw const UpdateDownloadException('所有下载线路均失败，请检查网络后重试，或在浏览器中打开下载页。');
  }

  Future<void> _downloadToFile(
    Uri uri,
    File part,
    AppRelease release,
    void Function(int received) onReceived,
  ) async {
    final client = (createHttpClient ?? HttpClient.new)()
      ..connectionTimeout = connectTimeout;
    try {
      final request = await client.getUrl(uri).timeout(readTimeout);
      request.followRedirects = true;
      request.maxRedirects = 5;
      request.headers.set(HttpHeaders.userAgentHeader, 'ThemeShift');
      request.headers.set(
        HttpHeaders.acceptHeader,
        'application/vnd.android.package-archive, application/octet-stream, */*',
      );
      request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
      final response = await request.close().timeout(readTimeout);
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>().catchError((_) {});
        throw UpdateDownloadException('下载服务返回 HTTP ${response.statusCode}。');
      }
      if (response.contentLength > release.size) {
        await response.drain<void>().catchError((_) {});
        throw const UpdateDownloadException('安装包大小与清单不一致。');
      }
      final sink = part.openWrite();
      var sinkClosed = false;
      var received = 0;
      var lastPercent = -1;
      try {
        onReceived(0);
        await for (final chunk in response.timeout(readTimeout)) {
          received += chunk.length;
          if (received > release.size) {
            throw const UpdateDownloadException('安装包大小与清单不一致。');
          }
          sink.add(chunk);
          final percent = received * 100 ~/ release.size;
          if (percent != lastPercent) {
            lastPercent = percent;
            onReceived(received);
          }
        }
        await sink.close();
        sinkClosed = true;
        onReceived(received);
      } finally {
        if (!sinkClosed) {
          try {
            await sink.close();
          } catch (_) {}
        }
      }
    } finally {
      client.close(force: true);
    }
  }

  Future<String> _sha256OfFile(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }
}
