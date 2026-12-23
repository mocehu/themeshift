/// Platform bridges for document picking, app storage and the system share
/// sheet. Kept behind an interface so widget tests never touch plugins.
library;

import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'models.dart';

enum ApkInstallOutcome { started, permissionRequired, failed }

abstract class DeviceFileGateway {
  Future<SelectedThemeFile?> pickThemeFile();

  /// Deletes an app-owned cached selection after it is no longer needed.
  Future<void> discardPickedFile(SelectedThemeFile file);

  /// Removes stale temporary selections left by an interrupted app session.
  Future<void> cleanupPickedFiles();

  /// App-private directory for jobs, outputs and the last-job record.
  Future<Directory> appDataDirectory();

  Future<void> shareFile({
    required String path,
    required String subject,
    required String mimeType,
  });

  Future<bool> openExternalUrl(String url);

  /// App-private cache for verified update packages and partial downloads.
  Future<Directory> updateDownloadDirectory();

  /// Hands a verified APK to Android's system installer. Android may first
  /// require the user to allow installing unknown apps for ThemeShift.
  Future<ApkInstallOutcome> installUpdateApk(String path);
}

String _truncateUtf8Tail(String value, {int maxBytes = 120}) {
  if (utf8.encode(value).length <= maxBytes) return value;
  var used = 0;
  final kept = <int>[];
  final runes = value.runes.toList();
  for (var index = runes.length - 1; index >= 0; index--) {
    final rune = runes[index];
    final bytes = rune <= 0x7F
        ? 1
        : rune <= 0x7FF
        ? 2
        : rune <= 0xFFFF
        ? 3
        : 4;
    if (used + bytes > maxBytes) break;
    kept.add(rune);
    used += bytes;
  }
  return String.fromCharCodes(kept.reversed);
}

String _safeCacheName(String name) {
  final sanitized = name
      .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_')
      .trim();
  final truncated = _truncateUtf8Tail(sanitized).trim();
  return truncated.isEmpty || truncated == '.' || truncated == '..'
      ? 'theme.mtz'
      : truncated;
}

/// Copy a selected content stream into [cacheDir] while enforcing [maxBytes].
///
/// The caller owns the returned file and must delete it through the gateway.
/// Any stream error, cancellation or size violation removes the partial file.
Future<String> cachePickedFile({
  required Directory cacheDir,
  required String fileName,
  required Stream<List<int>> bytes,
  required int maxBytes,
  int? declaredSize,
}) async {
  final limitText = maxBytes ~/ (1024 * 1024);
  if (declaredSize != null && declaredSize > maxBytes) {
    throw ConversionException(
      'invalid_request',
      '所选文件超过 $limitText MB 的本地处理上限，请选择较小的主题。',
    );
  }
  await cacheDir.create(recursive: true);
  final safeName = _safeCacheName(fileName);
  final stamp = DateTime.now().microsecondsSinceEpoch;
  var path = p.join(cacheDir.path, '${stamp}_$safeName');
  var collision = 0;
  while (await File(path).exists()) {
    path = p.join(cacheDir.path, '${stamp}_${collision++}_$safeName');
  }
  final target = File(path);
  final sink = target.openWrite();
  var total = 0;
  var closed = false;
  try {
    await for (final chunk in bytes) {
      total += chunk.length;
      if (total > maxBytes) {
        throw ConversionException(
          'invalid_request',
          '所选文件超过 $limitText MB 的本地处理上限，请选择较小的主题。',
        );
      }
      sink.add(chunk);
    }
    await sink.close();
    closed = true;
    return path;
  } catch (_) {
    if (!closed) {
      try {
        await sink.close();
      } catch (_) {}
    }
    try {
      if (await target.exists()) await target.delete();
    } catch (_) {}
    rethrow;
  }
}

class PlatformFileGateway implements DeviceFileGateway {
  const PlatformFileGateway();

  static const _installerChannel = MethodChannel('themeshift/installer');

  @override
  Future<SelectedThemeFile?> pickThemeFile() async {
    // FileType.any avoids Android MIME filters hiding `.mtz` (an unknown type).
    final picked = await FilePicker.pickFiles(
      dialogTitle: '选择小米主题 (.mtz)',
      type: FileType.any,
    );
    if (picked.isEmpty) return null;
    if (picked.length != 1) {
      throw const ConversionException('invalid_request', '每次只能选择一个主题文件，请重新选择。');
    }
    final file = picked.first;
    var path = file.path;
    var temporaryCopy = false;
    if (path == null) {
      // Content URIs have no direct path. Cache the selected document in the
      // app's temporary directory so the conversion isolate can stream it.
      final temporaryDir = await getTemporaryDirectory();
      final cacheDir = Directory(
        p.join(temporaryDir.path, 'themeshift-picked'),
      );
      path = await cachePickedFile(
        cacheDir: cacheDir,
        fileName: file.name,
        bytes: file.readAsByteStream(),
        maxBytes: LocalEngineLimits.maxInputBytes,
        declaredSize: file.lengthSync(),
      );
      temporaryCopy = true;
    }
    try {
      final actual = File(path);
      if (!await actual.exists()) {
        throw const ConversionException('invalid_request', '无法读取所选文件，请重新选择。');
      }
      return SelectedThemeFile(
        path: path,
        name: file.name,
        size: await actual.length(),
        isTemporary: temporaryCopy,
      );
    } on Object {
      if (temporaryCopy) {
        try {
          await File(path).delete();
        } catch (_) {}
      }
      rethrow;
    }
  }

  @override
  Future<void> discardPickedFile(SelectedThemeFile file) async {
    if (!file.isTemporary) return;
    final temporaryDir = await getTemporaryDirectory();
    final cacheDir = p.normalize(
      p.join(temporaryDir.path, 'themeshift-picked'),
    );
    final normalized = p.normalize(file.path);
    if (!p.equals(p.dirname(normalized), cacheDir)) return;
    final cached = File(normalized);
    if (await cached.exists()) await cached.delete();
  }

  @override
  Future<void> cleanupPickedFiles() async {
    final temporaryDir = await getTemporaryDirectory();
    final cacheDir = Directory(p.join(temporaryDir.path, 'themeshift-picked'));
    if (await cacheDir.exists()) await cacheDir.delete(recursive: true);
  }

  @override
  Future<Directory> appDataDirectory() async {
    final documents = await getApplicationDocumentsDirectory();
    final root = Directory(p.join(documents.path, 'ThemeShift'));
    await root.create(recursive: true);
    return root;
  }

  @override
  Future<void> shareFile({
    required String path,
    required String subject,
    required String mimeType,
  }) async {
    if (!await File(path).exists()) {
      throw const ConversionException(
        'invalid_request',
        '输出文件不存在，可能已被清理，请重新转换。',
      );
    }
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(path, mimeType: mimeType, name: p.basename(path))],
        title: subject,
        subject: subject,
      ),
    );
  }

  @override
  Future<bool> openExternalUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      return false;
    }
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Future<Directory> updateDownloadDirectory() async {
    final temporaryDir = await getTemporaryDirectory();
    final dir = Directory(p.join(temporaryDir.path, 'themeshift-updates'));
    await dir.create(recursive: true);
    return dir;
  }

  @override
  Future<ApkInstallOutcome> installUpdateApk(String path) async {
    try {
      final result = await _installerChannel.invokeMethod<String>(
        'installApk',
        {'path': path},
      );
      return switch (result) {
        'started' => ApkInstallOutcome.started,
        'permission_required' => ApkInstallOutcome.permissionRequired,
        _ => ApkInstallOutcome.failed,
      };
    } on PlatformException {
      return ApkInstallOutcome.failed;
    } on MissingPluginException {
      return ApkInstallOutcome.failed;
    } catch (_) {
      return ApkInstallOutcome.failed;
    }
  }
}
