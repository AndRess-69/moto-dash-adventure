import 'package:flutter/services.dart';

import '../models/apk_inspection.dart';
import '../models/installed_app_info.dart';
import '../models/update_failure.dart';

abstract class UpdateInstaller {
  const UpdateInstaller();

  Future<InstalledAppInfo> getInstalledInfo();
  Future<ApkInspection> inspectApk(String path);
  Future<bool> canInstallUnknownApps();
  Future<void> openInstallSettings();
  Future<bool> installApk(String path);
}

class AndroidUpdateBridge extends UpdateInstaller {
  AndroidUpdateBridge({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('moto_dash_adventure/updater');

  final MethodChannel _channel;

  @override
  Future<InstalledAppInfo> getInstalledInfo() async {
    final result = await _invoke<Object?>('getInstalledInfo');
    return InstalledAppInfo.fromMap(result);
  }

  @override
  Future<ApkInspection> inspectApk(String path) async {
    final result = await _invoke<Object?>('inspectApk', {'path': path});
    return ApkInspection.fromMap(result);
  }

  @override
  Future<bool> canInstallUnknownApps() async {
    return (await _invoke<bool>('canInstallUnknownApps')) == true;
  }

  @override
  Future<void> openInstallSettings() async {
    await _invoke<void>('openInstallSettings');
  }

  @override
  Future<bool> installApk(String path) async {
    return (await _invoke<bool>('installApk', {'path': path})) == true;
  }

  Future<T?> _invoke<T>(String method, [Object? arguments]) async {
    try {
      final result = await _channel.invokeMethod<T>(method, arguments);
      return result;
    } on MissingPluginException {
      throw const UpdateFailure(
        'platform',
        'El actualizador no está disponible en esta plataforma.',
      );
    } on PlatformException catch (error) {
      throw UpdateFailure(
        error.code.isEmpty ? 'platform' : error.code,
        error.message ?? 'No se pudo completar la acción de actualización.',
      );
    }
  }
}
