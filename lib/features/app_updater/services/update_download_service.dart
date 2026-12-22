import 'dart:io';

import 'package:crypto/crypto.dart';

import '../data/update_http_client.dart';
import '../models/update_failure.dart';
import '../models/update_manifest.dart';

class UpdateDownloadService {
  const UpdateDownloadService(this.client);

  final UpdateHttpClient client;

  Future<String> downloadAndVerify({
    required UpdateManifest manifest,
    required Directory directory,
    required Duration timeout,
    void Function(int received, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final file = File(
      '${directory.path}${Platform.pathSeparator}moto-dash-update-${manifest.versionCode}.apk',
    );
    await client.download(
      Uri.parse(manifest.apkUrl),
      file.path,
      timeout: timeout,
      maxBytes: manifest.fileSizeBytes,
      onProgress: onProgress,
      isCancelled: isCancelled,
    );
    if (isCancelled?.call() ?? false) {
      throw const UpdateCanceled();
    }
    final length = await file.length();
    if (length != manifest.fileSizeBytes) {
      throw const UpdateFailure(
        'size',
        'El tamaño del APK descargado no coincide.',
      );
    }
    final actual = (await sha256.bind(file.openRead()).single)
        .toString()
        .toLowerCase();
    if (actual != manifest.sha256) {
      throw const UpdateFailure('sha256', 'El SHA-256 del APK no coincide.');
    }
    return file.path;
  }
}
