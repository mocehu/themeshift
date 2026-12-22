/// Bounded ZIP reading and deterministic, DOS-compatible ZIP writing.
///
/// The reader validates the central directory and portable member paths before
/// archive decoding. The writer emits the FAT-origin / DOS attribute bytes that
/// vendor theme installers expect, with fixed timestamps for reproducibility.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart' hide ZLibDecoder, ZLibEncoder;

import 'atomic_file.dart';
import 'models.dart';

const int _mib = 1024 * 1024;

class ArchiveLimits {
  const ArchiveLimits({
    this.maxMembers = 20000,
    this.maxArchiveBytes = 512 * _mib,
    this.maxMemberBytes = 64 * _mib,
    this.maxTotalBytes = 512 * _mib,
    this.maxTextBytes = 4 * _mib,
    this.maxDirectoryBytes = 16 * _mib,
    this.maxCompressionRatio = 200,
  });

  final int maxMembers;
  final int maxArchiveBytes;
  final int maxMemberBytes;
  final int maxTotalBytes;
  final int maxTextBytes;
  final int maxDirectoryBytes;
  final int maxCompressionRatio;

  static const local = ArchiveLimits();
}

ConversionException _archiveError(String detail) =>
    ConversionException('source_format', '主题压缩包不安全或已损坏：$detail，已中止读取。');

class ZipEntryInfo {
  const ZipEntryInfo({
    required this.name,
    required this.isDirectory,
    required this.method,
    required this.flags,
    required this.uncompressedSize,
    required this.compressedSize,
    required this.localHeaderOffset,
    required this.versionMadeBy,
    required this.externalAttributes,
    required this.crc32,
  });

  final String name;
  final bool isDirectory;
  final int method;
  final int flags;
  final int uncompressedSize;
  final int compressedSize;
  final int localHeaderOffset;
  final int versionMadeBy;
  final int externalAttributes;
  final int crc32;

  bool get hasDosAttributes {
    final system = (versionMadeBy >> 8) & 0xFF;
    final expected = isDirectory ? 0x10 : 0x20;
    return system == 0 && (externalAttributes & 0xFF) == expected;
  }
}

class ZipInspection {
  const ZipInspection({required this.entries});

  final List<ZipEntryInfo> entries;

  ZipEntryInfo? byName(String name) {
    for (final entry in entries) {
      if (entry.name == name) return entry;
    }
    return null;
  }
}

const Set<String> _windowsDevices = {
  'con',
  'prn',
  'aux',
  'nul',
  'clock\$',
  'conin\$',
  'conout\$',
  'com1',
  'com2',
  'com3',
  'com4',
  'com5',
  'com6',
  'com7',
  'com8',
  'com9',
  'lpt1',
  'lpt2',
  'lpt3',
  'lpt4',
  'lpt5',
  'lpt6',
  'lpt7',
  'lpt8',
  'lpt9',
  'com¹',
  'com²',
  'com³',
  'lpt¹',
  'lpt²',
  'lpt³',
};

int _u16(Uint8List bytes, int offset) =>
    bytes[offset] | (bytes[offset + 1] << 8);

int _u32(Uint8List bytes, int offset) =>
    bytes[offset] |
    (bytes[offset + 1] << 8) |
    (bytes[offset + 2] << 16) |
    (bytes[offset + 3] << 24);

int _u64(Uint8List bytes, int offset) {
  final low = _u32(bytes, offset);
  final high = _u32(bytes, offset + 4);
  return low + high * 0x100000000;
}

bool _startsWith(Uint8List bytes, int offset, List<int> signature) {
  if (offset < 0 || offset + signature.length > bytes.length) return false;
  for (var i = 0; i < signature.length; i++) {
    if (bytes[offset + i] != signature[i]) return false;
  }
  return true;
}

const _zip64LocatorSignature = [0x50, 0x4B, 0x06, 0x07];
const _zip64EocdSignature = [0x50, 0x4B, 0x06, 0x06];
const _centralSignature = [0x50, 0x4B, 0x01, 0x02];

String _decodeZipName(Uint8List raw, int flags) {
  if ((flags & 0x800) != 0) {
    return utf8.decode(raw, allowMalformed: true);
  }
  try {
    return utf8.decode(raw);
  } on FormatException {
    return latin1.decode(raw);
  }
}

/// Validate the central directory and every member before any decompression.
ZipInspection inspectZip(
  Uint8List bytes, {
  ArchiveLimits limits = ArchiveLimits.local,
}) {
  try {
    return _inspectZip(bytes, limits);
  } on ConversionException {
    rethrow;
  } catch (error) {
    throw _archiveError('ZIP 结构无效（$error）');
  }
}

ZipInspection _inspectZip(Uint8List bytes, ArchiveLimits limits) {
  final size = bytes.length;
  if (size > limits.maxArchiveBytes) {
    throw _archiveError('压缩包大小超过限制');
  }
  if (size < 22) throw _archiveError('缺少有效的 ZIP 结束记录');
  final tailSize = math.min(size, 65535 + 22);
  final tailStart = size - tailSize;
  var eocdOffset = -1;
  for (var i = size - 22; i >= tailStart; i--) {
    if (bytes[i] == 0x50 &&
        bytes[i + 1] == 0x4B &&
        bytes[i + 2] == 0x05 &&
        bytes[i + 3] == 0x06) {
      eocdOffset = i;
      break;
    }
  }
  if (eocdOffset < 0 || size - eocdOffset < 22) {
    throw _archiveError('缺少有效的 ZIP 结束记录');
  }
  final disk = _u16(bytes, eocdOffset + 4);
  final directoryDisk = _u16(bytes, eocdOffset + 6);
  final diskCount = _u16(bytes, eocdOffset + 8);
  var count = _u16(bytes, eocdOffset + 10);
  var directorySize = _u32(bytes, eocdOffset + 12);
  var directoryOffset = _u32(bytes, eocdOffset + 16);
  final commentLength = _u16(bytes, eocdOffset + 20);
  if (eocdOffset + 22 + commentLength != size) {
    throw _archiveError('ZIP 结束记录或注释长度无效');
  }
  var directoryEnd = eocdOffset;
  var recordDisk = disk;
  var recordDirectoryDisk = directoryDisk;
  var recordDiskCount = diskCount;
  if (eocdOffset >= 20 &&
      _startsWith(bytes, eocdOffset - 20, _zip64LocatorSignature)) {
    final locator = eocdOffset - 20;
    final zip64Disk = _u32(bytes, locator + 4);
    final totalDisks = _u32(bytes, locator + 16);
    if (zip64Disk != 0 || totalDisks != 1 || eocdOffset < 76) {
      throw _archiveError('不支持分卷 ZIP');
    }
    directoryEnd = eocdOffset - 76;
    if (!_startsWith(bytes, directoryEnd, _zip64EocdSignature)) {
      throw _archiveError('ZIP64 结束记录无效');
    }
    final recordSize = _u64(bytes, directoryEnd + 4);
    if (recordSize != 44) {
      throw _archiveError('不支持带扩展结束记录的 ZIP64');
    }
    recordDisk = _u32(bytes, directoryEnd + 16);
    recordDirectoryDisk = _u32(bytes, directoryEnd + 20);
    recordDiskCount = _u64(bytes, directoryEnd + 24);
    count = _u64(bytes, directoryEnd + 32);
    directorySize = _u64(bytes, directoryEnd + 40);
    directoryOffset = _u64(bytes, directoryEnd + 48);
  }
  if (recordDisk != 0 || recordDirectoryDisk != 0 || recordDiskCount != count) {
    throw _archiveError('不支持分卷 ZIP');
  }
  if (count > limits.maxMembers) {
    throw _archiveError('压缩包条目数量超过限制');
  }
  if (directorySize > limits.maxDirectoryBytes) {
    throw _archiveError('ZIP 中央目录大小超过限制');
  }
  final start = directoryEnd - directorySize;
  if (start < 0 || directoryOffset > start) {
    throw _archiveError('ZIP 中央目录位置无效');
  }

  final entries = <ZipEntryInfo>[];
  final paths = <String, ({List<String> spelling, bool directory})>{};
  final explicit = <String>{};
  var total = 0;
  var cursor = start;
  final directoryLimit = directoryEnd;
  while (cursor < directoryLimit) {
    if (entries.length >= limits.maxMembers) {
      throw _archiveError('压缩包实际条目数量超过限制');
    }
    if (directoryLimit - cursor < 46 ||
        !_startsWith(bytes, cursor, _centralSignature)) {
      throw _archiveError('ZIP 中央目录记录无效');
    }
    final versionMadeBy = _u16(bytes, cursor + 4);
    final flags = _u16(bytes, cursor + 8);
    final method = _u16(bytes, cursor + 10);
    final crc = _u32(bytes, cursor + 16);
    var compressedSize = _u32(bytes, cursor + 20);
    var uncompressedSize = _u32(bytes, cursor + 24);
    final nameLength = _u16(bytes, cursor + 28);
    final extraLength = _u16(bytes, cursor + 30);
    final commentLength = _u16(bytes, cursor + 32);
    var diskStart = _u16(bytes, cursor + 34);
    final externalAttributes = _u32(bytes, cursor + 38);
    var localHeaderOffset = _u32(bytes, cursor + 42);
    final recordLength = 46 + nameLength + extraLength + commentLength;
    if (cursor + recordLength > directoryLimit) {
      throw _archiveError('ZIP 中央目录记录不完整');
    }
    final rawName = Uint8List.sublistView(
      bytes,
      cursor + 46,
      cursor + 46 + nameLength,
    );
    final original = _decodeZipName(rawName, flags);
    final name = original.replaceAll('\\', '/');
    final isDirectory = name.endsWith('/');
    final parts = _validateMemberPath(
      original: original,
      name: name,
      isDirectory: isDirectory,
      externalAttributes: externalAttributes,
    );

    if (compressedSize == 0xFFFFFFFF ||
        uncompressedSize == 0xFFFFFFFF ||
        localHeaderOffset == 0xFFFFFFFF ||
        diskStart == 0xFFFF) {
      final extraStart = cursor + 46 + nameLength;
      final extraEnd = extraStart + extraLength;
      int? zip64Offset;
      var zip64Length = 0;
      var position = extraStart;
      while (position < extraEnd) {
        if (extraEnd - position < 4) {
          throw _archiveError('ZIP 扩展字段不完整 $original');
        }
        final id = _u16(bytes, position);
        final length = _u16(bytes, position + 2);
        position += 4;
        if (length > extraEnd - position) {
          throw _archiveError('ZIP 扩展字段不完整 $original');
        }
        if (id == 0x0001) {
          if (zip64Offset != null) {
            throw _archiveError('ZIP64 扩展字段重复 $original');
          }
          zip64Offset = position;
          zip64Length = length;
        }
        position += length;
      }
      if (zip64Offset == null) {
        throw _archiveError('缺少 ZIP64 扩展字段 $original');
      }
      var zip64Position = zip64Offset;
      final zip64End = zip64Offset + zip64Length;
      int nextU64() {
        if (zip64End - zip64Position < 8) {
          throw _archiveError('ZIP64 扩展字段不完整 $original');
        }
        final value = _u64(bytes, zip64Position);
        zip64Position += 8;
        return value;
      }

      if (uncompressedSize == 0xFFFFFFFF) uncompressedSize = nextU64();
      if (compressedSize == 0xFFFFFFFF) compressedSize = nextU64();
      if (localHeaderOffset == 0xFFFFFFFF) localHeaderOffset = nextU64();
      if (diskStart == 0xFFFF) {
        if (zip64End - zip64Position < 4) {
          throw _archiveError('ZIP64 扩展字段不完整 $original');
        }
        diskStart = _u32(bytes, zip64Position);
        zip64Position += 4;
      }
    }

    if (diskStart != 0) throw _archiveError('不支持分卷 ZIP');
    if ((flags & 1) != 0) throw _archiveError('不支持加密条目 $original');
    if (method != 0 && method != 8) {
      throw _archiveError('不支持的 ZIP 压缩算法 $method（$original）');
    }
    final memberLimit = limits.maxArchiveBytes;
    if (uncompressedSize < 0 ||
        compressedSize < 0 ||
        uncompressedSize > memberLimit) {
      throw _archiveError('条目大小超过限制 $original');
    }
    final ratioAllowance = math.max(
      _mib,
      compressedSize * limits.maxCompressionRatio,
    );
    if (uncompressedSize > ratioAllowance) {
      throw _archiveError('压缩比超过限制 $original');
    }
    total += uncompressedSize;
    if (total > limits.maxTotalBytes) {
      throw _archiveError('解压总大小超过限制');
    }
    if (isDirectory && uncompressedSize != 0) {
      throw _archiveError('目录条目包含数据 $original');
    }

    for (var depth = 1; depth <= parts.length; depth++) {
      final spelling = parts.sublist(0, depth);
      final key = spelling
          .map((part) => part.toUpperCase().toLowerCase())
          .join('/');
      final directory = depth < parts.length || isDirectory;
      final existing = paths[key];
      if (existing == null && paths.length >= 2 * limits.maxMembers) {
        throw _archiveError('解压路径数量超过限制（包括隐式目录）');
      }
      if (existing != null &&
          (!_sameParts(existing.spelling, spelling) ||
              !existing.directory ||
              !directory ||
              (depth == parts.length && explicit.contains(key)))) {
        throw _archiveError('重复、归一化冲突或文件/目录冲突 $original');
      }
      paths[key] = (spelling: spelling, directory: directory);
    }
    explicit.add(
      parts.map((part) => part.toUpperCase().toLowerCase()).join('/'),
    );

    entries.add(
      ZipEntryInfo(
        name: name,
        isDirectory: isDirectory,
        method: method,
        flags: flags,
        uncompressedSize: uncompressedSize,
        compressedSize: compressedSize,
        localHeaderOffset: localHeaderOffset,
        versionMadeBy: versionMadeBy,
        externalAttributes: externalAttributes,
        crc32: crc,
      ),
    );
    cursor += recordLength;
  }
  if (entries.length != count) {
    throw _archiveError('ZIP 中央目录条目数量不一致');
  }
  return ZipInspection(entries: entries);
}

bool _sameParts(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

List<String> _validateMemberPath({
  required String original,
  required String name,
  required bool isDirectory,
  required int externalAttributes,
}) {
  if (name.isEmpty || name.startsWith('/')) {
    throw _archiveError('非法路径 $original');
  }
  for (final code in name.codeUnits) {
    if (code < 32) throw _archiveError('非法路径 $original');
  }
  if (name.length > 1024) throw _archiveError('路径过长 $original');
  final body = isDirectory ? name.substring(0, name.length - 1) : name;
  final parts = body.split('/');
  if (parts.length > 32) throw _archiveError('路径过长 $original');
  for (final part in parts) {
    if (part.isEmpty ||
        part == '.' ||
        part == '..' ||
        part.length > 255 ||
        part.endsWith('.') ||
        part.endsWith(' ')) {
      throw _archiveError('非法或不兼容 Windows 的路径 $original');
    }
    for (final code in part.codeUnits) {
      if ('<>:"|?*'.codeUnits.contains(code)) {
        throw _archiveError('非法或不兼容 Windows 的路径 $original');
      }
    }
    final stem = part.split('.').first;
    final device = stem.replaceFirst(RegExp(r' +$'), '').toLowerCase();
    final shortAlias = RegExp(r'~[0-9]+$').hasMatch(stem);
    if (_windowsDevices.contains(device) || shortAlias) {
      throw _archiveError('非法或不兼容 Windows 的路径 $original');
    }
  }

  final mode = (externalAttributes >> 16) & 0xFFFF;
  final fileType = mode & 0xF000;
  if ((fileType != 0 && fileType != 0x8000 && fileType != 0x4000) ||
      (externalAttributes & 0x400) != 0) {
    throw _archiveError('不允许符号链接或特殊文件 $original');
  }
  if (fileType == 0x4000 && !isDirectory) {
    throw _archiveError('目录路径缺少末尾分隔符 $original');
  }
  return parts;
}

/// A fully validated ZIP. Reads decompress lazily and release cached content.
class SafeZip {
  SafeZip._(this._files, this.inspection, this._limits);

  final Map<String, ArchiveFile> _files;
  final ZipInspection inspection;
  final ArchiveLimits _limits;

  static SafeZip open(
    Uint8List bytes, {
    ArchiveLimits limits = ArchiveLimits.local,
  }) {
    final inspection = inspectZip(bytes, limits: limits);
    Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(
        bytes,
        verify: true,
        throwOnError: true,
      );
    } catch (error) {
      throw _archiveError('ZIP 读取失败：$error');
    }
    final files = <String, ArchiveFile>{};
    for (final file in archive) {
      final name = file.name.replaceAll('\\', '/');
      if (file.isDirectory) continue;
      files[name] = file;
    }
    if (files.length !=
        inspection.entries.where((entry) => !entry.isDirectory).length) {
      throw _archiveError('ZIP 条目数量与中央目录不一致');
    }
    return SafeZip._(files, inspection, limits);
  }

  Iterable<String> get names => _files.keys;

  bool contains(String name) => _files.containsKey(name);

  bool hasDirectory(String name) =>
      _files.keys.any((file) => file.startsWith(name));

  Uint8List read(String name, {int? maxBytes}) {
    final file = _files[name];
    if (file == null) {
      throw _archiveError('缺少条目 $name');
    }
    final entry = inspection.byName(name);
    if (entry == null || entry.isDirectory) {
      throw _archiveError('缺少文件条目 $name');
    }
    final allowed = maxBytes ?? _limits.maxMemberBytes;
    if (entry.uncompressedSize > allowed) {
      throw _archiveError('条目大小超过限制 $name');
    }
    try {
      final content = file.readBytes();
      if (content == null) throw _archiveError('条目无法解压 $name');
      if (content.length != entry.uncompressedSize) {
        throw _archiveError('条目实际大小与记录不一致 $name');
      }
      return content;
    } on ConversionException {
      rethrow;
    } catch (error) {
      throw _archiveError('ZIP 读取失败：$error');
    }
  }

  /// Drop cached decompressed bytes after the final use of an entry.
  void release(String name) {
    _files[name]?.clear();
  }
}

/// Simple in-memory store used when icons are kept as an `icons/` directory
/// inside the outer MTZ instead of a nested `icons` ZIP.
class MemoryEntryStore {
  MemoryEntryStore(this._files);

  final Map<String, Uint8List> _files;

  Iterable<String> get names => _files.keys;

  Uint8List read(String name) {
    final bytes = _files[name];
    if (bytes == null) throw _archiveError('缺少条目 $name');
    return bytes;
  }
}

// ---------------------------------------------------------------------------
// ZIP writer

class ZipWriteEntry {
  const ZipWriteEntry.file(this.arcName, {this.sourcePath, this.bytes})
    : assert((sourcePath != null) != (bytes != null));

  const ZipWriteEntry.directory(this.arcName) : sourcePath = null, bytes = null;

  final String arcName;
  final String? sourcePath;
  final Uint8List? bytes;
}

class _PreparedEntry {
  _PreparedEntry({
    required this.arcName,
    required this.isDirectory,
    this.sourcePath,
    this.bytes,
  });

  final String arcName;
  final bool isDirectory;
  final String? sourcePath;
  final Uint8List? bytes;
}

class _WrittenEntry {
  _WrittenEntry({
    required this.nameBytes,
    required this.isDirectory,
    required this.flags,
    required this.crc32,
    required this.compressedSize,
    required this.uncompressedSize,
    required this.localHeaderOffset,
  });

  final List<int> nameBytes;
  final bool isDirectory;
  final int flags;
  final int crc32;
  final int compressedSize;
  final int uncompressedSize;
  final int localHeaderOffset;
}

bool _hasNonAscii(String value) => value.codeUnits.any((code) => code > 0x7F);

class _CountingSink implements Sink<List<int>> {
  _CountingSink(this._output);

  final _ZipOutput _output;
  int count = 0;

  @override
  void add(List<int> data) {
    count += data.length;
    _output.write(data);
  }

  @override
  void close() {}
}

class _ZipOutput {
  _ZipOutput(this._file);

  final RandomAccessFile _file;
  final BytesBuilder _buffer = BytesBuilder(copy: false);
  int length = 0;

  void write(List<int> data) {
    _buffer.add(data);
    length += data.length;
    if (_buffer.length >= 256 * 1024) flush();
  }

  void flush() {
    if (_buffer.isEmpty) return;
    _file.writeFromSync(_buffer.takeBytes());
  }

  void patch(int offset, List<int> data) {
    flush();
    _file.setPositionSync(offset);
    _file.writeFromSync(data);
    _file.setPositionSync(length);
  }

  Future<void> close() async {
    flush();
    await _file.close();
  }
}

List<int> _le16(int value) => [value & 0xFF, (value >> 8) & 0xFF];

List<int> _le32(int value) => [
  value & 0xFF,
  (value >> 8) & 0xFF,
  (value >> 16) & 0xFF,
  (value >> 24) & 0xFF,
];

List<int> _concat(List<List<int>> parts) {
  final builder = BytesBuilder(copy: false);
  for (final part in parts) {
    builder.add(part);
  }
  return builder.takeBytes();
}

const int _dosTime = 0;
const int _dosDate = 0x21; // 1980-01-01

List<int> _localHeader({
  required List<int> nameBytes,
  required int flags,
  required int method,
  required int crc32,
  required int compressedSize,
  required int uncompressedSize,
}) => _concat([
  const [0x50, 0x4B, 0x03, 0x04],
  _le16(20),
  _le16(flags),
  _le16(method),
  _le16(_dosTime),
  _le16(_dosDate),
  _le32(crc32),
  _le32(compressedSize),
  _le32(uncompressedSize),
  _le16(nameBytes.length),
  _le16(0),
  nameBytes,
]);

List<int> _centralHeader(_WrittenEntry entry) => _concat([
  const [0x50, 0x4B, 0x01, 0x02],
  _le16(0x0014), // MS-DOS / FAT origin, version 2.0
  _le16(20),
  _le16(entry.flags),
  _le16(entry.isDirectory ? 0 : 8),
  _le16(_dosTime),
  _le16(_dosDate),
  _le32(entry.crc32),
  _le32(entry.compressedSize),
  _le32(entry.uncompressedSize),
  _le16(entry.nameBytes.length),
  _le16(0),
  _le16(0),
  _le16(0),
  _le16(0),
  _le32(entry.isDirectory ? 0x10 : 0x20),
  _le32(entry.localHeaderOffset),
  entry.nameBytes,
]);

List<_PreparedEntry> _prepareEntries(List<ZipWriteEntry> entries) {
  final prepared = <_PreparedEntry>[];
  final written = <String>{};
  void addDirectories(String arcName) {
    final parts = arcName.split('/');
    for (var depth = 1; depth < parts.length; depth++) {
      final directory = '${parts.sublist(0, depth).join('/')}/';
      if (written.add(directory)) {
        prepared.add(_PreparedEntry(arcName: directory, isDirectory: true));
      }
    }
  }

  for (final entry in entries) {
    final arcName = entry.arcName.replaceAll('\\', '/');
    if (arcName.isEmpty ||
        arcName.startsWith('/') ||
        arcName.split('/').any((part) => part == '..' || part == '.')) {
      throw ArgumentError.value(entry.arcName, 'arcName', '非法归档路径');
    }
    if (arcName.endsWith('/')) {
      if (written.add(arcName)) {
        prepared.add(_PreparedEntry(arcName: arcName, isDirectory: true));
      }
      continue;
    }
    addDirectories(arcName);
    if (!written.add(arcName)) {
      throw ArgumentError.value(entry.arcName, 'arcName', '重复的归档路径');
    }
    prepared.add(
      _PreparedEntry(
        arcName: arcName,
        isDirectory: false,
        sourcePath: entry.sourcePath,
        bytes: entry.bytes,
      ),
    );
  }
  return prepared;
}

/// Write a deterministic deflated ZIP with explicit parent directories.
Future<void> writeZip(String destination, List<ZipWriteEntry> entries) async {
  final prepared = _prepareEntries(entries);
  if (prepared.length > 0xFFFF) {
    throw const ConversionException('validation_failed', '输出归档条目过多，无法写入 ZIP。');
  }
  final target = File(destination);
  await target.parent.create(recursive: true);
  final temporary = File('$destination.tmp');
  if (await temporary.exists()) await temporary.delete();
  final raf = await temporary.open(mode: FileMode.write);
  final output = _ZipOutput(raf);
  final writtenEntries = <_WrittenEntry>[];
  try {
    for (final entry in prepared) {
      final nameBytes = utf8.encode(entry.arcName);
      final flags = _hasNonAscii(entry.arcName) ? 0x800 : 0;
      final headerOffset = output.length;
      if (entry.isDirectory) {
        output.write(
          _localHeader(
            nameBytes: nameBytes,
            flags: flags,
            method: 0,
            crc32: 0,
            compressedSize: 0,
            uncompressedSize: 0,
          ),
        );
        writtenEntries.add(
          _WrittenEntry(
            nameBytes: nameBytes,
            isDirectory: true,
            flags: flags,
            crc32: 0,
            compressedSize: 0,
            uncompressedSize: 0,
            localHeaderOffset: headerOffset,
          ),
        );
        continue;
      }

      output.write(
        _localHeader(
          nameBytes: nameBytes,
          flags: flags,
          method: 8,
          crc32: 0,
          compressedSize: 0,
          uncompressedSize: 0,
        ),
      );
      final counting = _CountingSink(output);
      final deflater = ZLibEncoder(
        raw: true,
        level: 6,
      ).startChunkedConversion(counting);
      var crc = 0;
      var uncompressed = 0;
      void consume(List<int> chunk) {
        if (chunk.isEmpty) return;
        crc = getCrc32(chunk, crc);
        uncompressed += chunk.length;
        deflater.add(chunk);
      }

      if (entry.bytes != null) {
        final bytes = entry.bytes!;
        for (var offset = 0; offset < bytes.length; offset += 64 * 1024) {
          consume(
            Uint8List.sublistView(
              bytes,
              offset,
              math.min(offset + 64 * 1024, bytes.length),
            ),
          );
        }
      } else {
        await for (final chunk in File(entry.sourcePath!).openRead()) {
          consume(chunk);
        }
      }
      deflater.close();
      output.flush();
      final compressed = counting.count;
      final patch = _concat([
        _le32(crc),
        _le32(compressed),
        _le32(uncompressed),
      ]);
      output.patch(headerOffset + 14, patch);
      writtenEntries.add(
        _WrittenEntry(
          nameBytes: nameBytes,
          isDirectory: false,
          flags: flags,
          crc32: crc,
          compressedSize: compressed,
          uncompressedSize: uncompressed,
          localHeaderOffset: headerOffset,
        ),
      );
    }

    final centralOffset = output.length;
    for (final entry in writtenEntries) {
      output.write(_centralHeader(entry));
    }
    final centralSize = output.length - centralOffset;
    output.write(
      _concat([
        const [0x50, 0x4B, 0x05, 0x06],
        _le16(0),
        _le16(0),
        _le16(writtenEntries.length),
        _le16(writtenEntries.length),
        _le32(centralSize),
        _le32(centralOffset),
        _le16(0),
      ]),
    );
    await output.close();
  } catch (_) {
    try {
      await raf.close();
    } catch (_) {}
    try {
      if (await temporary.exists()) await temporary.delete();
    } catch (_) {}
    rethrow;
  }
  await replaceFile(temporary, target);
}

/// Write UTF-8 text without a BOM and with Unix line endings, atomically.
Future<void> writeTextLf(String destination, String text) async {
  final normalized = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final file = File(destination);
  await file.parent.create(recursive: true);
  final temporary = File('$destination.tmp');
  await temporary.writeAsBytes(utf8.encode(normalized), flush: true);
  await replaceFile(temporary, file);
}
