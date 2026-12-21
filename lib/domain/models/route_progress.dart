import 'package:latlong2/latlong.dart';

import 'navigation_guide.dart';

/// Avance real de la moto sobre la polilínea de la ruta.
///
/// [distanceAlongM] se mide desde el inicio de la ruta, no en línea recta desde
/// la posición actual. [remainingPolyline] empieza en el punto proyectado y
/// sirve para resaltar solo el tramo pendiente en el mapa.
class RouteProgress {
  const RouteProgress({
    required this.position,
    required this.snappedPosition,
    required this.segmentIndex,
    required this.segmentFraction,
    required this.distanceFromRouteM,
    required this.distanceAlongM,
    required this.remainingDistanceM,
    required this.totalDistanceM,
    required this.segmentBearingDeg,
    required this.nextStepIndex,
    required this.distanceToNextStepM,
    required this.nextManeuver,
    required this.nextInstruction,
    required this.nextRoadName,
    required this.remainingPolyline,
    required this.completedPolyline,
    this.isArrived = false,
  });

  final LatLng position;
  final LatLng snappedPosition;
  final int segmentIndex;
  final double segmentFraction;
  final double distanceFromRouteM;
  final double distanceAlongM;
  final double remainingDistanceM;
  final double totalDistanceM;
  final double segmentBearingDeg;
  final int nextStepIndex;
  final double distanceToNextStepM;
  final ManeuverType nextManeuver;
  final String nextInstruction;
  final String nextRoadName;
  final List<LatLng> remainingPolyline;
  final List<LatLng> completedPolyline;
  final bool isArrived;

  double get remainingKm => remainingDistanceM / 1000;
}
