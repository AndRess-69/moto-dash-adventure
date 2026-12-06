enum EstimatedGear { unknown, neutral, first, second, third, fourth, fifth }

extension EstimatedGearLabel on EstimatedGear {
  String get label => switch (this) {
    EstimatedGear.unknown => '--',
    EstimatedGear.neutral => 'N',
    EstimatedGear.first => '1ª',
    EstimatedGear.second => '2ª',
    EstimatedGear.third => '3ª',
    EstimatedGear.fourth => '4ª',
    EstimatedGear.fifth => '5ª',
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
/// Rangos: N 0-3, 1ª >3-20, 2ª >20-35, 3ª >35-50, 4ª >50-70 y 5ª >70 km/h.
/// La histéresis evita cambios repetidos cerca de cada umbral.
class GearEstimator {
  GearEstimator({this.hysteresisKmh = 3.0});

  static const _boundaries = <double>[3, 20, 35, 50, 70];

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
    if (speed <= _boundaries[0]) return EstimatedGear.neutral;
    if (speed <= _boundaries[1]) return EstimatedGear.first;
    if (speed <= _boundaries[2]) return EstimatedGear.second;
    if (speed <= _boundaries[3]) return EstimatedGear.third;
    if (speed <= _boundaries[4]) return EstimatedGear.fourth;
    return EstimatedGear.fifth;
  }

  EstimatedGear _withHysteresis(double speed, EstimatedGear current) {
    var index = current.index - 1;
    if (index < 0) return _rawGear(speed);

    while (index < 5 && speed > _boundaries[index] + hysteresisKmh) {
      index++;
    }
    while (index > 0 && speed <= _boundaries[index - 1] - hysteresisKmh) {
      index--;
    }
    return EstimatedGear.values[index + 1];
  }
}
