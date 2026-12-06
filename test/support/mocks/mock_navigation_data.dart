import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import 'package:moto_dash_adventure/domain/models/navigation_guide.dart';

/// MOCK: ruta de demostración en Pereira, Colombia.
/// No proviene de un motor de navegación ni de GPS real.
abstract final class MockNavigationData {
  static const pereiraCenter = LatLng(4.8184, -75.6920);
  static const destination = LatLng(4.8285, -75.6825);

  static const demoRoute = <LatLng>[
    LatLng(4.8090, -75.7010),
    LatLng(4.8120, -75.6985),
    LatLng(4.8150, -75.6960),
    LatLng(4.8175, -75.6935),
    LatLng(4.8205, -75.6905),
    LatLng(4.8230, -75.6880),
    LatLng(4.8260, -75.6850),
    LatLng(4.8285, -75.6825),
  ];

  static const guide = NavigationGuide(
    instruction: 'Gira a la derecha',
    roadName: 'Carrera 43A',
    distanceToManeuverM: 250,
    remainingKm: 12.4,
    maneuver: ManeuverType.right,
  );

  static LatLng positionAt(double progress) {
    final p = progress.clamp(0.0, 1.0);
    final total = _totalLength();
    if (total == 0) return demoRoute.first;

    var target = total * p;
    for (var i = 0; i < demoRoute.length - 1; i++) {
      final a = demoRoute[i];
      final b = demoRoute[i + 1];
      final segment = _segmentLength(a, b);
      if (target <= segment || i == demoRoute.length - 2) {
        final local = segment == 0 ? 0.0 : (target / segment).clamp(0.0, 1.0);
        return LatLng(
          a.latitude + (b.latitude - a.latitude) * local,
          a.longitude + (b.longitude - a.longitude) * local,
        );
      }
      target -= segment;
    }
    return demoRoute.last;
  }

  static double _totalLength() {
    var total = 0.0;
    for (var i = 0; i < demoRoute.length - 1; i++) {
      total += _segmentLength(demoRoute[i], demoRoute[i + 1]);
    }
    return total;
  }

  static double _segmentLength(LatLng a, LatLng b) {
    final midLat = (a.latitude + b.latitude) / 2 * math.pi / 180;
    final dx = (b.longitude - a.longitude) * math.cos(midLat);
    final dy = b.latitude - a.latitude;
    return math.sqrt(dx * dx + dy * dy);
  }
}
