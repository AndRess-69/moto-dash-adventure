import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../services/interfaces/orientation_service.dart';
import 'android_device_bridge.dart';

/// Bloquea la app en modo horizontal inmersivo y mantiene la pantalla activa
/// mientras se conduce.
class FlutterOrientationService implements OrientationService {
  const FlutterOrientationService();

  @override
  Future<void> lockLandscape() async {
    if (kIsWeb) return;
    try {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      await AndroidDeviceBridge.setKeepScreenOn(true);
    } on MissingPluginException {
      // Ignorar en entorno de pruebas.
    }
  }

  @override
  Future<void> unlock() async {
    if (kIsWeb) return;
    try {
      await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      await AndroidDeviceBridge.setKeepScreenOn(false);
    } on MissingPluginException {
      // Ignorar en entorno de pruebas.
    }
  }
}
