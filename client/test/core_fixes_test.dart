import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:themeshift_client/core/atomic_file.dart';
import 'package:themeshift_client/core/file_gateway.dart';
import 'package:themeshift_client/core/imaging.dart';
import 'package:themeshift_client/core/models.dart';

import 'test_support.dart';

void main() {
  test(
    'downscaling transparent icons keeps edge colors instead of dark halos',
    () {
      final source = img.Image(width: 193, height: 193, numChannels: 4);
      for (final pixel in source) {
        if (pixel.x < 90) {
          pixel.setRgba(0, 0, 0, 0);
        } else {
          pixel.setRgba(230, 70, 60, 255);
        }
      }
      final output = normalizeIconToPng(
        img.encodePng(source),
        sourceName: 'halo.png',
        canvasSize: 48,
        contentSize: 48,
      );
      final resized = decodeRgba(output, name: 'halo.png');
      var partialPixels = 0;
      var maxRed = 0;
      for (final pixel in resized) {
        if (pixel.a > 10 && pixel.a < 245) {
          partialPixels++;
          if (pixel.r > maxRed) maxRed = pixel.r.toInt();
        }
      }
      expect(partialPixels, greaterThan(0));
      expect(maxRed, greaterThanOrEqualTo(180));
    },
  );

  test(
    'content-stream cache enforces limits and removes partial files',
    () async {
      final root = createTempDirectory('themeshift-cache-');
      addTearDown(() => root.deleteSync(recursive: true));

      final declaredDir = Directory(p.join(root.path, 'declared'));
      await expectLater(
        cachePickedFile(
          cacheDir: declaredDir,
          fileName: 'huge.mtz',
          bytes: const Stream.empty(),
          maxBytes: 5,
          declaredSize: 6,
        ),
        throwsA(
          isA<ConversionException>().having(
            (error) => error.message,
            'message',
            contains('本地处理上限'),
          ),
        ),
      );
      expect(declaredDir.existsSync(), isFalse);

      final cacheDir = Directory(p.join(root.path, 'cache'));
      await expectLater(
        cachePickedFile(
          cacheDir: cacheDir,
          fileName: 'large.mtz',
          bytes: Stream.fromIterable([
            Uint8List.fromList([1, 2, 3]),
            Uint8List.fromList([4, 5, 6]),
          ]),
          maxBytes: 5,
        ),
        throwsA(isA<ConversionException>()),
      );
      expect(cacheDir.listSync(), isEmpty);

      final failingBytes = StreamController<List<int>>();
      final failed = expectLater(
        cachePickedFile(
          cacheDir: cacheDir,
          fileName: 'broken.mtz',
          bytes: failingBytes.stream,
          maxBytes: 64,
        ),
        throwsA(isA<StateError>()),
      );
      failingBytes.add([1, 2, 3]);
      failingBytes.addError(StateError('read failed'));
      await failingBytes.close();
      await failed;
      expect(cacheDir.listSync(), isEmpty);

      final cached = await cachePickedFile(
        cacheDir: cacheDir,
        fileName: 'theme.mtz',
        bytes: Stream.fromIterable([
          Uint8List.fromList([1, 2]),
          Uint8List.fromList([3, 4]),
        ]),
        maxBytes: 64,
        declaredSize: 4,
      );
      expect(File(cached).readAsBytesSync(), [1, 2, 3, 4]);
      expect(cacheDir.listSync(), hasLength(1));

      final longName = await cachePickedFile(
        cacheDir: cacheDir,
        fileName: '${'🎨' * 100}.mtz',
        bytes: Stream.value([1]),
        maxBytes: 64,
      );
      final longBasename = p.basename(longName);
      expect(utf8.encode(longBasename).length, lessThanOrEqualTo(160));
      expect(longBasename.endsWith('.mtz'), isTrue);
    },
  );

  test(
    'replaceFile overwrites an existing destination without leftovers',
    () async {
      final root = createTempDirectory('themeshift-atomic-');
      addTearDown(() => root.deleteSync(recursive: true));
      final target = File(p.join(root.path, 'target.txt'))
        ..writeAsStringSync('old');
      final staged = File(p.join(root.path, 'staged.txt'))
        ..writeAsStringSync('new');
      await replaceFile(staged, target);
      expect(target.readAsStringSync(), 'new');
      expect(staged.existsSync(), isFalse);
      expect(root.listSync().map((entity) => p.basename(entity.path)), [
        'target.txt',
      ]);

      final missingStaged = File(p.join(root.path, 'missing.txt'));
      await expectLater(
        replaceFile(missingStaged, target),
        throwsA(isA<FileSystemException>()),
      );
      expect(target.readAsStringSync(), 'new');
    },
  );
}
