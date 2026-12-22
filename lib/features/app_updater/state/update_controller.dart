import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/update_config.dart';
import '../data/android_update_bridge.dart';
import '../data/github_release_manifest_source.dart';
import '../models/update_failure.dart';
import '../services/update_check_service.dart';
import '../services/update_download_service.dart';
import 'update_state.dart';

class UpdateController extends StateNotifier<UpdateState> {
  UpdateController({
    required this.config,
    required this.source,
    required this.installer,
    required this.downloader,
    required this.getDirectory,
  }) : super(const UpdateState());

  final UpdateConfig config;
  final ManifestSource source;
  final UpdateInstaller installer;
  final UpdateDownloadService downloader;
  final Future<Directory> Function() getDirectory;
  final UpdateCheckService checker = const UpdateCheckService();

  bool _cancelled = false;

  Future<void> initialize() async {
    try {
      final installed = await installer.getInstalledInfo();
      if (!mounted) return;
      state = state.copyWith(installed: installed);
    } catch (error) {
      _fail(error);
    }
  }

  Future<void> check() async {
    if (!config.enabled) {
      state = state.copyWith(
        status: UpdateStatus.idle,
        manifest: null,
        apkPath: null,
        error: null,
        progress: 0,
        message: 'Actualizaciones no configuradas en esta compilación.',
      );
      return;
    }
    state = state.copyWith(
      status: UpdateStatus.checking,
      manifest: null,
      apkPath: null,
      error: null,
      progress: 0,
      message: 'Buscando actualizaciones…',
    );
    try {
      final manifest = await source.load();
      final installed = state.installed ?? await installer.getInstalledInfo();
      if (!mounted) return;
      state = state.copyWith(installed: installed);
      checker.validateCandidate(installed, manifest);
      state = state.copyWith(
        status: UpdateStatus.available,
        manifest: manifest,
        message: 'Versión ${manifest.version} disponible.',
      );
    } catch (error) {
      _fail(error);
    }
  }

  Future<void> download() async {
    final manifest = state.manifest;
    if (manifest == null) {
      state = state.copyWith(
        status: UpdateStatus.error,
        error: 'Primero busca una actualización.',
      );
      return;
    }
    final installed = state.installed;
    if (installed == null) {
      state = state.copyWith(
        status: UpdateStatus.error,
        error: 'No se pudo leer la versión instalada.',
      );
      return;
    }
    _cancelled = false;
    state = state.copyWith(
      status: UpdateStatus.downloading,
      apkPath: null,
      error: null,
      progress: 0,
      message: 'Descargando actualización…',
    );
    try {
      final directory = await getDirectory();
      final path = await downloader.downloadAndVerify(
        manifest: manifest,
        directory: directory,
        timeout: config.timeout,
        onProgress: (received, total) {
          if (!mounted || total <= 0) return;
          state = state.copyWith(
            progress: (received / total).clamp(0.0, 1.0).toDouble(),
          );
        },
        isCancelled: () => _cancelled,
      );
      if (_cancelled) throw const UpdateCanceled();
      if (!mounted) return;
      state = state.copyWith(
        status: UpdateStatus.verifying,
        apkPath: path,
        progress: 1,
        message: 'Verificando paquete y firma…',
      );
      final apk = await installer.inspectApk(path);
      checker.validateDownloaded(installed, manifest, apk);
      if (!mounted) return;
      state = state.copyWith(
        status: UpdateStatus.ready,
        message: 'Actualización verificada. Lista para instalar.',
      );
    } on UpdateCanceled {
      if (!mounted) return;
      state = state.copyWith(
        status: UpdateStatus.idle,
        apkPath: null,
        progress: 0,
        error: null,
        message: 'Descarga cancelada.',
      );
    } catch (error) {
      _fail(error);
    }
  }

  Future<void> install() async {
    final path = state.apkPath;
    if (state.status != UpdateStatus.ready || path == null) {
      state = state.copyWith(
        status: UpdateStatus.error,
        error: 'La actualización todavía no está lista.',
      );
      return;
    }
    state = state.copyWith(
      status: UpdateStatus.installing,
      error: null,
      message: 'Preparando el instalador de Android…',
    );
    try {
      final allowed = await installer.canInstallUnknownApps();
      if (!allowed) {
        await installer.openInstallSettings();
        if (!mounted) return;
        state = state.copyWith(
          status: UpdateStatus.ready,
          error: null,
          message:
              'Habilita "instalar apps desconocidas" y vuelve a pulsar INSTALAR.',
        );
        return;
      }
      final started = await installer.installApk(path);
      if (!started) {
        throw const UpdateFailure(
          'installer',
          'El instalador de Android no pudo abrirse.',
        );
      }
      if (!mounted) return;
      state = state.copyWith(
        status: UpdateStatus.ready,
        message: 'Confirma la instalación en el panel de Android.',
      );
    } catch (error) {
      _fail(error, clearApk: false);
    }
  }

  void cancel() {
    _cancelled = true;
    if (state.status == UpdateStatus.downloading ||
        state.status == UpdateStatus.verifying) {
      state = state.copyWith(
        status: UpdateStatus.idle,
        apkPath: null,
        progress: 0,
        error: null,
        message: 'Descarga cancelada.',
      );
    }
  }

  void dismiss() {
    state = state.copyWith(
      status: UpdateStatus.idle,
      manifest: null,
      apkPath: null,
      progress: 0,
      error: null,
      message: null,
    );
  }

  void _fail(Object error, {bool clearApk = true}) {
    if (!mounted) return;
    state = state.copyWith(
      status: UpdateStatus.error,
      apkPath: clearApk ? null : state.apkPath,
      progress: 0,
      error: error is UpdateFailure ? error.message : 'Error inesperado.',
      message: null,
    );
  }
}
