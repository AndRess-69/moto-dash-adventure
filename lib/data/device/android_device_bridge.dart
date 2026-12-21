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

  static const _allowedExternalHosts = <String>{
    'openstreetmap.org',
    'openfreemap.org',
  };

  /// Solo permite enlaces HTTPS de atribución de mapas. Evita abrir esquemas
  /// arbitrarios o dominios no previstos desde la interfaz.
  static bool isAllowedExternalUrl(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null ||
        uri.scheme.toLowerCase() != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return false;
    }
    final host = uri.host.toLowerCase();
    return _allowedExternalHosts.any(
      (allowed) => host == allowed || host.endsWith('.$allowed'),
    );
  }

  static Future<bool> openExternalUrl(String url) async {
    if (!_isAndroid || !isAllowedExternalUrl(url)) return false;
    try {
      return await _channel.invokeMethod<bool>('openExternalUrl', {
            'url': url,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> openWazeNavigation(
    double latitude,
    double longitude,
  ) async {
    if (!_isAndroid ||
        !latitude.isFinite ||
        !longitude.isFinite ||
        latitude.abs() > 90 ||
        longitude.abs() > 180) {
      return false;
    }
    try {
      return await _channel.invokeMethod<bool>('openWazeNavigation', {
            'latitude': latitude,
            'longitude': longitude,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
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
