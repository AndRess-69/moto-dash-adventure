import '../models/installed_app_info.dart';
import '../models/update_manifest.dart';

enum UpdateStatus {
  idle,
  checking,
  available,
  downloading,
  verifying,
  ready,
  installing,
  error,
}

class UpdateState {
  const UpdateState({
    this.status = UpdateStatus.idle,
    this.installed,
    this.manifest,
    this.apkPath,
    this.progress = 0,
    this.error,
    this.message,
  });

  static const _sentinel = Object();

  final UpdateStatus status;
  final InstalledAppInfo? installed;
  final UpdateManifest? manifest;
  final String? apkPath;
  final double progress;
  final String? error;
  final String? message;

  UpdateState copyWith({
    UpdateStatus? status,
    Object? installed = _sentinel,
    Object? manifest = _sentinel,
    Object? apkPath = _sentinel,
    double? progress,
    Object? error = _sentinel,
    Object? message = _sentinel,
  }) {
    return UpdateState(
      status: status ?? this.status,
      installed: identical(installed, _sentinel)
          ? this.installed
          : installed as InstalledAppInfo?,
      manifest: identical(manifest, _sentinel)
          ? this.manifest
          : manifest as UpdateManifest?,
      apkPath: identical(apkPath, _sentinel)
          ? this.apkPath
          : apkPath as String?,
      progress: progress ?? this.progress,
      error: identical(error, _sentinel) ? this.error : error as String?,
      message: identical(message, _sentinel)
          ? this.message
          : message as String?,
    );
  }
}
