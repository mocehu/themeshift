/// Pure-Dart models shared by the offline conversion engine and the UI.
///
/// Nothing in this file imports Flutter, so the engine can run in a background
/// isolate and can be tested without a widget binding.
library;

class ConversionException implements Exception {
  const ConversionException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'ConversionException($code): $message';
}

class MarginSpec {
  const MarginSpec({
    required this.min,
    required this.max,
    required this.defaultValue,
    required this.canvas,
  });

  final int min;
  final int max;
  final int defaultValue;
  final int? canvas;

  Map<String, Object?> toJson() => {
    'min': min,
    'max': max,
    'default': defaultValue,
    'canvas': canvas,
  };
}

class PlatformInfo {
  const PlatformInfo({
    required this.id,
    required this.name,
    required this.canRead,
    required this.canWrite,
    this.extensions = const [],
    this.outputExtension = '',
    this.readModules = const [],
    this.writeModules = const [],
    this.margin,
  });

  final String id;
  final String name;
  final bool canRead;
  final bool canWrite;
  final List<String> extensions;
  final String outputExtension;
  final List<String> readModules;
  final List<String> writeModules;
  final MarginSpec? margin;
}

class MigrationRoute {
  const MigrationRoute({
    required this.source,
    required this.target,
    required this.modules,
  });

  final String source;
  final String target;
  final List<String> modules;
}

class LocalEngineLimits {
  static const int maxInputBytes = 128 * 1024 * 1024;
  static const int maxArchiveBytes = 512 * 1024 * 1024;
  static const int maxMemberBytes = 64 * 1024 * 1024;
  static const int maxTotalBytes = 512 * 1024 * 1024;
  static const int maxTextBytes = 4 * 1024 * 1024;
  static const int maxDirectoryBytes = 16 * 1024 * 1024;
  static const int maxMembers = 20000;
  static const int maxCompressionRatio = 200;
  static const int maxSourcePixels = 16 * 1024 * 1024;
  static const int maxSourceDimension = 8192;
  static const int historyLimit = 5;
}

class ServiceCatalog {
  const ServiceCatalog({
    required this.platforms,
    required this.routes,
    required this.version,
  });

  final List<PlatformInfo> platforms;
  final List<MigrationRoute> routes;
  final String version;

  PlatformInfo? byId(String id) {
    for (final platform in platforms) {
      if (platform.id == id) return platform;
    }
    return null;
  }

  List<PlatformInfo> get readers =>
      platforms.where((platform) => platform.canRead).toList(growable: false);

  List<PlatformInfo> get writers =>
      platforms.where((platform) => platform.canWrite).toList(growable: false);

  static const builtIn = ServiceCatalog(
    version: '1.4.0',
    platforms: [
      PlatformInfo(
        id: 'xiaomi',
        name: 'Xiaomi / MIUI',
        canRead: true,
        canWrite: false,
        extensions: ['.mtz'],
        readModules: ['icons', 'dynamic_icons'],
      ),
      PlatformInfo(
        id: 'honor',
        name: 'HONOR',
        canRead: false,
        canWrite: true,
        outputExtension: '.hnt',
        writeModules: ['icons', 'dynamic_icons'],
        margin: MarginSpec(min: 0, max: 72, defaultValue: 10, canvas: 192),
      ),
    ],
    routes: [
      MigrationRoute(
        source: 'xiaomi',
        target: 'honor',
        modules: ['icons', 'dynamic_icons'],
      ),
    ],
  );
}

class ThemeMeta {
  const ThemeMeta({
    required this.title,
    this.designer = '',
    this.version = '',
    this.titleEn = '',
    this.briefInfo = '',
    this.briefInfoEn = '',
  });

  final String title;
  final String designer;
  final String version;
  final String titleEn;
  final String briefInfo;
  final String briefInfoEn;

  ThemeMeta copyWith({
    String? title,
    String? designer,
    String? version,
    String? titleEn,
    String? briefInfo,
    String? briefInfoEn,
  }) => ThemeMeta(
    title: title ?? this.title,
    designer: designer ?? this.designer,
    version: version ?? this.version,
    titleEn: titleEn ?? this.titleEn,
    briefInfo: briefInfo ?? this.briefInfo,
    briefInfoEn: briefInfoEn ?? this.briefInfoEn,
  );

  Map<String, String> get nonEmptyFields {
    final entries = <String, String>{
      'title': title,
      'title_en': titleEn,
      'designer': designer,
      'version': version,
      'brief_info': briefInfo,
      'brief_info_en': briefInfoEn,
    };
    entries.removeWhere((_, value) => value.isEmpty);
    return entries;
  }

  Map<String, Object?> toJson() => {
    'title': title,
    'designer': designer,
    'version': version,
    'title_en': titleEn,
    'brief_info': briefInfo,
    'brief_info_en': briefInfoEn,
  };

  factory ThemeMeta.fromJson(Object? value) {
    final map = _asMap(value);
    return ThemeMeta(
      title: _asString(map?['title']),
      designer: _asString(map?['designer']),
      version: _asString(map?['version']),
      titleEn: _asString(map?['title_en']),
      briefInfo: _asString(map?['brief_info']),
      briefInfoEn: _asString(map?['brief_info_en']),
    );
  }
}

class MetadataOverrides {
  const MetadataOverrides({
    this.title = '',
    this.titleEn = '',
    this.designer = '',
    this.version = '',
    this.briefInfo = '',
    this.briefInfoEn = '',
  });

  final String title;
  final String titleEn;
  final String designer;
  final String version;
  final String briefInfo;
  final String briefInfoEn;

  bool get isEmpty =>
      title.isEmpty &&
      titleEn.isEmpty &&
      designer.isEmpty &&
      version.isEmpty &&
      briefInfo.isEmpty &&
      briefInfoEn.isEmpty;

  /// Applies non-empty overrides and validates every resulting field.
  ThemeMeta apply(ThemeMeta meta) {
    final result = ThemeMeta(
      title: title.isNotEmpty ? title : meta.title,
      designer: designer.isNotEmpty ? designer : meta.designer,
      version: version.isNotEmpty ? version : meta.version,
      titleEn: titleEn.isNotEmpty ? titleEn : meta.titleEn,
      briefInfo: briefInfo.isNotEmpty ? briefInfo : meta.briefInfo,
      briefInfoEn: briefInfoEn.isNotEmpty ? briefInfoEn : meta.briefInfoEn,
    );
    final fields = <String, String>{
      'title': result.title,
      'title_en': result.titleEn,
      'designer': result.designer,
      'version': result.version,
      'brief_info': result.briefInfo,
      'brief_info_en': result.briefInfoEn,
    };
    for (final entry in fields.entries) {
      final maximum = entry.key.startsWith('brief') ? 2000 : 200;
      if (entry.value.length > maximum) {
        throw ConversionException(
          'invalid_request',
          '元数据 ${entry.key} 必须是不超过 $maximum 个字符的文本。',
        );
      }
      if (!_isXmlSafeText(entry.value)) {
        throw ConversionException(
          'invalid_request',
          '元数据 ${entry.key} 含有 XML 不允许的控制字符。',
        );
      }
    }
    return result;
  }

  static bool _isXmlSafeText(String text) {
    for (final rune in text.runes) {
      final allowed =
          rune == 0x09 ||
          rune == 0x0A ||
          rune == 0x0D ||
          (rune >= 0x20 && rune <= 0xD7FF) ||
          (rune >= 0xE000 && rune <= 0xFFFD) ||
          (rune >= 0x10000 && rune <= 0x10FFFF);
      if (!allowed) return false;
    }
    return true;
  }
}

class MappingStats {
  const MappingStats({
    this.mapped = 0,
    this.skipped = 0,
    this.passthrough = 0,
    this.dynamic = 0,
  });

  final int mapped;
  final int skipped;
  final int passthrough;
  final int dynamic;

  Map<String, Object?> toJson() => {
    'mapped': mapped,
    'skipped': skipped,
    'passthrough': passthrough,
    'dynamic': dynamic,
  };

  factory MappingStats.fromJson(Object? value) {
    final map = _asMap(value);
    return MappingStats(
      mapped: _asInt(map?['mapped']) ?? 0,
      skipped: _asInt(map?['skipped']) ?? 0,
      passthrough: _asInt(map?['passthrough']) ?? 0,
      dynamic: _asInt(map?['dynamic']) ?? 0,
    );
  }
}

class ValidationReport {
  const ValidationReport({required this.ok, required this.summary});

  final bool ok;
  final List<String> summary;

  Map<String, Object?> toJson() => {'ok': ok, 'summary': summary};

  factory ValidationReport.fromJson(Object? value) {
    final map = _asMap(value);
    return ValidationReport(
      ok: map?['ok'] == true,
      summary: _asStringList(map?['summary']),
    );
  }
}

class ArtifactInfo {
  const ArtifactInfo({
    required this.kind,
    required this.filename,
    required this.size,
    required this.path,
  });

  final String kind;
  final String filename;
  final int size;
  final String path;

  Map<String, Object?> toJson() => {
    'kind': kind,
    'filename': filename,
    'size': size,
    'path': path,
  };

  factory ArtifactInfo.fromJson(Object? value) {
    final map = _asMap(value);
    return ArtifactInfo(
      kind: _asString(map?['kind']),
      filename: _asString(map?['filename']),
      size: _asInt(map?['size']) ?? 0,
      path: _asString(map?['path']),
    );
  }
}

class ConversionRequest {
  const ConversionRequest({
    required this.inputPath,
    required this.outputDir,
    required this.workDir,
    this.dryRun = false,
    this.metadata = const MetadataOverrides(),
    this.iconMargin,
  });

  final String inputPath;
  final String outputDir;
  final String workDir;
  final bool dryRun;
  final MetadataOverrides metadata;
  final int? iconMargin;

  Map<String, Object?> toJson() => {
    'inputPath': inputPath,
    'outputDir': outputDir,
    'workDir': workDir,
    'dryRun': dryRun,
    'metadata': {
      'title': metadata.title,
      'titleEn': metadata.titleEn,
      'designer': metadata.designer,
      'version': metadata.version,
      'briefInfo': metadata.briefInfo,
      'briefInfoEn': metadata.briefInfoEn,
    },
    'iconMargin': iconMargin,
  };

  factory ConversionRequest.fromJson(Map<String, Object?> map) {
    final meta = _asMap(map['metadata']);
    return ConversionRequest(
      inputPath: _asString(map['inputPath']),
      outputDir: _asString(map['outputDir']),
      workDir: _asString(map['workDir']),
      dryRun: map['dryRun'] == true,
      iconMargin: _asInt(map['iconMargin']),
      metadata: MetadataOverrides(
        title: _asString(meta?['title']),
        titleEn: _asString(meta?['titleEn']),
        designer: _asString(meta?['designer']),
        version: _asString(meta?['version']),
        briefInfo: _asString(meta?['briefInfo']),
        briefInfoEn: _asString(meta?['briefInfoEn']),
      ),
    );
  }
}

class ConversionResult {
  const ConversionResult({
    required this.meta,
    required this.stats,
    required this.staticIcons,
    required this.dynamicAssets,
    required this.warnings,
    required this.report,
    required this.dryRun,
    this.iconMargin,
    this.canvasSize = 0,
    this.contentSize = 0,
    this.validation,
    this.artifacts = const [],
  });

  final ThemeMeta meta;
  final MappingStats stats;
  final int staticIcons;
  final int dynamicAssets;
  final List<String> warnings;
  final List<String> report;
  final bool dryRun;
  final int? iconMargin;
  final int canvasSize;
  final int contentSize;
  final ValidationReport? validation;
  final List<ArtifactInfo> artifacts;

  ArtifactInfo? artifactFor(String kind) {
    for (final artifact in artifacts) {
      if (artifact.kind == kind) return artifact;
    }
    return null;
  }

  Map<String, Object?> toJson() => {
    'meta': meta.toJson(),
    'stats': stats.toJson(),
    'static_icons': staticIcons,
    'dynamic_assets': dynamicAssets,
    'warnings': warnings,
    'report': report,
    'dry_run': dryRun,
    'icon_margin': iconMargin,
    'canvas_size': canvasSize,
    'content_size': contentSize,
    'validation': validation?.toJson(),
    'artifacts': artifacts.map((artifact) => artifact.toJson()).toList(),
  };

  factory ConversionResult.fromJson(Object? value) {
    final map = _asMap(value);
    if (map == null) {
      return const ConversionResult(
        meta: ThemeMeta(title: ''),
        stats: MappingStats(),
        staticIcons: 0,
        dynamicAssets: 0,
        warnings: [],
        report: [],
        dryRun: false,
      );
    }
    return ConversionResult(
      meta: ThemeMeta.fromJson(map['meta']),
      stats: MappingStats.fromJson(map['stats']),
      staticIcons: _asInt(map['static_icons']) ?? 0,
      dynamicAssets: _asInt(map['dynamic_assets']) ?? 0,
      warnings: _asStringList(map['warnings']),
      report: _asStringList(map['report']),
      dryRun: map['dry_run'] == true,
      iconMargin: _asInt(map['icon_margin']),
      canvasSize: _asInt(map['canvas_size']) ?? 0,
      contentSize: _asInt(map['content_size']) ?? 0,
      validation: map['validation'] == null
          ? null
          : ValidationReport.fromJson(map['validation']),
      artifacts: _asList(
        map['artifacts'],
      ).map(ArtifactInfo.fromJson).toList(growable: false),
    );
  }
}

class JobErrorInfo {
  const JobErrorInfo({required this.code, required this.message});

  final String code;
  final String message;

  Map<String, Object?> toJson() => {'code': code, 'message': message};

  factory JobErrorInfo.fromJson(Object? value) {
    final map = _asMap(value);
    return JobErrorInfo(
      code: _nonEmpty(_asString(map?['code']), 'internal_error'),
      message: _asString(map?['message']),
    );
  }
}

class JobSnapshot {
  const JobSnapshot({
    required this.id,
    required this.status,
    required this.progress,
    required this.stage,
    required this.filename,
    required this.source,
    required this.target,
    required this.dryRun,
    required this.createdAt,
    this.completedAt,
    this.result,
    this.error,
  });

  final String id;
  final String status;
  final int progress;
  final String stage;
  final String filename;
  final String source;
  final String target;
  final bool dryRun;
  final DateTime createdAt;
  final DateTime? completedAt;
  final ConversionResult? result;
  final JobErrorInfo? error;

  bool get isActive => status == 'queued' || status == 'running';
  bool get isSucceeded => status == 'succeeded';
  bool get isFailed => status == 'failed';

  String get statusLabel {
    if (status == 'succeeded' && dryRun) return '分析完成';
    return switch (status) {
      'queued' => '排队中',
      'running' => '处理中',
      'succeeded' => '已完成',
      'failed' => '未能完成',
      _ => status,
    };
  }

  JobSnapshot copyWith({
    String? status,
    int? progress,
    String? stage,
    DateTime? completedAt,
    bool clearCompletedAt = false,
    ConversionResult? result,
    JobErrorInfo? error,
    bool clearError = false,
  }) => JobSnapshot(
    id: id,
    status: status ?? this.status,
    progress: progress ?? this.progress,
    stage: stage ?? this.stage,
    filename: filename,
    source: source,
    target: target,
    dryRun: dryRun,
    createdAt: createdAt,
    completedAt: clearCompletedAt ? null : completedAt ?? this.completedAt,
    result: result ?? this.result,
    error: clearError ? null : error ?? this.error,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'status': status,
    'progress': progress,
    'stage': stage,
    'filename': filename,
    'source': source,
    'target': target,
    'dry_run': dryRun,
    'created_at': createdAt.toIso8601String(),
    'completed_at': completedAt?.toIso8601String(),
    'result': result?.toJson(),
    'error': error?.toJson(),
  };

  factory JobSnapshot.fromJson(Object? value) {
    final map = _asMap(value);
    if (map == null) {
      throw const FormatException('任务记录不是有效对象。');
    }
    final id = _asString(map['id']);
    if (id.isEmpty) throw const FormatException('任务记录缺少编号。');
    return JobSnapshot(
      id: id,
      status: _nonEmpty(_asString(map['status']), 'failed'),
      progress: _asInt(map['progress']) ?? 0,
      stage: _asString(map['stage']),
      filename: _asString(map['filename']),
      source: _nonEmpty(_asString(map['source']), 'xiaomi'),
      target: _nonEmpty(_asString(map['target']), 'honor'),
      dryRun: map['dry_run'] == true,
      createdAt:
          DateTime.tryParse(_asString(map['created_at'])) ?? DateTime.now(),
      completedAt: DateTime.tryParse(_asString(map['completed_at'])),
      result: map['result'] == null
          ? null
          : ConversionResult.fromJson(map['result']),
      error: map['error'] == null ? null : JobErrorInfo.fromJson(map['error']),
    );
  }
}

/// Selected source file handed to the controller by the platform picker.
class SelectedThemeFile {
  const SelectedThemeFile({
    required this.path,
    required this.name,
    required this.size,
    this.isTemporary = false,
  });

  final String path;
  final String name;
  final int size;

  /// True only for copies owned by the app's temporary selection cache.
  final bool isTemporary;
}

// ---------------------------------------------------------------------------
// Lenient JSON helpers. Local job files are written by this app, but a partial
// or older record should never crash the UI.

Map<String, Object?>? _asMap(Object? value) {
  if (value is Map<String, Object?>) return value;
  if (value is Map) {
    return value.map((key, item) => MapEntry(key.toString(), item));
  }
  return null;
}

String _asString(Object? value) => value is String ? value : '';

String _nonEmpty(String value, String fallback) =>
    value.isEmpty ? fallback : value;

int? _asInt(Object? value) {
  if (value is int) return value;
  if (value is num && value.isFinite) return value.toInt();
  return null;
}

List<String> _asStringList(Object? value) => value is List
    ? value.whereType<String>().toList(growable: false)
    : const [];

List<Object?> _asList(Object? value) =>
    value is List ? value.cast<Object?>() : const [];
