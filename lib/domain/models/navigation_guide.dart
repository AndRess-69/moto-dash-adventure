enum ManeuverType { left, right, straight, roundabout, uTurn, depart, arrive }

/// Instrucción derivada de una ruta calculada por el proveedor de rutas.
class NavigationGuide {
  const NavigationGuide({
    required this.instruction,
    required this.roadName,
    required this.distanceToManeuverM,
    required this.remainingKm,
    required this.maneuver,
  });

  final String instruction;
  final String roadName;
  final double distanceToManeuverM;
  final double remainingKm;
  final ManeuverType maneuver;
}
