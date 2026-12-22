/// Runs the local conversion engine in a background isolate so image work never
/// blocks the UI. Tests can inject a synchronous fake runner.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'converter.dart';
import 'mapping.dart';
import 'models.dart';

typedef ProgressCallback = void Function(int percent, String stage);

abstract class ConversionRunner {
  Future<ConversionResult> run({
    required ConversionRequest request,
    required String mappingJson,
    required ProgressCallback onProgress,
  });
}

class IsolateConversionRunner implements ConversionRunner {
  const IsolateConversionRunner();

  @override
  Future<ConversionResult> run({
    required ConversionRequest request,
    required String mappingJson,
    required ProgressCallback onProgress,
  }) async {
    final receivePort = ReceivePort();
    final errorPort = ReceivePort();
    final completer = Completer<ConversionResult>();
    Isolate? isolate;

    void cleanup() {
      receivePort.close();
      errorPort.close();
    }

    void fail(String code, String message) {
      if (completer.isCompleted) return;
      cleanup();
      isolate?.kill(priority: Isolate.immediate);
      completer.completeError(ConversionException(code, message));
    }

    receivePort.listen((message) {
      if (message is! Map) return;
      final type = message['type'];
      if (type == 'progress') {
        final percent = message['percent'];
        final stage = message['stage'];
        if (percent is int && stage is String) {
          onProgress(percent, stage);
        }
      } else if (type == 'result') {
        if (completer.isCompleted) return;
        cleanup();
        try {
          completer.complete(ConversionResult.fromJson(message['result']));
        } catch (error) {
          completer.completeError(
            ConversionException('internal_error', '无法读取转换结果：$error'),
          );
        }
      } else if (type == 'error') {
        fail(
          (message['code'] as String?) ?? 'internal_error',
          (message['message'] as String?) ?? '转换失败，请重试。',
        );
      }
    });
    errorPort.listen((message) {
      fail('internal_error', '转换引擎异常退出，请重试或检查主题文件是否完整。');
    });

    try {
      isolate = await Isolate.spawn<Map<String, Object?>>(
        _conversionWorker,
        <String, Object?>{
          'port': receivePort.sendPort,
          'request': request.toJson(),
          'mappingJson': mappingJson,
        },
        onError: errorPort.sendPort,
        errorsAreFatal: true,
        debugName: 'themeshift-converter',
      );
    } catch (error) {
      fail('internal_error', '无法启动本地转换引擎：$error');
    }
    return completer.future;
  }
}

Future<void> _conversionWorker(Map<String, Object?> message) async {
  final sendPort = message['port']! as SendPort;
  try {
    final requestMap = (message['request']! as Map).cast<String, Object?>();
    final request = ConversionRequest.fromJson(requestMap);
    final mapping = PackageMap.fromJson(
      jsonDecode(message['mappingJson']! as String),
    );
    final engine = LocalConversionEngine(mapping);
    final result = await engine.convert(
      request,
      onProgress: (percent, stage) {
        sendPort.send(<String, Object?>{
          'type': 'progress',
          'percent': percent,
          'stage': stage,
        });
      },
    );
    sendPort.send(<String, Object?>{
      'type': 'result',
      'result': result.toJson(),
    });
  } on ConversionException catch (error) {
    sendPort.send(<String, Object?>{
      'type': 'error',
      'code': error.code,
      'message': error.message,
    });
  } catch (error) {
    sendPort.send(<String, Object?>{
      'type': 'error',
      'code': 'internal_error',
      'message': '转换失败，请检查主题格式或重试。',
    });
  }
}
