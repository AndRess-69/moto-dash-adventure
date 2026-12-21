import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/policies/gps_policies.dart';
import '../../domain/models/compass_reading.dart';
import '../../domain/models/service_state.dart';
import 'dashboard_providers.dart';
import 'service_providers.dart';

final compassReadingProvider = StreamProvider<CompassReading>(
  (ref) => ref.watch(compassServiceProvider).readings,
);

class HeadingFilter {
  HeadingFilter({this.smoothing = 0.28});

  final double smoothing;
  double? _heading;
  HeadingSource _source = HeadingSource.none;

  CompassReading update({
    required CompassReading sensor,
    required CompassReading? gps,
    DateTime? now,
  }) {
    final moment = now ?? DateTime.now();
    final sensorAge = sensor.ageAt(moment);
    final sensorFresh =
        sensor.hasHeading &&
        sensor.isReliable &&
        sensorAge != null &&
        sensorAge <= const Duration(milliseconds: 2500);
    final gpsFresh = gps != null && gps.hasHeading;

    final target = gpsFresh ? gps : (sensorFresh ? sensor : null);
    if (target == null) {
      if (_heading == null) return const CompassReading.unavailable();
      return CompassReading(
        headingDeg: _heading,
        source: _source,
        isReliable: false,
      );
    }

    final targetHeading = target.headingDeg! % 360;
    final current = _heading;
    final sourceChanged = target.source != _source;
    _heading = current == null
        ? targetHeading
        : _smooth(current, targetHeading, sourceChanged ? 0.5 : smoothing);
    _source = target.source;

    return CompassReading(
      headingDeg: _heading,
      source: target.source,
      accuracyDeg: target.accuracyDeg,
      isReliable: target.isReliable,
      updatedAt: moment,
    );
  }

  double _smooth(double current, double target, double alpha) {
    final delta = ((target - current + 540) % 360) - 180;
    if (delta.abs() < 0.05) return target;
    return (current + delta * alpha + 360) % 360;
  }
}

final headingFilterProvider = Provider<HeadingFilter>((ref) => HeadingFilter());

final headingReadingProvider = Provider<CompassReading>((ref) {
  final sensor =
      ref.watch(compassReadingProvider).asData?.value ??
      const CompassReading.unavailable();
  final snapshot = ref.watch(liveGpsSnapshotProvider).asData?.value;
  final gpsHeading = snapshot?.headingDeg;
  final speedKmh = snapshot?.telemetry.speed.kmh ?? 0;
  final gpsValid =
      snapshot?.status == ServiceStatus.ready &&
      gpsHeading != null &&
      gpsHeading.isFinite &&
      speedKmh >= 5 &&
      GpsPolicies.isFresh(snapshot?.lastPositionAge);

  final gps = gpsValid
      ? CompassReading(
          headingDeg: gpsHeading % 360,
          source: HeadingSource.gps,
          accuracyDeg: null,
          isReliable: true,
          updatedAt: DateTime.now(),
        )
      : null;

  return ref.watch(headingFilterProvider).update(sensor: sensor, gps: gps);
});
