import 'dart:math' as math;

import 'package:moto_dash_adventure/domain/models/engine_rpm.dart';
import 'package:moto_dash_adventure/domain/models/ride_telemetry.dart';
import 'package:moto_dash_adventure/domain/models/tachometer_zone.dart';
import 'package:moto_dash_adventure/domain/models/vehicle_speed.dart';

/// MOCK: genera telemetría dinámica simulada para la interfaz.
/// No lee sensores, GPS, CAN bus ni Bluetooth reales.
class MockRideSimulator {
  MockRideSimulator({this.interval = const Duration(milliseconds: 250)});

  final Duration interval;

  Stream<RideTelemetry> createStream() async* {
    var elapsed = Duration.zero;
    var distanceKm = 0.0;
    var maxSpeed = 0.0;
    var speedSum = 0.0;
    var samples = 0;

    while (true) {
      final t = elapsed.inMilliseconds / 1000.0;
      final rawSpeed =
          58 + 34 * math.sin(t * 0.30) + 7 * math.sin(t * 1.4 + 1.0);
      final speedKmh = rawSpeed
          .clamp(0.0, TachometerZone.maxVisualKmh)
          .toDouble();

      final dtHours = interval.inMilliseconds / 1000.0 / 3600.0;
      distanceKm += speedKmh * dtHours;
      maxSpeed = math.max(maxSpeed, speedKmh);
      speedSum += speedKmh;
      samples++;

      final rpm = TachometerZone.virtualRpmForSpeed(speedKmh);

      yield RideTelemetry(
        speed: VehicleSpeed(value: speedKmh),
        rpm: EngineRpm(value: rpm, max: TachometerZone.maxVirtualRpm),
        zone: TachometerZone.forSpeed(speedKmh),
        distanceKm: distanceKm,
        averageKmh: speedSum / samples,
        maxKmh: maxSpeed,
        elapsed: elapsed,
      );

      await Future<void>.delayed(interval);
      elapsed += interval;
    }
  }
}
