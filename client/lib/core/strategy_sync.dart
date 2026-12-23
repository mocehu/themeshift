/// Cloud-synchronized migration strategy.
///
/// The app ships with a bundled mapping so conversions keep working offline.
/// When network is available it downloads a small versioned manifest over
/// HTTPS, verifies the SHA-256 of the strategy, validates it with the same
/// parser as the bundled asset and caches the last good copy locally.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'atomic_file.dart';
import 'mapping.dart';
import 'models.dart';

/// Identifier of the single migration strategy supported by this client.
const strategyId = 'xiaomi_to_honor';
const strategySource = 'xiaomi';
const strategyTarget = 'honor';
const strategyManifestSchema = 1;
const maxStrategyManifestBytes = 64 * 1024;
const maxStrategyBytes = 512 * 1024;

/// GitHub raw is the source of truth; jsDelivr is a read-only mirror used when
/// raw.githubusercontent.com is unreachable. Strategy URLs inside the manifest
/// are relative so the mirror can serve both files.
const defaultStrategyManifestUrls = <String>[
  'https://raw.githubusercontent.com/mocehu/themeshift/main/strategy/manifest.json',
  'https://cdn.jsdelivr.net/gh/mocehu/themeshift@main/strategy/manifest.json',
];

final _versionPattern = RegExp(r'^[0-9A-Za-z][0-9A-Za-z._+-]{0,63}$');
final _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');

/// A user-readable failure while checking or installing a cloud strategy.
class StrategySyncException implements Exception {
  const StrategySyncException(this.message);

  final String message;

  @override
  String toString() => 'StrategySyncException: $message';
}

enum StrategyOrigin { bundled, cache, cloud }

extension StrategyOriginLabel on StrategyOrigin {
  String get label => switch (this) {
    StrategyOrigin.bundled => '应用内置',
    StrategyOrigin.cache => '本地缓存',
    StrategyOrigin.cloud => '云端已同步',
  };
}

/// The mapping currently used for new conversions and where it came from.
class StrategySnapshot {
  const StrategySnapshot({
    required this.id,
    required this.version,
    required this.sha256,
    required this.json,
    required this.origin,
    this.fetchedAt,
  });

  final String id;
  final String version;
  final String sha256;
  final String json;
  final StrategyOrigin origin;
  final DateTime? fetchedAt;
}

/// Builds the snapshot for the mapping bundled with the app.
StrategySnapshot bundledStrategySnapshot(String mappingJson) {
  var version = '';
  try {
    final value = jsonDecode(mappingJson);
    if (value is Map && value['version'] is String) {
      version = value['version'] as String;
    }
  } catch (_) {}
  return StrategySnapshot(
    id: strategyId,
    version: version.isEmpty ? '0.0.0' : version,
    sha256: sha256Hex(utf8.encode(mappingJson)),
    json: mappingJson,
    origin: StrategyOrigin.bundled,
  );
}

String sha256Hex(List<int> bytes) => sha256.convert(bytes).toString();

/// Compares dotted strategy versions. Numeric segments compare numerically;
/// a missing segment counts as zero, so `2026.12.23` < `2026.12.23.1`.
int compareStrategyVersions(String a, String b) {
  if (a == b) return 0;
  final left = a
      .split(RegExp(r'[.+-]'))
      .where((part) => part.isNotEmpty)
      .toList();
  final right = b
      .split(RegExp(r'[.+-]'))
      .where((part) => part.isNotEmpty)
      .toList();
  final length = left.length > right.length ? left.length : right.length;
  for (var index = 0; index < length; index++) {
    final l = index < left.length ? left[index] : '0';
    final r = index < right.length ? right[index] : '0';
    final ln = int.tryParse(l);
    final rn = int.tryParse(r);
    final result = ln != null && rn != null ? ln.compareTo(rn) : l.compareTo(r);
    if (result != 0) return result;
  }
  return 0;
}

class StrategyManifestEntry {
  const StrategyManifestEntry({
    required this.id,
    required this.version,
    required this.url,
    required this.sha256,
    this.minAppVersion = '',
    this.notes = '',
    this.size,
  });

  final String id;
  final String version;
  final String url;
  final String sha256;
  final String minAppVersion;
  final String notes;
  final int? size;

  factory StrategyManifestEntry.fromJson(Object? value) {
    if (value is! Map) {
      throw const StrategySyncException('云端策略清单格式无效。');
    }
    final map = value.map((key, item) => MapEntry(key.toString(), item));
    final id = map['id'];
    final version = map['version'];
    final url = map['url'];
    final hash = map['sha256'];
    final minAppVersion = map['min_app_version'];
    final notes = map['notes'];
    final size = map['size'];
    if (id is! String || id.isEmpty || id.length > 64) {
      throw const StrategySyncException('云端策略清单缺少有效的策略标识。');
    }
    if (version is! String || !_versionPattern.hasMatch(version)) {
      throw const StrategySyncException('云端策略清单缺少有效的版本号。');
    }
    if (url is! String || url.isEmpty || url.length > 512) {
      throw const StrategySyncException('云端策略清单缺少有效的下载地址。');
    }
    if (hash is! String || !_sha256Pattern.hasMatch(hash)) {
      throw const StrategySyncException('云端策略清单缺少有效的校验值。');
    }
    if (minAppVersion != null &&
        (minAppVersion is! String ||
            (minAppVersion.isNotEmpty &&
                !_versionPattern.hasMatch(minAppVersion)))) {
      throw const StrategySyncException('云端策略清单的最低应用版本无效。');
    }
    if (notes != null && (notes is! String || notes.length > 500)) {
      throw const StrategySyncException('云端策略清单的说明无效。');
    }
    if (size != null &&
        (size is! int || size <= 0 || size > maxStrategyBytes)) {
      throw const StrategySyncException('云端策略清单的文件大小无效。');
    }
    return StrategyManifestEntry(
      id: id,
      version: version,
      url: url,
      sha256: hash,
      minAppVersion: minAppVersion is String ? minAppVersion : '',
      notes: notes is String ? notes : '',
      size: size is int ? size : null,
    );
  }
}

class StrategyManifest {
  const StrategyManifest({required this.schema, required this.strategies});

  final int schema;
  final List<StrategyManifestEntry> strategies;

  factory StrategyManifest.fromJson(Object? value) {
    if (value is! Map) {
      throw const StrategySyncException('云端策略清单格式无效。');
    }
    final map = value.map((key, item) => MapEntry(key.toString(), item));
    final schema = map['schema'];
    if (schema is! int || schema < 1) {
      throw const StrategySyncException('云端策略清单格式无效。');
    }
    final rawStrategies = map['strategies'];
    if (rawStrategies is! List) {
      throw const StrategySyncException('云端策略清单缺少策略列表。');
    }
    final strategies = <StrategyManifestEntry>[];
    for (final item in rawStrategies) {
      strategies.add(StrategyManifestEntry.fromJson(item));
    }
    return StrategyManifest(schema: schema, strategies: strategies);
  }

  StrategyManifestEntry? entryFor(String id) {
    for (final entry in strategies) {
      if (entry.id == id) return entry;
    }
    return null;
  }
}

/// A parsed and validated strategy document.
class StrategyDocument {
  const StrategyDocument({
    required this.id,
    required this.version,
    required this.mapping,
  });

  final String id;
  final String version;
  final PackageMap mapping;
}

/// Parses a strategy JSON document, rejecting unknown strategy identifiers,
/// mismatched versions and mappings the local engine cannot execute.
StrategyDocument parseStrategyDocument(
  String jsonText, {
  String? expectedVersion,
}) {
  Object? decoded;
  try {
    decoded = jsonDecode(jsonText);
  } on FormatException {
    throw const StrategySyncException('云端策略不是有效的 JSON 文本。');
  }
  if (decoded is! Map) {
    throw const StrategySyncException('云端策略格式无效。');
  }
  final map = decoded.map((key, item) => MapEntry(key.toString(), item));
  final schema = map['schema'];
  if (schema != null && schema != 1) {
    throw const StrategySyncException('云端策略格式版本不受支持，请更新应用后重试。');
  }
  if (map['strategy_id'] != strategyId) {
    throw const StrategySyncException('云端策略标识与当前应用不匹配。');
  }
  final version = map['version'];
  if (version is! String || !_versionPattern.hasMatch(version)) {
    throw const StrategySyncException('云端策略缺少有效的版本号。');
  }
  if (expectedVersion != null && version != expectedVersion) {
    throw const StrategySyncException('云端策略版本与清单不一致，已取消本次更新。');
  }
  final PackageMap mapping;
  try {
    mapping = PackageMap.fromJson(map);
  } on ConversionException catch (error) {
    throw StrategySyncException('云端策略内容无效：${error.message}');
  }
  if (mapping.source != strategySource || mapping.target != strategyTarget) {
    throw const StrategySyncException('云端策略的移植方向与当前应用不匹配。');
  }
  return StrategyDocument(id: strategyId, version: version, mapping: mapping);
}

class StrategyCheckResult {
  const StrategyCheckResult({
    required this.snapshot,
    required this.updated,
    required this.message,
    required this.checkedAt,
  });

  /// The newly downloaded snapshot, or null when nothing was replaced.
  final StrategySnapshot? snapshot;
  final bool updated;
  final String message;
  final DateTime checkedAt;
}

/// Downloads strategy bytes. Injected so tests never touch the network.
abstract class StrategyFetcher {
  Future<Uint8List> fetch(Uri uri, {required int maxBytes});
}

class HttpStrategyFetcher implements StrategyFetcher {
  const HttpStrategyFetcher({
    this.connectTimeout = const Duration(seconds: 8),
    this.readTimeout = const Duration(seconds: 12),
  });

  final Duration connectTimeout;
  final Duration readTimeout;

  @override
  Future<Uint8List> fetch(Uri uri, {required int maxBytes}) async {
    if (uri.scheme != 'https') {
      throw const StrategySyncException('云端策略地址必须使用 HTTPS。');
    }
    final client = HttpClient()..connectionTimeout = connectTimeout;
    try {
      final request = await client.getUrl(uri).timeout(readTimeout);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'ThemeShift/${ServiceCatalog.builtIn.version}',
      );
      final response = await request.close().timeout(readTimeout);
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw StrategySyncException(
          '云端策略服务暂时不可用（HTTP ${response.statusCode}）。',
        );
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(readTimeout)) {
        builder.add(chunk);
        if (builder.length > maxBytes) {
          throw const StrategySyncException('云端策略文件超过允许的大小。');
        }
      }
      return builder.takeBytes();
    } on StrategySyncException {
      rethrow;
    } on TimeoutException {
      throw const StrategySyncException('连接云端策略服务超时，请检查网络后重试。');
    } on SocketException {
      throw const StrategySyncException('无法连接云端策略服务，请检查网络后重试。');
    } on HandshakeException {
      throw const StrategySyncException('云端策略服务的安全连接失败，请稍后重试。');
    } on HttpException {
      throw const StrategySyncException('云端策略请求失败，请稍后重试。');
    } finally {
      client.close(force: true);
    }
  }
}

class StrategySyncService {
  StrategySyncService({
    required this.fetcher,
    this.manifestUrls = defaultStrategyManifestUrls,
    this.appVersion = '1.5.1',
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final StrategyFetcher fetcher;
  final List<String> manifestUrls;
  final String appVersion;
  final DateTime Function() _now;

  /// Reads the last strategy saved by [sync]. Invalid or partial cache files
  /// are ignored so the bundled mapping remains available as a fallback.
  Future<StrategySnapshot?> readCache(Directory dataDir) async {
    final dir = Directory(p.join(dataDir.path, 'strategy'));
    final rawFile = File(p.join(dir.path, 'active_strategy.json'));
    final metaFile = File(p.join(dir.path, 'active_meta.json'));
    try {
      if (!await rawFile.exists() || !await metaFile.exists()) return null;
      final raw = await rawFile.readAsBytes();
      if (raw.isEmpty || raw.length > maxStrategyBytes) return null;
      final metaValue = jsonDecode(await metaFile.readAsString());
      if (metaValue is! Map) return null;
      final meta = metaValue.map((key, item) => MapEntry(key.toString(), item));
      if (meta['schema'] != 1 || meta['id'] != strategyId) return null;
      final digest = sha256Hex(raw);
      if (meta['sha256'] != digest) return null;
      final version = meta['version'];
      if (version is! String) return null;
      final text = utf8.decode(raw);
      final document = parseStrategyDocument(text, expectedVersion: version);
      final fetchedAt = meta['fetched_at'] is String
          ? DateTime.tryParse(meta['fetched_at'] as String)
          : null;
      return StrategySnapshot(
        id: document.id,
        version: document.version,
        sha256: digest,
        json: text,
        origin: StrategyOrigin.cache,
        fetchedAt: fetchedAt,
      );
    } catch (_) {
      return null;
    }
  }

  /// Checks every configured manifest/mirror in order. Returns an updated
  /// snapshot only after the download, SHA-256, schema and mapping validation
  /// all succeed and the new strategy has been saved to local storage.
  Future<StrategyCheckResult> sync({
    required Directory dataDir,
    required StrategySnapshot current,
  }) async {
    final checkedAt = _now();
    Object? lastError;
    for (final rawUrl in manifestUrls) {
      try {
        final manifestUri = Uri.parse(rawUrl);
        if (manifestUri.scheme != 'https') {
          throw const StrategySyncException('云端策略地址必须使用 HTTPS。');
        }
        final manifestBytes = await fetcher.fetch(
          manifestUri,
          maxBytes: maxStrategyManifestBytes,
        );
        final manifest = StrategyManifest.fromJson(
          _decodeJsonObject(manifestBytes, '策略清单'),
        );
        if (manifest.schema != strategyManifestSchema) {
          throw StrategySyncException(
            '云端策略清单需要更新版应用（格式版本 ${manifest.schema}）。',
          );
        }
        final entry = manifest.entryFor(strategyId);
        if (entry == null) {
          throw const StrategySyncException('云端清单中没有可用的图标移植策略。');
        }
        if (entry.minAppVersion.isNotEmpty &&
            compareStrategyVersions(appVersion, entry.minAppVersion) < 0) {
          return StrategyCheckResult(
            snapshot: null,
            updated: false,
            message: '云端策略需要 ThemeShift ${entry.minAppVersion} 或更高版本，请更新应用后重试。',
            checkedAt: checkedAt,
          );
        }
        final comparison = compareStrategyVersions(
          entry.version,
          current.version,
        );
        if (comparison < 0) {
          return StrategyCheckResult(
            snapshot: null,
            updated: false,
            message:
                '当前策略（${current.version}）已比云端版本（${entry.version}）新，继续使用本地版本。',
            checkedAt: checkedAt,
          );
        }
        if (comparison == 0) {
          if (entry.sha256 != current.sha256) {
            throw StrategySyncException(
              '云端策略版本与当前相同（${entry.version}），但校验值不同，已保留当前策略。',
            );
          }
          return StrategyCheckResult(
            snapshot: null,
            updated: false,
            message: '当前已是最新策略（${entry.version}）。',
            checkedAt: checkedAt,
          );
        }

        final strategyUri = manifestUri.resolve(entry.url);
        if (strategyUri.scheme != 'https') {
          throw const StrategySyncException('云端策略地址必须使用 HTTPS。');
        }
        final raw = await fetcher.fetch(
          strategyUri,
          maxBytes: maxStrategyBytes,
        );
        if (entry.size != null && raw.length != entry.size) {
          throw const StrategySyncException('云端策略文件大小与清单不一致，已取消本次更新。');
        }
        final digest = sha256Hex(raw);
        if (digest != entry.sha256) {
          throw const StrategySyncException('云端策略文件校验失败，已保留当前策略。');
        }
        final text = _decodeUtf8(raw, '策略文件');
        final document = parseStrategyDocument(
          text,
          expectedVersion: entry.version,
        );
        final snapshot = StrategySnapshot(
          id: document.id,
          version: document.version,
          sha256: digest,
          json: text,
          origin: StrategyOrigin.cloud,
          fetchedAt: checkedAt,
        );
        await _writeCache(dataDir, snapshot);
        return StrategyCheckResult(
          snapshot: snapshot,
          updated: true,
          message: '已同步最新策略（${document.version}），下一个任务起生效。',
          checkedAt: checkedAt,
        );
      } on StrategySyncException catch (error) {
        lastError = error;
      } on FormatException {
        lastError = const StrategySyncException('云端策略内容不是有效的文本。');
      } catch (_) {
        lastError = const StrategySyncException('云端策略暂时不可用，请稍后重试。');
      }
    }
    throw lastError is StrategySyncException
        ? lastError
        : const StrategySyncException('云端策略暂时不可用，请稍后重试。');
  }

  Future<void> _writeCache(Directory dataDir, StrategySnapshot snapshot) async {
    final dir = Directory(p.join(dataDir.path, 'strategy'));
    try {
      await dir.create(recursive: true);
      final stamp = _now().microsecondsSinceEpoch;
      final rawStaged = File(p.join(dir.path, '.active_strategy.$stamp.tmp'));
      final metaStaged = File(p.join(dir.path, '.active_meta.$stamp.tmp'));
      await rawStaged.writeAsBytes(utf8.encode(snapshot.json), flush: true);
      await metaStaged.writeAsString(
        jsonEncode({
          'schema': 1,
          'id': snapshot.id,
          'version': snapshot.version,
          'sha256': snapshot.sha256,
          'fetched_at': snapshot.fetchedAt?.toIso8601String(),
        }),
        flush: true,
      );
      await replaceFile(
        rawStaged,
        File(p.join(dir.path, 'active_strategy.json')),
      );
      await replaceFile(metaStaged, File(p.join(dir.path, 'active_meta.json')));
    } on FileSystemException {
      throw const StrategySyncException('无法在本机保存云端策略，请检查存储空间后重试。');
    }
  }

  Object? _decodeJsonObject(Uint8List bytes, String label) {
    final text = _decodeUtf8(bytes, label);
    try {
      return jsonDecode(text);
    } on FormatException {
      throw StrategySyncException('云端$label不是有效的 JSON 文本。');
    }
  }

  String _decodeUtf8(Uint8List bytes, String label) {
    try {
      return utf8.decode(bytes);
    } on FormatException {
      throw StrategySyncException('云端$label不是有效的 UTF-8 文本。');
    }
  }
}
