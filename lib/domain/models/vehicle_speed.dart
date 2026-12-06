enum SpeedUnit { kmh, mph }

class VehicleSpeed {
  const VehicleSpeed({required this.value, this.unit = SpeedUnit.kmh});

  final double value;
  final SpeedUnit unit;

  double get kmh => unit == SpeedUnit.kmh ? value : value * 1.609344;

  VehicleSpeed copyWith({double? value, SpeedUnit? unit}) {
    return VehicleSpeed(value: value ?? this.value, unit: unit ?? this.unit);
  }

  @override
  String toString() =>
      'VehicleSpeed(${value.toStringAsFixed(1)}, ${unit.name})';
}
