import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:moto_dash_adventure/core/theme/adventure_theme.dart';
import 'package:moto_dash_adventure/data/device/live_gps_telemetry.dart';
import 'package:moto_dash_adventure/domain/models/gear_estimate.dart';
import 'package:moto_dash_adventure/domain/models/service_state.dart';
import 'package:moto_dash_adventure/domain/models/ride_telemetry.dart';
import 'package:moto_dash_adventure/domain/models/engine_rpm.dart';
import 'package:moto_dash_adventure/domain/models/tachometer_zone.dart';
import 'package:moto_dash_adventure/domain/models/trip_session.dart';
import 'package:moto_dash_adventure/domain/models/vehicle_speed.dart';
import 'package:moto_dash_adventure/features/ai_assistant/ai_assistant.dart';
import 'package:moto_dash_adventure/features/dash_v2/models/dash_data.dart';
import 'package:moto_dash_adventure/presentation/providers/dashboard_providers.dart';
import 'package:moto_dash_adventure/presentation/screens/dashboard_screen.dart';
import 'package:moto_dash_adventure/presentation/widgets/map/navigation_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _now = DateTime(2026, 12, 17, 10, 0);

const _telemetry = RideTelemetry(
  speed: VehicleSpeed(value: 62),
  rpm: EngineRpm(value: 5000, max: 12000),
  zone: TachometerZone.normal,
  distanceKm: 12.4,
  averageKmh: 60,
  maxKmh: 86,
  elapsed: Duration(minutes: 12, seconds: 30),
);

class _FakeVoiceBackend extends VoiceSynthesisBackend {
  final List<String> spoken = [];

  @override
  Future<bool> isAvailable() async => false;

  @override
  Future<void> speak(String text) async {
    spoken.add(text);
  }

  @override
  Future<void> stop() async {}
}

RideContext _rideContext() {
  const trip = TripSession(
    status: TripSessionStatus.running,
    distanceKm: 12.4,
    maxSpeedKmh: 86,
    accumulated: Duration(minutes: 12, seconds: 30),
  );
  final data = DashData(
    speedKmh: 62,
    gear: null,
    rpm: 0,
    distanceKm: 12.4,
    avgSpeedKmh: 60,
    maxSpeedKmh: 86,
    elapsed: Duration(minutes: 12, seconds: 30),
    time: _now,
    gpsActive: true,
    gpsAccuracyM: 5,
  );
  return const RideContextCollector().build(
    data: data,
    gpsConnected: true,
    trip: trip,
    hasPositionSample: true,
    now: _now,
  );
}

void main() {
  testWidgets('NOVA se integra como overlay y responde por texto', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1024, 540));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final backend = _FakeVoiceBackend();
    final controller = NovaController(
      contextReader: _rideContext,
      speech: SpeechSynthesisService(backend: backend),
      now: () => _now,
    );
    await controller.initialize();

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
          navigationMapBuilderProvider.overrideWithValue(
            (context, config) => const ColoredBox(color: Color(0xFF11181D)),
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
          clockProvider.overrideWith((ref) => Stream.value(_now)),
          batteryLevelProvider.overrideWith((ref) => Stream<int?>.value(null)),
          novaControllerProvider.overrideWith((ref) => controller),
        ],
        child: MaterialApp(
          theme: AdventureTheme.dark,
          home: const DashboardScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final container = ProviderScope.containerOf(
      tester.element(find.byType(DashboardScreen)),
    );
    expect(container.read(novaNavigationHandlerProvider), isNotNull);
    expect(find.byKey(const Key('nova-button')), findsOneWidget);
    expect(find.byKey(const Key('dash-speed-value')), findsOneWidget);
    expect(find.byKey(const Key('dash-gear-value')), findsOneWidget);
    expect(find.byKey(const Key('dash-rpm-value')), findsOneWidget);

    await tester.tap(find.byKey(const Key('nova-button')));
    await tester.pump();
    expect(find.byKey(const Key('nova-input')), findsOneWidget);
    expect(find.byKey(const Key('nova-send')), findsOneWidget);
    expect(find.byKey(const Key('nova-mic')), findsOneWidget);
    expect(find.byKey(const Key('nova-stt-status')), findsOneWidget);
    expect(find.text('LISTO'), findsOneWidget);
    expect(find.text('NOVA'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('nova-input')),
      '¿A qué velocidad voy?',
    );
    await tester.tap(find.byKey(const Key('nova-send')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.textContaining('Vas a 62 km/h'), findsOneWidget);
    expect(backend.spoken, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
