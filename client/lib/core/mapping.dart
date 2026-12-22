/// Directional package translation driven by the bundled JSON mapping.
library;

import 'models.dart';
import 'naming.dart';

class SourceStaticIcon {
  const SourceStaticIcon({required this.package, required this.entryPath});

  final String package;
  final String entryPath;
}

class SourceDynamicAsset {
  const SourceDynamicAsset({
    required this.package,
    required this.filename,
    required this.entryPath,
  });

  final String package;
  final String filename;
  final String entryPath;
}

class SourceTheme {
  const SourceTheme({
    required this.meta,
    required this.staticIcons,
    required this.dynamicAssets,
  });

  final ThemeMeta meta;
  final List<SourceStaticIcon> staticIcons;
  final List<SourceDynamicAsset> dynamicAssets;
}

class NormalizedDynamicAsset {
  const NormalizedDynamicAsset({
    required this.targetPackage,
    required this.targetFilename,
    required this.sourceEntryPath,
  });

  final String targetPackage;
  final String targetFilename;
  final String sourceEntryPath;
}

class NormalizedTheme {
  NormalizedTheme({required this.meta});

  final ThemeMeta meta;
  final Map<String, String> staticIcons = {};
  final List<NormalizedDynamicAsset> dynamicAssets = [];
  final List<String> report = [];
  MappingStats stats = const MappingStats();

  void note(String line) => report.add(line);
}

class DynamicAssetMapping {
  const DynamicAssetMapping({required this.source, required this.target});

  final String source;
  final String target;
}

class PackageMap {
  PackageMap({
    required this.source,
    required this.target,
    required this.systemAppMap,
    required this.sourceSystemPrefixes,
    required this.sourceSystemExact,
    required this.dynamicAssets,
  });

  final String source;
  final String target;

  /// Insertion order is meaningful: target package -> ordered source candidates.
  final Map<String, List<String>> systemAppMap;
  final List<String> sourceSystemPrefixes;
  final Set<String> sourceSystemExact;
  final List<DynamicAssetMapping> dynamicAssets;

  static ConversionException _config(String message) =>
      ConversionException('configuration', '包名映射配置无效：$message');

  factory PackageMap.fromJson(Object? value) {
    if (value is! Map) throw _config('顶层必须是对象。');
    final data = value.map((key, item) => MapEntry(key.toString(), item));
    final source = data['source'];
    final target = data['target'];
    if (source is! String || source.isEmpty) throw _config('缺少 source。');
    if (target is! String || target.isEmpty) throw _config('缺少 target。');

    final system = data['source_system'] ?? <String, Object?>{};
    if (system is! Map) throw _config('source_system 必须是对象。');
    final prefixes = _stringList(system['prefixes'], 'source_system.prefixes');
    final exact = _stringList(system['exact'], 'source_system.exact');

    final rawDynamic = data['dynamic_assets'] ?? <Object?>[];
    if (rawDynamic is! List) throw _config('dynamic_assets 必须是数组。');
    final dynamicAssets = <DynamicAssetMapping>[];
    for (final item in rawDynamic) {
      if (item is! Map ||
          !item.containsKey('source') ||
          !item.containsKey('target')) {
        throw _config('dynamic_assets 项必须包含 source 与 target。');
      }
      final sourceRef = item['source'].toString();
      final targetRef = item['target'].toString();
      for (final reference in [sourceRef, targetRef]) {
        final slash = reference.indexOf('/');
        if (slash <= 0 ||
            slash == reference.length - 1 ||
            !isSafeComponent(reference.substring(0, slash)) ||
            !isSafeComponent(reference.substring(slash + 1))) {
          throw _config('非法动态资源路径 $reference，格式应为 <package>/<filename>。');
        }
      }
      dynamicAssets.add(
        DynamicAssetMapping(source: sourceRef, target: targetRef),
      );
    }

    final rawMap = data['system_app_map'] ?? <String, Object?>{};
    if (rawMap is! Map) throw _config('system_app_map 必须是对象。');
    final systemAppMap = <String, List<String>>{};
    for (final entry in rawMap.entries) {
      final targetPackage = entry.key.toString();
      if (!isSafeComponent(targetPackage)) {
        throw _config('存在非法目标包名 $targetPackage。');
      }
      final candidates = entry.value;
      if (candidates is! List || candidates.any((item) => item is! String)) {
        throw _config('$targetPackage 的候选列表必须是字符串数组。');
      }
      systemAppMap[targetPackage] = candidates.cast<String>().toList(
        growable: false,
      );
    }

    return PackageMap(
      source: source,
      target: target,
      systemAppMap: systemAppMap,
      sourceSystemPrefixes: prefixes,
      sourceSystemExact: exact.toSet(),
      dynamicAssets: dynamicAssets,
    );
  }

  bool isSourceSystem(String package) {
    if (sourceSystemExact.contains(package)) return true;
    return sourceSystemPrefixes.any(package.startsWith);
  }
}

List<String> _stringList(Object? value, String label) {
  if (value == null) return const [];
  if (value is! List || value.any((item) => item is! String || item.isEmpty)) {
    throw PackageMap._config('$label 必须是非空字符串的数组。');
  }
  return value.cast<String>().toList(growable: false);
}

NormalizedTheme applyPackageMap(SourceTheme theme, PackageMap mapping) {
  final byPackage = <String, String>{
    for (final icon in theme.staticIcons) icon.package: icon.entryPath,
  };
  final normalized = NormalizedTheme(meta: theme.meta);
  var mapped = 0;
  var skipped = 0;
  var passthrough = 0;
  var dynamic = 0;

  for (final entry in mapping.systemAppMap.entries) {
    final targetPackage = entry.key;
    var matched = false;
    for (final candidate in entry.value) {
      final sourcePath = byPackage[candidate];
      if (sourcePath == null) continue;
      normalized.staticIcons[targetPackage] = sourcePath;
      mapped++;
      normalized.note('$candidate -> $targetPackage');
      matched = true;
      break;
    }
    if (!matched) {
      skipped++;
      normalized.note('(skip) $targetPackage: no matching source icon');
    }
  }

  for (final entry in byPackage.entries) {
    final package = entry.key;
    if (mapping.isSourceSystem(package)) continue;
    if (normalized.staticIcons.containsKey(package)) continue;
    if (!isSafeComponent(package)) {
      normalized.note("(skip) unsafe package name: '$package'");
      continue;
    }
    normalized.staticIcons[package] = entry.value;
    passthrough++;
  }
  normalized.note('third-party passthrough: $passthrough');

  final dynamicIndex = <String, String>{
    for (final asset in theme.dynamicAssets)
      '${asset.package}/${asset.filename}': asset.entryPath,
  };
  for (final pair in mapping.dynamicAssets) {
    final sourcePath = dynamicIndex[pair.source];
    if (sourcePath == null) continue;
    final targetSlash = pair.target.indexOf('/');
    normalized.dynamicAssets.add(
      NormalizedDynamicAsset(
        targetPackage: pair.target.substring(0, targetSlash),
        targetFilename: pair.target.substring(targetSlash + 1),
        sourceEntryPath: sourcePath,
      ),
    );
    dynamic++;
    normalized.note('dynamic ${pair.source} -> ${pair.target}');
  }

  normalized.stats = MappingStats(
    mapped: mapped,
    skipped: skipped,
    passthrough: passthrough,
    dynamic: dynamic,
  );
  return normalized;
}
