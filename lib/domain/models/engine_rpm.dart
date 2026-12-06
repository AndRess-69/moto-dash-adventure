class EngineRpm {
  const EngineRpm({required this.value, required this.max});

  static const defaultRedlineFraction = 0.85;

  final double value;
  final double max;

  double get ratio => max <= 0 ? 0 : (value / max).clamp(0, 1);

  bool get isCritical => ratio >= 0.9;

  @override
  String toString() => 'EngineRpm(${value.toStringAsFixed(0)} rpm)';
}
