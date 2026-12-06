import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Puente ligero hacia utilidades nativas de Android (mantener pantalla
/// encendida y leer nivel real de batería).
class AndroidDeviceBridge {
  static const _channel = MethodChannel('moto_dash_adventure/device');

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<void> setKeepScreenOn(bool enabled) async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('setKeepScreenOn', {
        'enabled': enabled,
      });
    } on MissingPluginException {
      // Ignorar en pruebas unitarias o plataformas sin canal nativo.
    } on PlatformException {
      // Ignorar errores no fatales de ventana.
    }
  }

  static Future<int?> getBatteryLevel() async {
    if (!_isAndroid) return null;
    try {
      final level = await _channel.invokeMethod<int>('getBatteryLevel');
      if (level == null || level < 0 || level > 100) return null;
      return level;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static Future<void> openExternalUrl(String url) async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('openExternalUrl', {'url': url});
    } on MissingPluginException {
      // El enlace sigue visible como atribución aunque el host no tenga canal.
    } on PlatformException {
      // No interrumpir la navegación si no hay aplicación para abrir el enlace.
    }
  }

  static Future<void> openLocationSettings() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('openLocationSettings');
    } on MissingPluginException {
      // Ignorar en pruebas.
    } on PlatformException {
      // Ignorar.
    }
  }
}
