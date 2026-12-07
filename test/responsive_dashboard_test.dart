import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:moto_dash_adventure/core/theme/adventure_theme.dart';
import 'package:moto_dash_adventure/domain/models/gear_estimate.dart';
import 'package:moto_dash_adventure/data/device/live_gps_telemetry.dart';
import 'package:moto_dash_adventure/domain/models/service_state.dart';
import 'package:moto_dash_adventure/domain/models/ride_telemetry.dart';
import 'package:moto_dash_adventure/domain/models/engine_rpm.dart';
import 'package:moto_dash_adventure/domain/models/tachometer_zone.dart';
import 'package:moto_dash_adventure/domain/models/vehicle_speed.dart';
import 'package:moto_dash_adventure/presentation/providers/dashboard_providers.dart';
import 'package:moto_dash_adventure/presentation/screens/dashboard_screen.dart';
import 'package:moto_dash_adventure/presentation/widgets/tft_tachometer.dart';

const _telemetry = RideTelemetry(
  speed: VehicleSpeed(value: 62),
  rpm: EngineRpm(value: 7515, max: 12000),
  zone: TachometerZone.normal,
  distanceKm: 0,
  averageKmh: 0,
  maxKmh: 62,
  elapsed: Duration.zero,
);

class _TransparentTileProvider extends TileProvider {
  static final _pixel = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
  );
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(_pixel);
}

void main() {
  testWidgets('navegación principal conserva DASH, MAPA y MEDIA', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1024, 540));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          rideTelemetryProvider.overrideWith((ref) => Stream.value(_telemetry)),
          gpsConnectedProvider.overrideWithValue(true),
          liveGpsSnapshotProvider.overrideWith(
            (ref) => Stream.value(
              LiveGpsSnapshot(
                telemetry: _telemetry,
                status: ServiceStatus.ready,
                statusMessage: 'GPS activo',
                currentLatLng: const LatLng(4.8, -75.7),
                accuracyMeters: 5,
                lastPositionAge: Duration.zero,
              ),
            ),
          ),
          mapTileProviderFactoryProvider.overrideWithValue(
            () => _TransparentTileProvider(),
          ),
          notificationSafetyProvider.overrideWith(
            (ref) => NotificationSafetyController(
              const Stream<LiveGpsSnapshot>.empty(),
            ),
          ),
          gearEstimateProvider.overrideWithValue(
            const GearEstimate(
              gear: EstimatedGear.third,
              hasSignal: true,
              speedKmh: 62,
            ),
          ),
          clockProvider.overrideWith(
            (ref) => Stream.value(DateTime(2026, 12, 5, 20, 35)),
          ),
          batteryLevelProvider.overrideWith((ref) => Stream<int?>.value(null)),
        ],
        child: MaterialApp(
          theme: AdventureTheme.dark,
          home: const DashboardScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(TftTachometer), findsOneWidget);
    expect(find.text('DASH'), findsWidgets);
    await tester.tap(find.widgetWithText(OutlinedButton, 'MAPA'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('DESTINO Y PARADAS'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'MEDIA'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('NOTIFICACIONES'), findsOneWidget);
    expect(find.textContaining('DEMO'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
