import 'package:flutter/foundation.dart';

import '../../../domain/models/trip_session.dart';
import 'data_provenance.dart';

@immutable
class RideContext {
  const RideContext({
    required this.speedKmh,
    required this.speedProvenance,
    required this.gpsConnected,
    required this.gpsAccuracyM,
    required this.hasTrip,
    required this.tripStatus,
    required this.tripDistanceKm,
    required this.tripAverageKmh,
    required this.tripMaxKmh,
    required this.tripElapsed,
    required this.capturedAt,
    this.latitude,
    this.longitude,
  });

  final double? speedKmh;
  final DataProvenance speedProvenance;
  final bool gpsConnected;
  final double? gpsAccuracyM;
  final bool hasTrip;
  final TripSessionStatus tripStatus;
  final double? tripDistanceKm;
  final double? tripAverageKmh;
  final double? tripMaxKmh;
  final Duration? tripElapsed;
  final DateTime capturedAt;
  final double? latitude;
  final double? longitude;

  bool get hasUsableSpeed =>
      speedKmh != null && speedProvenance == DataProvenance.real;

  bool get hasValidCoordinates =>
      latitude != null &&
      longitude != null &&
      latitude!.isFinite &&
      longitude!.isFinite &&
      latitude! >= -90 &&
      latitude! <= 90 &&
      longitude! >= -180 &&
      longitude! <= 180;
}
