import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart' hide ServiceStatus;

import '../../domain/models/gps_position.dart';
import '../../domain/models/service_state.dart';
import '../../services/interfaces/gps_service.dart';

/// Adaptador real de GPS basado en `geolocator`.
///
/// Funciona en Android, Web y plataformas soportadas. Maneja verificación y
/// solicitud de permisos antes de abrir el stream de posiciones.
class GeolocatorGpsService implements GpsService {
  GeolocatorGpsService();

  final _controller = StreamController<GpsPosition>.broadcast();
  StreamSubscription<Position>? _subscription;
  bool _disposed = false;

  @override
  Stream<GpsPosition> get positionStream => _controller.stream;

  @override
  Future<ServiceState<GpsPosition>> start() async {
    if (_disposed) {
      return const ServiceState(
        status: ServiceStatus.unavailable,
        message: 'Servicio GPS finalizado',
      );
    }
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return const ServiceState(
          status: ServiceStatus.unavailable,
          message: 'Activa la ubicación (GPS) del teléfono',
        );
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        return const ServiceState(
          status: ServiceStatus.unavailable,
          message: 'Permiso de ubicación denegado',
        );
      }
      if (permission == LocationPermission.deniedForever) {
        return const ServiceState(
          status: ServiceStatus.unavailable,
          message: 'Habilita el permiso de ubicación en Ajustes',
        );
      }

      await _subscription?.cancel();
      final settings = _buildLocationSettings();
      _subscription = Geolocator.getPositionStream(locationSettings: settings)
          .listen(
            (position) {
              if (!_disposed && !_controller.isClosed) {
                _controller.add(_toDomain(position));
              }
            },
            onError: (Object error) {
              _controller.addError(error);
            },
          );

      // No se emite `getLastKnownPosition`: puede ser una lectura antigua y la
      // seguridad depende de una posición recién recibida por el stream.
      return const ServiceState(
        status: ServiceStatus.ready,
        message: 'GPS activo · buscando señal',
      );
    } catch (error) {
      return ServiceState(
        status: ServiceStatus.error,
        message: 'Error GPS: $error',
      );
    }
  }

  LocationSettings _buildLocationSettings() {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 0,
        intervalDuration: const Duration(milliseconds: 500),
      );
    }
    return const LocationSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 0,
    );
  }

  GpsPosition _toDomain(Position position) {
    final rawSpeed = position.speed;
    final speedMps = rawSpeed.isFinite && rawSpeed >= 0 ? rawSpeed : 0.0;
    final rawHeading = position.heading;
    final heading = rawHeading.isFinite && rawHeading >= 0 ? rawHeading : null;

    return GpsPosition(
      latitude: position.latitude,
      longitude: position.longitude,
      accuracy: position.accuracy.isFinite ? position.accuracy : 0.0,
      timestamp: position.timestamp,
      speedMps: speedMps,
      heading: heading,
    );
  }

  @override
  Future<void> stop() async {
    await _subscription?.cancel();
    _subscription = null;
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await stop();
    await _controller.close();
  }
}
