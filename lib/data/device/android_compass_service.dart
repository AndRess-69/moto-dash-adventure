import 'package:flutter/services.dart';

import '../../domain/models/compass_reading.dart';
import '../../services/interfaces/compass_service.dart';

class AndroidCompassService implements CompassService {
  AndroidCompassService()
    : _readings = const EventChannel(
        'moto_dash_adventure/compass_events',
      ).receiveBroadcastStream().map(_decode);

  final Stream<CompassReading> _readings;

  @override
  Stream<CompassReading> get readings => _readings;

  static CompassReading _decode(dynamic event) {
    if (event is! Map) return const CompassReading.unavailable();
    final rawHeading = event['headingDeg'];
    if (rawHeading is! num || !rawHeading.isFinite) {
      return const CompassReading.unavailable();
    }
    final heading = rawHeading.toDouble() % 360;
    final accuracy = event['accuracy'];
    final accuracyLevel = accuracy is num ? accuracy.toInt() : 0;
    return CompassReading(
      headingDeg: heading.isNegative ? heading + 360 : heading,
      source: HeadingSource.sensor,
      accuracyDeg: switch (accuracyLevel) {
        >= 3 => 5,
        2 => 12,
        1 => 30,
        _ => null,
      },
      isReliable: accuracyLevel >= 2,
      updatedAt: DateTime.now(),
    );
  }
}
