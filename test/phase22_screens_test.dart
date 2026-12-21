import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:moto_dash_adventure/core/theme/adventure_theme.dart';
import 'package:moto_dash_adventure/domain/models/gear_estimate.dart';
import 'package:moto_dash_adventure/domain/models/ride_telemetry.dart';
import 'package:moto_dash_adventure/domain/models/engine_rpm.dart';
import 'package:moto_dash_adventure/domain/models/tachometer_zone.dart';
import 'package:moto_dash_adventure/domain/models/vehicle_speed.dart';
import 'package:moto_dash_adventure/presentation/providers/dashboard_providers.dart';
import 'package:moto_dash_adventure/presentation/screens/dashboard_screen.dart';
import 'package:moto_dash_adventure/features/dash_v2/widgets/dash_tachometer.dart';

const _telemetry = RideTelemetry(
  speed: VehicleSpeed(value: 48),
  rpm: EngineRpm(value: 5818, max: 12000),
  zone: TachometerZone.normal,
  distanceKm: 0,
  averageKmh: 0,
  maxKmh: 48,
  elapsed: Duration.zero,
);

Widget _app({DateTime? now}) => ProviderScope(
  overrides: [
    rideTelemetryProvider.overrideWith((ref) => Stream.value(_telemetry)),
    gpsConnectedProvider.overrideWithValue(true),
    gearEstimateProvider.overrideWithValue(
      const GearEstimate(
        gear: EstimatedGear.second,
        hasSignal: true,
        speedKmh: 48,
      ),
    ),
    clockProvider.overrideWith(
      (ref) => Stream.value(now ?? DateTime(2026, 12, 5, 20, 35)),
    ),
    batteryLevelProvider.overrideWith((ref) => Stream<int?>.value(80)),
  ],
  child: MaterialApp(theme: AdventureTheme.dark, home: const DashboardScreen()),
);

void main() {
  for (final height in [400.0, 441.0, 540.0]) {
    testWidgets('DASH se adapta a ${height.toInt()} dp de alto', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(Size(960, height));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_app());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(DashTachometer), findsOneWidget);
      expect(find.byKey(const Key('dash-speed-value')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('dash-speed-value'))).data,
        '48',
      );
      expect(find.text('DASH'), findsWidgets);
      expect(tester.takeException(), isNull);
      final rect = tester.getRect(find.byType(DashTachometer));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(960));
      expect(rect.bottom, lessThanOrEqualTo(height));
    });
  }

  for (final size in const [
    Size(1600, 720),
    Size(2340, 1080),
    Size(2388, 1080),
  ]) {
    for (final (label, hour) in const [('día', 12), ('noche', 22)]) {
      testWidgets(
        'DASH ${size.width.toInt()}x${size.height.toInt()} en $label sin desbordes',
        (tester) async {
          SharedPreferences.setMockInitialValues({});
          await tester.binding.setSurfaceSize(size);
          addTearDown(() => tester.binding.setSurfaceSize(null));
          await tester.pumpWidget(_app(now: DateTime(2026, 12, 5, hour)));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          expect(find.byType(DashTachometer), findsOneWidget);
          expect(find.text('DASH'), findsWidgets);
          expect(tester.takeException(), isNull);
          final rect = tester.getRect(find.byType(DashboardScreen));
          expect(rect.width, size.width);
          expect(rect.height, size.height);
        },
      );
    }
  }
}
