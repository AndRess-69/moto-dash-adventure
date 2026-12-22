import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../config/update_config.dart';
import '../data/android_update_bridge.dart';
import '../data/github_release_manifest_source.dart';
import '../data/update_http_client.dart';
import '../services/update_download_service.dart';
import 'update_controller.dart';
import 'update_state.dart';

final updateConfigProvider = Provider<UpdateConfig>((ref) {
  return UpdateConfig.fromEnvironment();
});

final updateHttpClientProvider = Provider<UpdateHttpClient>((ref) {
  return const DartIoUpdateHttpClient();
});

final updateInstallerProvider = Provider<UpdateInstaller>((ref) {
  return AndroidUpdateBridge();
});

final updateManifestSourceProvider = Provider<ManifestSource>((ref) {
  return GitHubReleaseManifestSource(
    config: ref.watch(updateConfigProvider),
    client: ref.watch(updateHttpClientProvider),
  );
});

final updateDownloadServiceProvider = Provider<UpdateDownloadService>((ref) {
  return UpdateDownloadService(ref.watch(updateHttpClientProvider));
});

final updateDirectoryProvider = FutureProvider<Directory>((ref) async {
  final base = await getTemporaryDirectory();
  final updates = Directory('${base.path}${Platform.pathSeparator}updates');
  if (!updates.existsSync()) {
    updates.createSync(recursive: true);
  }
  return updates;
});

final updateControllerProvider =
    StateNotifierProvider<UpdateController, UpdateState>((ref) {
      final config = ref.watch(updateConfigProvider);
      final controller = UpdateController(
        config: config,
        source: ref.watch(updateManifestSourceProvider),
        installer: ref.watch(updateInstallerProvider),
        downloader: ref.watch(updateDownloadServiceProvider),
        getDirectory: () => ref.read(updateDirectoryProvider.future),
      );
      unawaited(controller.initialize());
      ref.onDispose(controller.dismiss);
      return controller;
    });
