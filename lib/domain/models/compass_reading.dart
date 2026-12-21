enum HeadingSource { none, sensor, gps }

class CompassReading {
  const CompassReading({
    this.headingDeg,
    this.source = HeadingSource.none,
    this.accuracyDeg,
    this.isReliable = false,
    this.updatedAt,
  });

  const CompassReading.unavailable()
    : headingDeg = null,
      source = HeadingSource.none,
      accuracyDeg = null,
      isReliable = false,
      updatedAt = null;

  final double? headingDeg;
  final HeadingSource source;
  final double? accuracyDeg;
  final bool isReliable;
  final DateTime? updatedAt;

  bool get hasHeading => headingDeg != null;

  Duration? ageAt(DateTime now) {
    final updated = updatedAt;
    if (updated == null) return null;
    final age = now.difference(updated);
    return age.isNegative ? Duration.zero : age;
  }

  String get sourceLabel => switch (source) {
    HeadingSource.none => 'SIN BRÚJULA',
    HeadingSource.sensor => 'BRÚJULA',
    HeadingSource.gps => 'GPS',
  };
}
