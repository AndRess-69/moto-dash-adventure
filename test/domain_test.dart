import 'package:flutter_test/flutter_test.dart';
import 'support/mocks/mock_navigation_data.dart';
import 'package:moto_dash_adventure/domain/models/gear_estimate.dart';
import 'package:moto_dash_adventure/domain/models/tachometer_zone.dart';

void main() {
  group('TachometerZone', () {
    test('clasifica los umbrales de la zona', () {
      expect(TachometerZone.forSpeed(0), TachometerZone.normal);
      expect(TachometerZone.forSpeed(74), TachometerZone.normal);
      expect(TachometerZone.forSpeed(75), TachometerZone.high);
      expect(TachometerZone.forSpeed(84), TachometerZone.high);
      expect(TachometerZone.forSpeed(85), TachometerZone.red);
      expect(TachometerZone.forSpeed(98), TachometerZone.red);
      expect(TachometerZone.forSpeed(99), TachometerZone.limit);
    });

    test('deriva el RPM virtual del límite visual', () {
      expect(TachometerZone.virtualRpmForSpeed(0), 0);
      expect(
        TachometerZone.virtualRpmForSpeed(99),
        TachometerZone.maxVirtualRpm,
      );
      expect(
        TachometerZone.virtualRpmForSpeed(50),
        closeTo(50 / 99 * TachometerZone.maxVirtualRpm, 0.001),
      );
    });

    test('clasifica zonas con escala y línea roja del perfil', () {
      expect(
        TachometerZone.forRpm(0, maxRpm: 10000, redlineRpm: 8500),
        TachometerZone.normal,
      );
      expect(
        TachometerZone.forRpm(7500, maxRpm: 10000, redlineRpm: 8500),
        TachometerZone.high,
      );
      expect(
        TachometerZone.forRpm(8500, maxRpm: 10000, redlineRpm: 8500),
        TachometerZone.red,
      );
      expect(
        TachometerZone.forRpm(10000, maxRpm: 10000, redlineRpm: 8500),
        TachometerZone.limit,
      );
      expect(
        TachometerZone.virtualRpmForSpeed(50, maxRpm: 10000),
        closeTo(50 / 99 * 10000, 0.001),
      );
    });
  });

  group('GearEstimator', () {
    GearEstimate estimate(double speed, {GearEstimator? estimator}) {
      return (estimator ?? GearEstimator(hysteresisKmh: 0)).update(
        enabled: true,
        gpsValid: true,
        speedKmh: speed,
      );
    }

    test('clasifica los rangos de velocidad', () {
      expect(estimate(0).gear, EstimatedGear.neutral);
      expect(estimate(3).gear, EstimatedGear.neutral);
      expect(estimate(3.1).gear, EstimatedGear.first);
      expect(estimate(20).gear, EstimatedGear.first);
      expect(estimate(20.1).gear, EstimatedGear.second);
      expect(estimate(35).gear, EstimatedGear.second);
      expect(estimate(35.1).gear, EstimatedGear.third);
      expect(estimate(50).gear, EstimatedGear.third);
      expect(estimate(50.1).gear, EstimatedGear.fourth);
      expect(estimate(70).gear, EstimatedGear.fourth);
      expect(estimate(70.1).gear, EstimatedGear.fifth);
      expect(estimate(95).gear, EstimatedGear.fifth);
      expect(estimate(95.1).gear, EstimatedGear.sixth);
    });

    test('respeta límites personalizados del perfil', () {
      final estimator = GearEstimator(
        boundariesKmh: const [2, 10, 20, 30, 40, 50],
        hysteresisKmh: 0,
      );
      expect(estimate(2, estimator: estimator).gear, EstimatedGear.neutral);
      expect(estimate(2.1, estimator: estimator).gear, EstimatedGear.first);
      expect(estimate(40.1, estimator: estimator).gear, EstimatedGear.fifth);
      expect(estimate(50.1, estimator: estimator).gear, EstimatedGear.sixth);
    });

    test('aplica histéresis al subir y bajar de marcha', () {
      final estimator = GearEstimator(hysteresisKmh: 1);
      expect(estimate(19, estimator: estimator).gear, EstimatedGear.first);
      expect(estimate(20.5, estimator: estimator).gear, EstimatedGear.first);
      expect(estimate(21.1, estimator: estimator).gear, EstimatedGear.second);
      expect(estimate(19.5, estimator: estimator).gear, EstimatedGear.second);
      expect(estimate(18.9, estimator: estimator).gear, EstimatedGear.first);
    });

    test('usa histéresis predeterminada de 3 km/h', () {
      final estimator = GearEstimator();
      expect(estimate(19, estimator: estimator).gear, EstimatedGear.first);
      expect(estimate(22, estimator: estimator).gear, EstimatedGear.first);
      expect(estimate(23.1, estimator: estimator).gear, EstimatedGear.second);
      expect(estimate(18, estimator: estimator).gear, EstimatedGear.second);
      expect(estimate(16.9, estimator: estimator).gear, EstimatedGear.first);
    });

    test('oculta la estimación sin GPS, sin señal o desactivada', () {
      final estimator = GearEstimator();
      expect(
        estimator
            .update(enabled: true, gpsValid: false, speedKmh: 40)
            .hasSignal,
        isFalse,
      );
      expect(
        estimator
            .update(enabled: true, gpsValid: true, speedKmh: null)
            .hasSignal,
        isFalse,
      );
      expect(
        estimator
            .update(enabled: false, gpsValid: true, speedKmh: 40)
            .hasSignal,
        isFalse,
      );
    });
  });

  group('MockNavigationData', () {
    test('interpola inicio y destino de la ruta demo', () {
      expect(
        MockNavigationData.positionAt(0),
        MockNavigationData.demoRoute.first,
      );
      expect(
        MockNavigationData.positionAt(1),
        MockNavigationData.demoRoute.last,
      );
    });

    test('mantiene la posición intermedia dentro de la ruta', () {
      final middle = MockNavigationData.positionAt(0.5);
      final lats = MockNavigationData.demoRoute.map((p) => p.latitude);
      final lngs = MockNavigationData.demoRoute.map((p) => p.longitude);
      expect(
        middle.latitude,
        greaterThanOrEqualTo(lats.reduce((a, b) => a < b ? a : b)),
      );
      expect(
        middle.latitude,
        lessThanOrEqualTo(lats.reduce((a, b) => a > b ? a : b)),
      );
      expect(
        middle.longitude,
        greaterThanOrEqualTo(lngs.reduce((a, b) => a < b ? a : b)),
      );
      expect(
        middle.longitude,
        lessThanOrEqualTo(lngs.reduce((a, b) => a > b ? a : b)),
      );
    });
  });
}
