enum EstimatedGear {
  unknown,
  neutral,
  first,
  second,
  third,
  fourth,
  fifth,
  sixth,
}

extension EstimatedGearLabel on EstimatedGear {
  String get label => switch (this) {
    EstimatedGear.unknown => '--',
    EstimatedGear.neutral => 'N',
    EstimatedGear.first => '1ª',
    EstimatedGear.second => '2ª',
    EstimatedGear.third => '3ª',
    EstimatedGear.fourth => '4ª',
    EstimatedGear.fifth => '5ª',
    EstimatedGear.sixth => '6ª',
  };
}

class GearEstimate {
  const GearEstimate({
    required this.gear,
    required this.hasSignal,
    this.speedKmh,
  });

  const GearEstimate.noSignal()
    : gear = EstimatedGear.unknown,
      hasSignal = false,
      speedKmh = null;

  final EstimatedGear gear;
  final bool hasSignal;
  final double? speedKmh;

  String get label => hasSignal ? gear.label : '--';
}

/// Estimación de marcha por velocidad GPS.
///
/// Los límites son editables desde el perfil activo. Por defecto: N 0-3,
/// 1ª >3-20, 2ª >20-35, 3ª >35-50, 4ª >50-70, 5ª >70-95 y 6ª >95 km/h.
/// La histéresis evita cambios repetidos cerca de cada umbral.
class GearEstimator {
  GearEstimator({
    this.boundariesKmh = defaultBoundariesKmh,
    this.hysteresisKmh = 3.0,
  }) : assert(boundariesKmh.length == 6);

  static const defaultBoundariesKmh = <double>[3, 20, 35, 50, 70, 95];

  final List<double> boundariesKmh;
  final double hysteresisKmh;
  EstimatedGear _current = EstimatedGear.unknown;

  GearEstimate update({
    required bool enabled,
    required bool gpsValid,
    double? speedKmh,
  }) {
    if (!enabled || !gpsValid || speedKmh == null || !speedKmh.isFinite) {
      _current = EstimatedGear.unknown;
      return const GearEstimate.noSignal();
    }

    final speed = speedKmh < 0 ? 0.0 : speedKmh;
    if (_current == EstimatedGear.unknown) {
      _current = _rawGear(speed);
    } else {
      _current = _withHysteresis(speed, _current);
    }
    return GearEstimate(gear: _current, hasSignal: true, speedKmh: speed);
  }

  void reset() {
    _current = EstimatedGear.unknown;
  }

  EstimatedGear _rawGear(double speed) {
    for (var i = 0; i < boundariesKmh.length; i++) {
      if (speed <= boundariesKmh[i]) {
        return EstimatedGear.values[i + 1];
      }
    }
    return EstimatedGear.sixth;
  }

  EstimatedGear _withHysteresis(double speed, EstimatedGear current) {
    var index = current.index - 1;
    if (index < 0) return _rawGear(speed);

    while (index < boundariesKmh.length &&
        speed > boundariesKmh[index] + hysteresisKmh) {
      index++;
    }
    while (index > 0 && speed <= boundariesKmh[index - 1] - hysteresisKmh) {
      index--;
    }
    return EstimatedGear.values[index + 1];
  }
}
