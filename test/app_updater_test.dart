import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moto_dash_adventure/features/app_updater/app_updater.dart';

const _packageName = 'com.example.moto_dash_adventure';
final _bytes = utf8.encode('apk-de-prueba');
final _sha = sha256.convert(_bytes).toString();
final _signature = 'ab' * 32;
final _allowedHosts = {'releases.example.test'};

class _FakeHttpClient extends UpdateHttpClient {
  _FakeHttpClient({this.downloadError, this.interrupt = false});

  final Object? downloadError;
  final bool interrupt;
  int downloadCalls = 0;
  int? lastMaxBytes;

  @override
  Future<Map<String, dynamic>> getJson(
    Uri uri, {
    Duration timeout = const Duration(seconds: 20),
  }) async {
    throw const UpdateFailure('network', 'Sin conexión a la red.');
  }

  @override
  Future<void> download(
    Uri uri,
    String destinationPath, {
    Duration timeout = const Duration(seconds: 20),
    int? maxBytes,
    void Function(int received, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    downloadCalls++;
    lastMaxBytes = maxBytes;
    if (isCancelled?.call() ?? false) throw const UpdateCanceled();
    if (downloadError != null) throw downloadError!;
    if (interrupt) {
      throw const UpdateFailure('network', 'Descarga interrumpida.');
    }
    final sink = File(destinationPath).openWrite(mode: FileMode.write);
    sink.add(_bytes);
    await sink.flush();
    await sink.close();
    onProgress?.call(_bytes.length, _bytes.length);
  }
}

class _FakeReleaseHttpClient extends UpdateHttpClient {
  _FakeReleaseHttpClient({required this.release, required this.manifest});

  final Map<String, dynamic> release;
  final Map<String, dynamic> manifest;
  final List<Uri> requestedUris = <Uri>[];

  @override
  Future<Map<String, dynamic>> getJson(
    Uri uri, {
    Duration timeout = const Duration(seconds: 20),
  }) async {
    requestedUris.add(uri);
    if (uri.path.endsWith('/releases/latest')) return release;
    if (uri.path.endsWith('/update_manifest.json')) return manifest;
    throw UpdateFailure('network', 'URL inesperada: $uri');
  }

  @override
  Future<void> download(
    Uri uri,
    String destinationPath, {
    Duration timeout = const Duration(seconds: 20),
    int? maxBytes,
    void Function(int received, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    throw UnimplementedError();
  }
}

class _FakeManifestSource extends ManifestSource {
  _FakeManifestSource({this.manifest, this.error});

  final UpdateManifest? manifest;
  final Object? error;

  @override
  Future<UpdateManifest> load() async {
    if (error != null) throw error!;
    return manifest!;
  }
}

class _FakeInstaller extends UpdateInstaller {
  _FakeInstaller({
    InstalledAppInfo? installed,
    ApkInspection? apk,
    this.inspectionError,
    this.canInstall = true,
    this.installResult = true,
  }) : installed = installed ?? _installed(),
       apk = apk ?? _apk();

  final InstalledAppInfo installed;
  final ApkInspection apk;
  final Object? inspectionError;
  final bool canInstall;
  final bool installResult;
  int settingsCalls = 0;
  int installCalls = 0;

  @override
  Future<InstalledAppInfo> getInstalledInfo() async => installed;

  @override
  Future<ApkInspection> inspectApk(String path) async {
    if (inspectionError != null) throw inspectionError!;
    return apk;
  }

  @override
  Future<bool> canInstallUnknownApps() async => canInstall;

  @override
  Future<void> openInstallSettings() async {
    settingsCalls++;
  }

  @override
  Future<bool> installApk(String path) async {
    installCalls++;
    return installResult;
  }
}

UpdateConfig _config() => UpdateConfig(
  enabled: true,
  owner: 'owner',
  repo: 'repo',
  channel: 'stable',
  allowedHosts: _allowedHosts,
  timeout: Duration.zero,
);

UpdateManifest _manifest({
  int versionCode = 4,
  String version = '0.4.0',
  String? sha256,
  String packageName = _packageName,
  int fileSizeBytes = -1,
}) {
  return UpdateManifest(
    version: version,
    versionCode: versionCode,
    packageName: packageName,
    apkUrl: 'https://releases.example.test/app-release.apk',
    sha256: sha256 ?? _sha,
    releaseNotes: 'Correcciones de estabilidad',
    fileSizeBytes: fileSizeBytes < 0 ? _bytes.length : fileSizeBytes,
    minSupportedVersionCode: 1,
  );
}

InstalledAppInfo _installed({int versionCode = 3, String? signature}) {
  return InstalledAppInfo(
    packageName: _packageName,
    versionName: '0.3.0',
    versionCode: versionCode,
    signatureSha256: [signature ?? _signature],
  );
}

ApkInspection _apk({
  int versionCode = 4,
  String packageName = _packageName,
  String? signature,
}) {
  return ApkInspection(
    packageName: packageName,
    versionName: '0.4.0',
    versionCode: versionCode,
    signatureSha256: [signature ?? _signature],
  );
}

UpdateController _controller({
  required Directory directory,
  ManifestSource? source,
  UpdateInstaller? installer,
  UpdateHttpClient? client,
  UpdateConfig? config,
}) {
  return UpdateController(
    config: config ?? _config(),
    source: source ?? _FakeManifestSource(manifest: _manifest()),
    installer: installer ?? _FakeInstaller(),
    downloader: UpdateDownloadService(client ?? _FakeHttpClient()),
    getDirectory: () async => directory,
  );
}

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('moto_ota_test_');
  });

  tearDown(() async {
    if (directory.existsSync()) {
      await directory.delete(recursive: true);
    }
  });

  group('manifiesto', () {
    test('rechaza URLs fuera de la allowlist, HTTP y SHA inválido', () {
      final base = <String, dynamic>{
        'version': '0.4.0',
        'versionCode': 4,
        'packageName': _packageName,
        'apkUrl': 'https://releases.example.test/app.apk',
        'sha256': _sha,
        'releaseNotes': 'Notas',
        'fileSizeBytes': _bytes.length,
        'minSupportedVersionCode': 1,
      };
      expect(
        () => UpdateManifest.fromJson({
          ...base,
          'apkUrl': 'https://evil.example/app.apk',
        }, allowedHosts: _allowedHosts),
        throwsA(isA<UpdateFailure>().having((e) => e.code, 'code', 'manifest')),
      );
      expect(
        () => UpdateManifest.fromJson({
          ...base,
          'apkUrl': 'http://releases.example.test/app.apk',
        }, allowedHosts: _allowedHosts),
        throwsA(isA<UpdateFailure>().having((e) => e.code, 'code', 'manifest')),
      );
      expect(
        () => UpdateManifest.fromJson({
          ...base,
          'sha256': 'xyz',
        }, allowedHosts: _allowedHosts),
        throwsA(isA<UpdateFailure>().having((e) => e.code, 'code', 'manifest')),
      );
    });
  });

  group('servidor GitHub', () {
    test(
      'usa releases/latest y lee update_manifest.json del release',
      () async {
        const baseUrl =
            'https://github.com/owner/repo/releases/download/v0.4.0';
        final config = UpdateConfig(
          enabled: true,
          owner: 'owner',
          repo: 'repo',
          channel: 'stable',
          allowedHosts: const {'api.github.com', 'github.com'},
          timeout: Duration.zero,
        );
        final client = _FakeReleaseHttpClient(
          release: <String, dynamic>{
            'draft': false,
            'prerelease': false,
            'assets': <Map<String, dynamic>>[
              <String, dynamic>{
                'name': 'update_manifest.json',
                'browser_download_url': '$baseUrl/update_manifest.json',
              },
            ],
          },
          manifest: <String, dynamic>{
            'version': '0.4.0',
            'versionCode': 4,
            'packageName': _packageName,
            'apkUrl': '$baseUrl/app-release.apk',
            'sha256': _sha,
            'releaseNotes': 'Notas',
            'fileSizeBytes': _bytes.length,
            'minSupportedVersionCode': 1,
          },
        );

        expect(
          config.releasesApi.toString(),
          'https://api.github.com/repos/owner/repo/releases/latest',
        );
        final manifest = await GitHubReleaseManifestSource(
          config: config,
          client: client,
        ).load();

        expect(manifest.versionCode, 4);
        expect(
          client.requestedUris.first.toString(),
          config.releasesApi.toString(),
        );
        expect(
          client.requestedUris.last.toString(),
          '$baseUrl/update_manifest.json',
        );
      },
    );
  });

  group('cliente HTTP', () {
    test('mapea errores de acceso y límite de GitHub', () {
      expect(DartIoUpdateHttpClient.httpFailure(429).code, 'rate_limit');
      expect(DartIoUpdateHttpClient.httpFailure(403).code, 'rate_limit');
      expect(DartIoUpdateHttpClient.httpFailure(404).code, 'not_found');
      expect(DartIoUpdateHttpClient.httpFailure(500).code, 'network');
    });

    test('pasa el tamaño del manifiesto como límite de descarga', () async {
      final client = _FakeHttpClient();
      final controller = _controller(directory: directory, client: client);
      await controller.check();
      await controller.download();
      expect(client.lastMaxBytes, _bytes.length);
    });
  });

  group('comprobación', () {
    test('sin conexión produce error comprensible', () async {
      final controller = _controller(
        directory: directory,
        source: _FakeManifestSource(
          error: const UpdateFailure('network', 'Sin conexión a la red.'),
        ),
      );
      await controller.check();
      expect(controller.state.status, UpdateStatus.error);
      expect(controller.state.error, 'Sin conexión a la red.');
    });

    test('servidor no disponible produce error', () async {
      final controller = _controller(
        directory: directory,
        source: _FakeManifestSource(
          error: const UpdateFailure('network', 'Error HTTP 503.'),
        ),
      );
      await controller.check();
      expect(controller.state.status, UpdateStatus.error);
      expect(controller.state.error, 'Error HTTP 503.');
    });

    test('versión igual no ofrece actualización', () async {
      final controller = _controller(
        directory: directory,
        source: _FakeManifestSource(manifest: _manifest(versionCode: 3)),
      );
      await controller.check();
      expect(controller.state.status, UpdateStatus.error);
      expect(controller.state.error, contains('no es superior'));
    });

    test('versión inferior bloquea downgrade', () async {
      final controller = _controller(
        directory: directory,
        source: _FakeManifestSource(manifest: _manifest(versionCode: 2)),
      );
      await controller.check();
      expect(controller.state.status, UpdateStatus.error);
      expect(controller.state.error, contains('no es superior'));
    });

    test('versión superior queda disponible', () async {
      final controller = _controller(directory: directory);
      await controller.check();
      expect(controller.state.status, UpdateStatus.available);
      expect(controller.state.manifest?.version, '0.4.0');
    });
  });

  group('descarga y verificación', () {
    test('SHA incorrecto rechaza el APK', () async {
      final controller = _controller(
        directory: directory,
        source: _FakeManifestSource(manifest: _manifest(sha256: '00' * 32)),
      );
      await controller.check();
      await controller.download();
      expect(controller.state.status, UpdateStatus.error);
      expect(controller.state.error, contains('SHA-256'));
    });

    test('paquete incorrecto rechaza el APK', () async {
      final controller = _controller(
        directory: directory,
        installer: _FakeInstaller(apk: _apk(packageName: 'com.otra.app')),
      );
      await controller.check();
      await controller.download();
      expect(controller.state.status, UpdateStatus.error);
      expect(controller.state.error, contains('applicationId'));
    });

    test('firma incompatible rechaza el APK', () async {
      final controller = _controller(
        directory: directory,
        installer: _FakeInstaller(apk: _apk(signature: 'cd' * 32)),
      );
      await controller.check();
      await controller.download();
      expect(controller.state.status, UpdateStatus.error);
      expect(controller.state.error, contains('firma'));
    });

    test('descarga interrumpida se reporta', () async {
      final controller = _controller(
        directory: directory,
        client: _FakeHttpClient(interrupt: true),
      );
      await controller.check();
      await controller.download();
      expect(controller.state.status, UpdateStatus.error);
      expect(controller.state.error, 'Descarga interrumpida.');
    });

    test('APK inválido se reporta', () async {
      final controller = _controller(
        directory: directory,
        installer: _FakeInstaller(
          inspectionError: const UpdateFailure('apk_invalid', 'APK inválido.'),
        ),
      );
      await controller.check();
      await controller.download();
      expect(controller.state.status, UpdateStatus.error);
      expect(controller.state.error, 'APK inválido.');
    });

    test('error de red durante la descarga se reporta', () async {
      final controller = _controller(
        directory: directory,
        client: _FakeHttpClient(
          downloadError: const UpdateFailure('network', 'Fallo de red.'),
        ),
      );
      await controller.check();
      await controller.download();
      expect(controller.state.status, UpdateStatus.error);
      expect(controller.state.error, 'Fallo de red.');
    });

    test('cancelación limpia el estado', () async {
      final controller = _controller(directory: directory);
      await controller.check();
      final pending = controller.download();
      controller.cancel();
      await pending;
      expect(controller.state.status, UpdateStatus.idle);
      expect(controller.state.message, 'Descarga cancelada.');
      expect(controller.state.apkPath, isNull);
    });

    test('descarga verificada habilita instalación', () async {
      final installer = _FakeInstaller();
      final controller = _controller(
        directory: directory,
        installer: installer,
      );
      await controller.check();
      await controller.download();
      expect(controller.state.status, UpdateStatus.ready);
      expect(controller.state.progress, 1);
      await controller.install();
      expect(installer.installCalls, 1);
    });

    test('instalador rechazado reporta error', () async {
      final controller = _controller(
        directory: directory,
        installer: _FakeInstaller(installResult: false),
      );
      await controller.check();
      await controller.download();
      await controller.install();
      expect(controller.state.error, contains('instalador'));
    });

    test('sin permiso de instalación abre Ajustes y no instala', () async {
      final installer = _FakeInstaller(canInstall: false);
      final controller = _controller(
        directory: directory,
        installer: installer,
      );
      await controller.check();
      await controller.download();
      await controller.install();
      expect(installer.settingsCalls, 1);
      expect(installer.installCalls, 0);
      expect(controller.state.status, UpdateStatus.ready);
      expect(controller.state.apkPath, isNotNull);
      expect(controller.state.message, contains('instalar apps desconocidas'));
    });
  });

  testWidgets('la sección de ajustes muestra versión y acciones', (
    tester,
  ) async {
    final controller = _controller(directory: directory);
    await controller.check();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [updateControllerProvider.overrideWith((ref) => controller)],
        child: const MaterialApp(home: Scaffold(body: UpdateSettingsSection())),
      ),
    );
    await tester.pump();

    expect(find.text('Versión instalada'), findsOneWidget);
    expect(find.text('0.3.0 (3)'), findsOneWidget);
    expect(find.textContaining('Versión 0.4.0 disponible'), findsOneWidget);
    expect(find.byKey(const Key('update-check-button')), findsOneWidget);
    expect(find.byKey(const Key('update-download-button')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
