import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:moto_dash_adventure/domain/models/motorcycle_profile.dart';
import 'package:moto_dash_adventure/domain/models/offline_map_region.dart';
import 'package:moto_dash_adventure/domain/models/rpm_estimate.dart';
import 'package:moto_dash_adventure/features/dash_v2/theme/dash_palette.dart';

void main() {
  group('RpmEstimator', () {
    test('estima RPM con velocidad, marcha y transmisión completas', () {
      final estimate = RpmEstimator.estimate(
        speedKmh: 60,
        gear: 3,
        gearRatios: const [2.8, 1.8, 1.35, 1.0, 0.8, 0.65],
        primaryDriveRatio: 3,
        finalDriveRatio: 2.5,
        wheelCircumferenceM: 2,
      );
      expect(estimate.available, isTrue);
      expect(estimate.isEstimated, isTrue);
      expect(estimate.value, closeTo(5062.5, 0.1));
    });

    test('no inventa RPM si falta configuración o marcha', () {
      expect(
        RpmEstimator.estimate(
          speedKmh: 60,
          gear: null,
          gearRatios: const [2.8, 1.8, 1.35],
          primaryDriveRatio: 3,
          finalDriveRatio: 2.5,
          wheelCircumferenceM: 2,
        ).available,
        isFalse,
      );
      expect(
        RpmEstimator.estimate(
          speedKmh: 60,
          gear: 1,
          gearRatios: null,
          primaryDriveRatio: null,
          finalDriveRatio: null,
          wheelCircumferenceM: null,
        ).available,
        isFalse,
      );
    });

    test('rechaza relaciones no físicas', () {
      final estimate = RpmEstimator.estimate(
        speedKmh: 60,
        gear: 1,
        gearRatios: const [0],
        primaryDriveRatio: 3,
        finalDriveRatio: 2.5,
        wheelCircumferenceM: 2,
      );
      expect(estimate.available, isFalse);
      expect(estimate.value, 0);
    });
  });

  group('OfflineDownloadEstimator', () {
    const southwest = LatLng(4.60, -74.10);
    const northeast = LatLng(4.61, -74.09);

    test('duplica teselas y tamaño para los dos estilos', () {
      final single = OfflineDownloadEstimator.estimateForBounds(
        southwest: southwest,
        northeast: northeast,
        minZoom: 12,
        maxZoom: 12,
      );
      final dual = OfflineDownloadEstimator.estimateForBounds(
        southwest: southwest,
        northeast: northeast,
        minZoom: 12,
        maxZoom: 12,
        styleCount: 2,
      );
      expect(dual.tileCount, single.tileCount * 2);
      expect(dual.estimatedBytes, single.estimatedBytes * 2);
      expect(dual.styleCount, 2);
      expect(dual.tileLabel, contains('2 estilos'));
    });

    test('una región grande excede el límite total', () {
      final estimate = OfflineDownloadEstimator.estimateForBounds(
        southwest: const LatLng(0, -79),
        northeast: const LatLng(12, -67),
        minZoom: 8,
        maxZoom: 14,
        styleCount: 2,
      );
      expect(estimate.canDownload, isFalse);
      expect(estimate.withinTileLimit, isFalse);
    });
  });

  group('DashPalette', () {
    test('auto usa día 07:00–17:59 y noche 18:00–06:59', () {
      expect(
        DashPalette.resolve(now: DateTime(2026, 1, 1, 6, 59)).isNight,
        isTrue,
      );
      expect(
        DashPalette.resolve(now: DateTime(2026, 1, 1, 7)).isNight,
        isFalse,
      );
      expect(
        DashPalette.resolve(now: DateTime(2026, 1, 1, 17, 59)).isNight,
        isFalse,
      );
      expect(
        DashPalette.resolve(now: DateTime(2026, 1, 1, 18)).isNight,
        isTrue,
      );
    });

    test('los modos manuales ignoran la hora', () {
      final now = DateTime(2026, 1, 1, 12);
      expect(
        DashPalette.resolve(mode: DashThemeMode.day, now: now).isNight,
        isFalse,
      );
      expect(
        DashPalette.resolve(mode: DashThemeMode.night, now: now).isNight,
        isTrue,
      );
    });
  });

  group('RpmConfiguration', () {
    test('sobrevive el viaje a JSON y se puede borrar', () {
      const config = RpmConfiguration(
        gearRatios: [2.8, 1.8, 1.35, 1.0, 0.8, 0.65],
        primaryDriveRatio: 3,
        finalDriveRatio: 2.5,
        wheelCircumferenceM: 2,
      );
      final profile = MotorcycleProfile.defaultProfile.copyWith(
        rpmConfiguration: config,
      );
      final parsed = MotorcycleProfile.tryFromJson(profile.toJson());
      expect(parsed, isNotNull);
      expect(parsed!.rpmConfiguration, isNotNull);
      expect(
        parsed.rpmConfiguration!.gearRatios,
        orderedEquals(config.gearRatios),
      );
      expect(parsed.copyWith(rpmConfiguration: null).rpmConfiguration, isNull);
    });
  });
}
