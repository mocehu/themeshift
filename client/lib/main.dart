import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'app.dart';
import 'core/conversion_runner.dart';
import 'core/file_gateway.dart';
import 'core/mapping.dart';
import 'core/theme_shift_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final mappingJson = await rootBundle.loadString(
    'assets/mappings/xiaomi_to_honor.json',
  );
  final mapping = PackageMap.fromJson(jsonDecode(mappingJson));
  final controller = ThemeShiftController(
    runner: const IsolateConversionRunner(),
    gateway: const PlatformFileGateway(),
    mapping: mapping,
    mappingJson: mappingJson,
  );
  runApp(ThemeShiftApp(controller: controller));
  unawaited(controller.bootstrap());
}
