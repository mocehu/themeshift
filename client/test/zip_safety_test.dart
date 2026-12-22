import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart' hide ZLibDecoder, ZLibEncoder;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:themeshift_client/core/models.dart';
import 'package:themeshift_client/core/zip_safety.dart';

import 'test_support.dart';

void _addU16(BytesBuilder builder, int value) {
  builder.add([value & 0xFF, (value >> 8) & 0xFF]);
}

void _addU32(BytesBuilder builder, int value) {
  builder.add([
    value & 0xFF,
    (value >> 8) & 0xFF,
    (value >> 16) & 0xFF,
    (value >> 24) & 0xFF,
  ]);
}

void _addU64(BytesBuilder builder, int value) {
  _addU32(builder, value & 0xFFFFFFFF);
  _addU32(builder, value >> 32);
}

Uint8List _centralDirectoryOnlyZip({
  required bool includeExtra,
  int extraCopies = 1,
  int zip64PayloadBytes = 24,
}) {
  const nameText = 'a.txt';
  final name = Uint8List.fromList(ascii.encode(nameText));
  final extra = BytesBuilder();
  if (includeExtra) {
    for (var copy = 0; copy < extraCopies; copy++) {
      _addU16(extra, 1);
      _addU16(extra, zip64PayloadBytes);
      if (zip64PayloadBytes >= 8) _addU64(extra, 7);
      if (zip64PayloadBytes >= 16) _addU64(extra, 7);
      if (zip64PayloadBytes >= 24) _addU64(extra, 0);
    }
  }
  final extraBytes = extra.toBytes();
  final central = BytesBuilder();
  _addU32(central, 0x02014b50);
  _addU16(central, 0);
  _addU16(central, 20);
  _addU16(central, 0);
  _addU16(central, 0);
  _addU16(central, 0);
  _addU16(central, 0);
  _addU32(central, 0);
  _addU32(central, 0xFFFFFFFF);
  _addU32(central, 0xFFFFFFFF);
  _addU16(central, name.length);
  _addU16(central, extraBytes.length);
  _addU16(central, 0);
  _addU16(central, 0);
  _addU16(central, 0);
  _addU32(central, 0x20);
  _addU32(central, 0xFFFFFFFF);
  central.add(name);
  central.add(extraBytes);
  final centralBytes = central.toBytes();
  final eocd = BytesBuilder();
  _addU32(eocd, 0x06054b50);
  _addU16(eocd, 0);
  _addU16(eocd, 0);
  _addU16(eocd, 1);
  _addU16(eocd, 1);
  _addU32(eocd, centralBytes.length);
  _addU32(eocd, 0);
  _addU16(eocd, 0);
  return Uint8List.fromList([...centralBytes, ...eocd.toBytes()]);
}

void main() {
  test(
    'writes deterministic DOS-compatible archives with explicit parent folders',
    () async {
      final root = createTempDirectory('themeshift-zip-');
      addTearDown(() => root.deleteSync(recursive: true));
      final source = File(p.join(root.path, 'b.txt'))
        ..writeAsStringSync('hello zip');
      final first = p.join(root.path, 'first.zip');
      final second = p.join(root.path, 'second.zip');
      final entries = [
        ZipWriteEntry.file('preview/a.txt', bytes: utf8.encode('preview data')),
        ZipWriteEntry.file('b.txt', sourcePath: source.path),
      ];
      await writeZip(first, entries);
      await writeZip(second, entries);

      final firstBytes = File(first).readAsBytesSync();
      final secondBytes = File(second).readAsBytesSync();
      expect(firstBytes, secondBytes);
      final zip = SafeZip.open(firstBytes);
      expect(zip.names.toList(), ['preview/a.txt', 'b.txt']);
      expect(zip.inspection.entries.map((entry) => entry.name).toList(), [
        'preview/',
        'preview/a.txt',
        'b.txt',
      ]);
      expect(
        zip.inspection.entries.every((entry) => entry.hasDosAttributes),
        isTrue,
      );
      expect(zip.inspection.entries.first.isDirectory, isTrue);
      expect(zip.inspection.entries.first.method, 0);
      expect(zip.inspection.entries.last.method, 8);
      expect(utf8.decode(zip.read('preview/a.txt')), 'preview data');
      expect(utf8.decode(zip.read('b.txt')), 'hello zip');
    },
  );

  test(
    'rejects too many entries, high compression ratios and encrypted flags',
    () async {
      final archive = Archive();
      for (var i = 0; i < 3; i++) {
        archive.add(ArchiveFile.bytes('file$i.txt', utf8.encode('data $i')));
      }
      final bytes = Uint8List.fromList(ZipEncoder().encodeBytes(archive));
      expect(
        () => inspectZip(bytes, limits: const ArchiveLimits(maxMembers: 2)),
        throwsA(
          isA<ConversionException>().having(
            (error) => error.message,
            'message',
            contains('条目数量超过限制'),
          ),
        ),
      );

      final bomb = Archive()
        ..add(ArchiveFile.bytes('zeros.bin', Uint8List(2 * 1024 * 1024)));
      final bombBytes = Uint8List.fromList(ZipEncoder().encodeBytes(bomb));
      expect(
        () => inspectZip(bombBytes),
        throwsA(
          isA<ConversionException>().having(
            (error) => error.message,
            'message',
            contains('压缩比超过限制'),
          ),
        ),
      );

      final encrypted = Uint8List.fromList(bytes);
      final signature = [0x50, 0x4B, 0x01, 0x02];
      var central = -1;
      for (var i = 0; i + 4 <= encrypted.length; i++) {
        if (encrypted[i] == signature[0] &&
            encrypted[i + 1] == signature[1] &&
            encrypted[i + 2] == signature[2] &&
            encrypted[i + 3] == signature[3]) {
          central = i;
          break;
        }
      }
      expect(central, greaterThanOrEqualTo(0));
      encrypted[central + 8] |= 0x01;
      expect(
        () => inspectZip(encrypted),
        throwsA(
          isA<ConversionException>().having(
            (error) => error.message,
            'message',
            contains('不支持加密条目'),
          ),
        ),
      );
    },
  );

  test(
    'reads per-entry ZIP64 sizes and offsets from the central extra field',
    () {
      final inspection = inspectZip(
        _centralDirectoryOnlyZip(includeExtra: true),
      );
      expect(inspection.entries, hasLength(1));
      final entry = inspection.entries.single;
      expect(entry.name, 'a.txt');
      expect(entry.uncompressedSize, 7);
      expect(entry.compressedSize, 7);
      expect(entry.localHeaderOffset, 0);
    },
  );

  test('rejects a ZIP64 sentinel without a matching extra field', () {
    expect(
      () => inspectZip(_centralDirectoryOnlyZip(includeExtra: false)),
      throwsA(
        isA<ConversionException>().having(
          (error) => error.message,
          'message',
          contains('缺少 ZIP64 扩展字段'),
        ),
      ),
    );
  });

  test('rejects an incomplete ZIP64 entry extra field', () {
    expect(
      () => inspectZip(
        _centralDirectoryOnlyZip(includeExtra: true, zip64PayloadBytes: 8),
      ),
      throwsA(
        isA<ConversionException>().having(
          (error) => error.message,
          'message',
          contains('ZIP64 扩展字段不完整'),
        ),
      ),
    );
  });

  test('rejects duplicate ZIP64 extra fields', () {
    expect(
      () => inspectZip(
        _centralDirectoryOnlyZip(includeExtra: true, extraCopies: 2),
      ),
      throwsA(
        isA<ConversionException>().having(
          (error) => error.message,
          'message',
          contains('ZIP64 扩展字段重复'),
        ),
      ),
    );
  });
}
