class GpsPosition {
  const GpsPosition({
    required this.latitude,
    required this.longitude,
    required this.accuracy,
    required this.timestamp,
    this.speedMps,
    this.heading,
  });

  final double latitude;
  final double longitude;
  final double accuracy;
  final DateTime timestamp;
  final double? speedMps;
  final double? heading;

  double? get speedKmh =>
      speedMps == null ? null : (speedMps! * 3.6).clamp(0.0, 300.0);

  @override
  String toString() =>
      'GpsPosition(${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)})';
}
