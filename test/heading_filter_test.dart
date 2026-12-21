import 'package:flutter_test/flutter_test.dart';
import 'package:moto_dash_adventure/domain/models/compass_reading.dart';
import 'package:moto_dash_adventure/presentation/providers/heading_providers.dart';

void main() {
  final origin = DateTime(2026, 1, 1, 12);

  CompassReading sensor(double heading, {double accuracy = 5}) {
    return CompassReading(
      headingDeg: heading,
      source: HeadingSource.sensor,
      accuracyDeg: accuracy,
      isReliable: true,
      updatedAt: origin,
    );
  }

  CompassReading gps(double heading) {
    return CompassReading(
      headingDeg: heading,
      source: HeadingSource.gps,
      isReliable: true,
      updatedAt: origin,
    );
  }

  test('suaviza el cruce de 360 sin saltar al lado opuesto', () {
    final filter = HeadingFilter(smoothing: 0.3);
    filter.update(sensor: sensor(350), gps: null, now: origin);
    final result = filter.update(
      sensor: sensor(10),
      gps: null,
      now: origin.add(const Duration(milliseconds: 100)),
    );

    expect(result.headingDeg, greaterThan(350));
    expect(result.headingDeg, lessThan(360));
    expect(result.source, HeadingSource.sensor);
  });

  test('prioriza GPS sobre una brújula confiable', () {
    final filter = HeadingFilter(smoothing: 1);
    final result = filter.update(
      sensor: sensor(180),
      gps: gps(92),
      now: origin,
    );

    expect(result.headingDeg, closeTo(92, 0.001));
    expect(result.source, HeadingSource.gps);
  });

  test('usa GPS cuando la brújula no es confiable', () {
    final filter = HeadingFilter();
    final result = filter.update(
      sensor: const CompassReading.unavailable(),
      gps: gps(92),
      now: origin,
    );

    expect(result.headingDeg, closeTo(92, 0.001));
    expect(result.source, HeadingSource.gps);
  });

  test('vuelve a la brújula cuando el GPS deja de ser válido', () {
    final filter = HeadingFilter(smoothing: 1);
    filter.update(sensor: sensor(180), gps: null, now: origin);
    final result = filter.update(
      sensor: sensor(200),
      gps: null,
      now: origin.add(const Duration(milliseconds: 100)),
    );

    expect(result.headingDeg, closeTo(200, 0.001));
    expect(result.source, HeadingSource.sensor);
  });

  test('descarta una lectura de brújula antigua', () {
    final filter = HeadingFilter(smoothing: 1);
    final stale = CompassReading(
      headingDeg: 15,
      source: HeadingSource.sensor,
      isReliable: true,
      updatedAt: origin.subtract(const Duration(seconds: 5)),
    );
    final result = filter.update(sensor: stale, gps: gps(270), now: origin);

    expect(result.headingDeg, closeTo(270, 0.001));
    expect(result.source, HeadingSource.gps);
  });

  test(
    'conserva el último rumbo sin datos frescos pero lo marca no confiable',
    () {
      final filter = HeadingFilter(smoothing: 1);
      filter.update(sensor: sensor(45), gps: null, now: origin);
      final result = filter.update(
        sensor: const CompassReading.unavailable(),
        gps: null,
        now: origin.add(const Duration(seconds: 1)),
      );

      expect(result.headingDeg, closeTo(45, 0.001));
      expect(result.isReliable, isFalse);
    },
  );
}
