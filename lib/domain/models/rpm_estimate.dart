class RpmEstimate {
  const RpmEstimate({required this.value, required this.available});

  static const unavailable = RpmEstimate(value: 0, available: false);

  final double value;
  final bool available;

  bool get isEstimated => available;
}

/// Calcula una estimación física a partir de velocidad, marcha, relaciones de
/// transmisión y circunferencia de rueda. No sustituye una lectura OBD real.
class RpmEstimator {
  const RpmEstimator._();

  static RpmEstimate estimate({
    required double speedKmh,
    required int? gear,
    required List<double>? gearRatios,
    required double? primaryDriveRatio,
    required double? finalDriveRatio,
    required double? wheelCircumferenceM,
  }) {
    if (!speedKmh.isFinite ||
        speedKmh < 0.5 ||
        gear == null ||
        gear < 1 ||
        gearRatios == null ||
        gearRatios.length < gear ||
        primaryDriveRatio == null ||
        finalDriveRatio == null ||
        wheelCircumferenceM == null) {
      return RpmEstimate.unavailable;
    }
    if (primaryDriveRatio <= 0 ||
        finalDriveRatio <= 0 ||
        wheelCircumferenceM <= 0 ||
        gearRatios[gear - 1] <= 0) {
      return RpmEstimate.unavailable;
    }
    final wheelRpm = speedKmh / 3.6 / wheelCircumferenceM * 60;
    final rpm =
        wheelRpm * finalDriveRatio * gearRatios[gear - 1] * primaryDriveRatio;
    if (!rpm.isFinite || rpm <= 0) return RpmEstimate.unavailable;
    return RpmEstimate(value: rpm, available: true);
  }
}
