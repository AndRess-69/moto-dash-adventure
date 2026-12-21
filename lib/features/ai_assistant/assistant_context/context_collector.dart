import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/models/trip_session.dart';
import '../../../presentation/providers/dash_v2_providers.dart';
import '../../../presentation/providers/dashboard_providers.dart';
import '../../../presentation/providers/trip_providers.dart';
import '../../dash_v2/models/dash_data.dart';
import 'data_provenance.dart';
import 'ride_context.dart';

class RideContextCollector {
  const RideContextCollector();

  RideContext collect(Ref ref) {
    final data = ref.watch(dashDataProvider);
    final gpsConnected = ref.watch(gpsConnectedProvider);
    final trip = ref.watch(manualTripProvider);
    final snapshot = ref.watch(liveGpsSnapshotProvider).asData?.value;

    return build(
      data: data,
      gpsConnected: gpsConnected,
      trip: trip,
      hasPositionSample: snapshot?.currentLatLng != null,
      latitude: snapshot?.currentLatLng?.latitude,
      longitude: snapshot?.currentLatLng?.longitude,
      now: data.time,
    );
  }

  RideContext build({
    required DashData data,
    required bool gpsConnected,
    required TripSession trip,
    required bool hasPositionSample,
    required DateTime now,
    double? latitude,
    double? longitude,
  }) {
    final hasTrip = trip.status != TripSessionStatus.idle;
    final provenance = _speedProvenance(
      gpsConnected: gpsConnected,
      hasPositionSample: hasPositionSample,
      speedKmh: data.speedKmh,
    );

    return RideContext(
      speedKmh: provenance == DataProvenance.real ? data.speedKmh : null,
      speedProvenance: provenance,
      gpsConnected: gpsConnected,
      gpsAccuracyM: data.gpsAccuracyM,
      hasTrip: hasTrip,
      tripStatus: trip.status,
      tripDistanceKm: hasTrip ? trip.distanceKm : null,
      tripAverageKmh: hasTrip ? trip.averageKmhAt(now) : null,
      tripMaxKmh: hasTrip ? trip.maxSpeedKmh : null,
      tripElapsed: hasTrip ? trip.elapsedAt(now) : null,
      capturedAt: now,
      latitude: latitude,
      longitude: longitude,
    );
  }

  DataProvenance _speedProvenance({
    required bool gpsConnected,
    required bool hasPositionSample,
    required double speedKmh,
  }) {
    if (gpsConnected && speedKmh.isFinite && speedKmh >= 0) {
      return DataProvenance.real;
    }
    if (!gpsConnected && hasPositionSample) return DataProvenance.stale;
    return DataProvenance.unavailable;
  }
}
