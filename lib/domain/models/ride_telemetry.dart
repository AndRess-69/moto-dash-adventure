import 'engine_rpm.dart';
import 'tachometer_zone.dart';
import 'vehicle_speed.dart';

/// Telemetría calculada a partir de la ubicación GPS del dispositivo. RPM es estimada, no medida por ECU.
class RideTelemetry {
  const RideTelemetry({
    required this.speed,
    required this.rpm,
    required this.zone,
    required this.distanceKm,
    required this.averageKmh,
    required this.maxKmh,
    required this.elapsed,
  });

  final VehicleSpeed speed;
  final EngineRpm rpm;
  final TachometerZone zone;
  final double distanceKm;
  final double averageKmh;
  final double maxKmh;
  final Duration elapsed;
}
