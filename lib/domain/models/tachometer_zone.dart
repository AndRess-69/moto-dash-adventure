enum TachometerZone {
  normal('NORMAL', 0, 74),
  high('ALTA', 75, 84),
  red('ROJA', 85, 98),
  limit('LÍMITE', 99, 99);

  const TachometerZone(this.label, this.minKmh, this.maxKmh);

  final String label;
  final double minKmh;
  final double maxKmh;

  static const maxVisualKmh = 99.0;
  static const normalLimitKmh = 74.0;
  static const cruiseKmh = 75.0;
  static const highLimitKmh = 84.0;
  static const redLimitKmh = 98.0;

  static const maxVirtualRpm = 12000.0;
  static const defaultRedlineRpm = maxVirtualRpm * 0.85;

  static TachometerZone forSpeed(double speedKmh) {
    if (speedKmh >= maxVisualKmh) return TachometerZone.limit;
    if (speedKmh >= 85) return TachometerZone.red;
    if (speedKmh >= 75) return TachometerZone.high;
    return TachometerZone.normal;
  }

  /// Clasifica la zona usando la escala y la línea roja del perfil activo.
  static TachometerZone forRpm(
    double rpm, {
    double maxRpm = maxVirtualRpm,
    double redlineRpm = defaultRedlineRpm,
  }) {
    if (maxRpm <= 0 || redlineRpm <= 0) return TachometerZone.normal;
    final safeRedline = redlineRpm.clamp(0.0, maxRpm);
    final safeRpm = rpm.clamp(0.0, maxRpm);
    if (safeRpm >= maxRpm * 0.995) return TachometerZone.limit;
    if (safeRpm >= safeRedline) return TachometerZone.red;
    if (safeRpm >= safeRedline * 0.88) return TachometerZone.high;
    return TachometerZone.normal;
  }

  /// El tacómetro es virtual: se deriva linealmente de la velocidad GPS.
  static double virtualRpmForSpeed(
    double speedKmh, {
    double maxRpm = maxVirtualRpm,
  }) {
    final ratio = (speedKmh / maxVisualKmh).clamp(0.0, 1.0);
    return ratio * maxRpm;
  }
}
