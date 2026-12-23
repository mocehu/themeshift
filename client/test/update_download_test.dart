import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:themeshift_client/core/file_gateway.dart';
import 'package:themeshift_client/core/models.dart';
import 'package:themeshift_client/core/theme_shift_controller.dart';
import 'package:themeshift_client/core/update_check.dart';
import 'package:themeshift_client/core/update_download.dart';

import 'test_support.dart';

const _manifestUrl = 'https://updates.test/android.json';
const _mirrorUrl = 'https://mirror.test/ThemeShift-Android-1.7.0.apk';

ThemeShiftController _controller(
  FakeDeviceFileGateway gateway,
  FakeStrategyFetcher fetcher,
  FakeUpdateDownloader downloader,
) => ThemeShiftController(
  runner: DirectConversionRunner(loadMapping()),
  gateway: gateway,
  mapping: loadMapping(),
  mappingJson: loadMappingJson(),
  autoSyncStrategy: false,
  updateChecker: UpdateChecker(
    fetcher: fetcher,
    manifestUrls: const [_manifestUrl],
    appVersion: ServiceCatalog.builtIn.version,
  ),
  updateDownloader: downloader,
);

Future<void> _waitFor(bool Function() condition) async {
  for (var attempt = 0; attempt < 80; attempt++) {
    if (condition()) return;
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  fail('condition was not met in time');
}

void main() {
  test(
    'controller downloads, verifies and hands the update to the installer',
    () async {
      final temp = createTempDirectory('themeshift-download-');
      addTearDown(() => temp.deleteSync(recursive: true));
      final gateway = FakeDeviceFileGateway(
        dataDir: Directory(p.join(temp.path, 'data')),
      );
      final fetcher = FakeStrategyFetcher()
        ..putText(
          _manifestUrl,
          updateManifestJson(
            version: '1.7.0',
            versionCode: 8,
            mirrorUrls: const [_mirrorUrl],
          ),
        );
      final downloader = FakeUpdateDownloader()..hold = Completer<void>();
      final controller = _controller(gateway, fetcher, downloader);
      addTearDown(controller.dispose);
      await controller.bootstrap();
      await controller.checkForUpdate();
      expect(controller.availableUpdate?.downloadUrls, hasLength(2));
      expect(controller.updateDownloaded, isFalse);

      final pending = controller.downloadUpdate();
      await _waitFor(() => controller.updateDownloadProgress == 0.5);
      expect(controller.downloadingUpdate, isTrue);
      expect(controller.updateDownloaded, isFalse);
      expect(downloader.downloadCount, 1);
      expect(downloader.releases.single.version, '1.7.0');
      expect(await controller.installDownloadedUpdate(), isFalse);
      expect(gateway.installedPaths, isEmpty);

      gateway.installOutcome = ApkInstallOutcome.permissionRequired;
      downloader.hold!.complete();
      expect(await pending, isTrue);
      expect(controller.downloadingUpdate, isFalse);
      expect(controller.updateDownloadProgress, isNull);
      expect(controller.updateDownloaded, isTrue);
      expect(controller.updateMessage, '安装包下载并校验完成，可以安装更新。');
      expect(controller.updateMessageIsError, isFalse);

      expect(await controller.installDownloadedUpdate(), isFalse);
      expect(controller.updateMessageIsError, isTrue);
      expect(controller.updateMessage, contains('允许 ThemeShift 安装未知应用'));
      expect(gateway.installedPaths, hasLength(1));
      expect(File(gateway.installedPaths.single).existsSync(), isTrue);

      gateway.installOutcome = ApkInstallOutcome.started;
      expect(await controller.installDownloadedUpdate(), isTrue);
      expect(controller.updateMessage, '已打开系统安装程序，请按提示完成安装。');
      expect(controller.updateMessageIsError, isFalse);

      await controller.checkForUpdate();
      expect(controller.updateDownloaded, isFalse);
      expect(controller.updateDownloadProgress, isNull);
    },
  );

  test(
    'controller reports download failures and keeps the update offered',
    () async {
      final temp = createTempDirectory('themeshift-download-fail-');
      addTearDown(() => temp.deleteSync(recursive: true));
      final gateway = FakeDeviceFileGateway(
        dataDir: Directory(p.join(temp.path, 'data')),
      );
      final fetcher = FakeStrategyFetcher()
        ..putText(
          _manifestUrl,
          updateManifestJson(
            version: '1.7.0',
            versionCode: 8,
            mirrorUrls: const [_mirrorUrl],
          ),
        );
      final downloader = FakeUpdateDownloader()
        ..error = const UpdateDownloadException(
          '所有下载线路均失败，请检查网络后重试，或在浏览器中打开下载页。',
        );
      final controller = _controller(gateway, fetcher, downloader);
      addTearDown(controller.dispose);
      await controller.bootstrap();
      await controller.checkForUpdate();

      expect(await controller.downloadUpdate(), isFalse);
      expect(controller.downloadingUpdate, isFalse);
      expect(controller.updateDownloaded, isFalse);
      expect(controller.updateMessageIsError, isTrue);
      expect(controller.updateMessage, contains('所有下载线路均失败'));
      expect(controller.availableUpdate?.version, '1.7.0');
      expect(await controller.installDownloadedUpdate(), isFalse);
      expect(gateway.installedPaths, isEmpty);
    },
  );

  test(
    'HTTP downloader rejects corrupted mirrors, verifies bytes and reuses cache',
    () async {
      final temp = createTempDirectory('themeshift-http-download-');
      addTearDown(() => temp.deleteSync(recursive: true));
      final bytes = Uint8List.fromList(
        List<int>.generate(256 * 1024, (index) => (index * 31 + 7) & 0xff),
      );
      final corrupted = Uint8List.fromList(bytes);
      corrupted[corrupted.length - 1] ^= 0xff;
      final requested = <String>[];
      final serverContext = SecurityContext()
        ..useCertificateChain('test/fixtures/update-tls/cert.pem')
        ..usePrivateKey('test/fixtures/update-tls/key.pem');
      final badServer = await HttpServer.bindSecure(
        InternetAddress.loopbackIPv4,
        0,
        serverContext,
      );
      final goodServer = await HttpServer.bindSecure(
        InternetAddress.loopbackIPv4,
        0,
        serverContext,
      );
      addTearDown(() async {
        await badServer.close(force: true);
        await goodServer.close(force: true);
      });
      void serve(HttpServer server, String label, List<int> body) {
        server.listen((request) async {
          requested.add('$label${request.uri.path}');
          request.response.statusCode = HttpStatus.ok;
          request.response.headers.contentLength = body.length;
          request.response.add(body);
          await request.response.close();
        });
      }

      serve(badServer, 'bad', corrupted);
      serve(goodServer, 'good', bytes);
      final release = AppRelease(
        version: '1.7.0',
        versionCode: 8,
        apkUrl: Uri.parse(
          'https://127.0.0.1:${badServer.port}/ThemeShift-Android-1.7.0.apk',
        ),
        mirrors: [
          Uri.parse(
            'https://127.0.0.1:${goodServer.port}/ThemeShift-Android-1.7.0.apk',
          ),
        ],
        sha256: sha256.convert(bytes).toString(),
        size: bytes.length,
      );
      final clientContext = SecurityContext(withTrustedRoots: false)
        ..setTrustedCertificates('test/fixtures/update-tls/cert.pem');
      final progress = <UpdateDownloadProgress>[];
      final downloader = HttpUpdateDownloader(
        connectTimeout: const Duration(seconds: 5),
        readTimeout: const Duration(seconds: 5),
        createHttpClient: () => HttpClient(context: clientContext),
      );

      final path = await downloader.download(
        release,
        directory: temp,
        onProgress: progress.add,
      );

      expect(requested, [
        'bad/ThemeShift-Android-1.7.0.apk',
        'good/ThemeShift-Android-1.7.0.apk',
      ]);
      expect(await File(path).readAsBytes(), bytes);
      expect(progress.any((item) => item.sourceIndex == 0), isTrue);
      expect(progress.last.sourceIndex, 1);
      expect(progress.last.fraction, 1);
      expect(temp.listSync().map((entity) => p.basename(entity.path)), [
        'ThemeShift-Android-1.7.0.apk',
      ]);

      final reused = await downloader.download(
        release,
        directory: temp,
        onProgress: (_) {},
      );
      expect(reused, path);
      expect(requested, hasLength(2));
    },
  );
}
