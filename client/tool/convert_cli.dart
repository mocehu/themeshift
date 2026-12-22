import 'dart:convert';
import 'dart:io';

import 'package:themeshift_client/core/converter.dart';
import 'package:themeshift_client/core/mapping.dart';
import 'package:themeshift_client/core/models.dart';

/// Host-side smoke helper:
/// `dart run tool/convert_cli.dart <input.mtz> <output-dir> [--dry-run] [--margin N]`
Future<void> main(List<String> args) async {
  if (args.length < 2) {
    stderr.writeln(
      'usage: dart run tool/convert_cli.dart <input.mtz> <output-dir> [--dry-run] [--margin N]',
    );
    exitCode = 2;
    return;
  }
  final input = args[0];
  final outputDir = args[1];
  final dryRun = args.contains('--dry-run');
  int? margin;
  final marginIndex = args.indexOf('--margin');
  if (marginIndex >= 0 && marginIndex + 1 < args.length) {
    margin = int.tryParse(args[marginIndex + 1]);
  }
  final mappingText = File(
    'assets/mappings/xiaomi_to_honor.json',
  ).readAsStringSync();
  final mapping = PackageMap.fromJson(jsonDecode(mappingText));
  final workDir = Directory.systemTemp.createTempSync('themeshift-cli-').path;
  final engine = LocalConversionEngine(mapping);
  final stopwatch = Stopwatch()..start();
  try {
    final result = await engine.convert(
      ConversionRequest(
        inputPath: input,
        outputDir: outputDir,
        workDir: workDir,
        dryRun: dryRun,
        iconMargin: margin,
      ),
      onProgress: (percent, stage) {
        stdout.writeln('[$percent%] $stage');
      },
    );
    stdout.writeln(jsonEncode(result.toJson()));
    stdout.writeln('elapsed=${stopwatch.elapsedMilliseconds}ms');
  } on ConversionException catch (error) {
    stderr.writeln('${error.code}: ${error.message}');
    exitCode = 1;
  } finally {
    final work = Directory(workDir);
    if (work.existsSync()) work.deleteSync(recursive: true);
  }
}
