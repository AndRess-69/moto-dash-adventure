import 'package:latlong2/latlong.dart';

import 'navigation_guide.dart';

/// Paso de una ruta calculada por OSRM.
///
/// [type], [modifier] y [exitNumber] conservan los datos originales del
/// proveedor para generar instrucciones y locuciones sin inventar salidas.
class RouteStep {
  const RouteStep({
    required this.maneuver,
    required this.instruction,
    required this.roadName,
    required this.location,
    required this.distanceMeters,
    this.type = 'turn',
    this.modifier = '',
    this.exitNumber,
    this.ref = '',
  });

  final ManeuverType maneuver;
  final String instruction;
  final String roadName;
  final LatLng location;
  final double distanceMeters;
  final String type;
  final String modifier;
  final int? exitNumber;
  final String ref;
}

/// Parada intermedia elegida durante la planificación.
class RouteWaypoint {
  const RouteWaypoint({required this.location, required this.label});

  final LatLng location;
  final String label;
}

class ActiveNavigationRoute {
  const ActiveNavigationRoute({
    required this.destination,
    required this.destinationLabel,
    required this.polyline,
    required this.steps,
    required this.totalDistanceKm,
    required this.estimatedDuration,
    this.destinationSubtitle = '',
    this.stops = const [],
  });

  final LatLng destination;
  final String destinationLabel;
  final String destinationSubtitle;
  final List<LatLng> polyline;
  final List<RouteStep> steps;
  final List<RouteWaypoint> stops;
  final double totalDistanceKm;
  final Duration estimatedDuration;
}
