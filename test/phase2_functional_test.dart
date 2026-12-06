import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:moto_dash_adventure/core/theme/adventure_theme.dart';
import 'package:moto_dash_adventure/data/device/live_gps_telemetry.dart';
import 'package:moto_dash_adventure/data/device/osm_routing_service.dart';
import 'package:moto_dash_adventure/domain/models/engine_rpm.dart';
import 'package:moto_dash_adventure/domain/models/gps_position.dart';
import 'package:moto_dash_adventure/domain/models/navigation_guide.dart';
import 'package:moto_dash_adventure/domain/models/ride_telemetry.dart';
import 'package:moto_dash_adventure/domain/models/service_state.dart';
import 'package:moto_dash_adventure/domain/models/tachometer_zone.dart';
import 'package:moto_dash_adventure/domain/models/vehicle_speed.dart';
import 'package:moto_dash_adventure/presentation/providers/dashboard_providers.dart';
import 'package:moto_dash_adventure/presentation/widgets/tft_tachometer.dart';
import 'package:moto_dash_adventure/services/interfaces/gps_service.dart';

class _FakeGpsService implements GpsService {
  final controller = StreamController<GpsPosition>.broadcast();
  bool started = false;
  bool stopped = false;
  @override
  Stream<GpsPosition> get positionStream => controller.stream;
  @override
  Future<ServiceState<GpsPosition>> start() async {
    started = true;
    return const ServiceState(
      status: ServiceStatus.ready,
      message: 'GPS activo',
    );
  }

  @override
  Future<void> stop() async {
    stopped = true;
  }

  Future<void> close() => controller.close();
}

RideTelemetry _telemetry(double speed) => RideTelemetry(
  speed: VehicleSpeed(value: speed),
  rpm: EngineRpm(
    value: TachometerZone.virtualRpmForSpeed(speed),
    max: TachometerZone.maxVirtualRpm,
  ),
  zone: TachometerZone.forSpeed(speed),
  distanceKm: 0,
  averageKmh: 0,
  maxKmh: speed,
  elapsed: Duration.zero,
);
LiveGpsSnapshot _snapshot({
  double speed = 0,
  double accuracy = 5,
  bool hasAccuracy = true,
  Duration? age = Duration.zero,
  ServiceStatus status = ServiceStatus.ready,
}) => LiveGpsSnapshot(
  telemetry: _telemetry(speed),
  status: status,
  statusMessage: 'GPS activo',
  currentLatLng: const LatLng(4.8, -75.7),
  accuracyMeters: hasAccuracy ? accuracy : null,
  lastPositionAge: age,
);

void main() {
  group('LiveGpsTelemetryTracker', () {
    test(
      'calcula telemetría desde posiciones recibidas y reinicia viaje',
      () async {
        final gps = _FakeGpsService();
        final tracker = LiveGpsTelemetryTracker(gps);
        await tracker.start();
        expect(gps.started, isTrue);
        final now = DateTime.now();
        gps.controller.add(
          GpsPosition(
            latitude: 4.81430,
            longitude: -75.69460,
            accuracy: 5,
            timestamp: now,
            speedMps: .3,
          ),
        );
        await Future<void>.delayed(Duration.zero);
        expect(tracker.currentSnapshot.telemetry.speed.kmh, 0);
        gps.controller.add(
          GpsPosition(
            latitude: 4.81530,
            longitude: -75.69460,
            accuracy: 4,
            timestamp: now.add(const Duration(seconds: 5)),
            speedMps: 20,
          ),
        );
        await Future<void>.delayed(Duration.zero);
        expect(tracker.currentSnapshot.telemetry.speed.kmh, closeTo(72, .1));
        expect(tracker.currentSnapshot.telemetry.distanceKm, greaterThan(.09));
        expect(tracker.currentSnapshot.telemetry.maxKmh, closeTo(72, .1));
        expect(tracker.currentSnapshot.telemetry.averageKmh, greaterThan(0));
        expect(tracker.currentSnapshot.trail.length, greaterThanOrEqualTo(2));

        tracker.resetTrip();
        final reset = tracker.currentSnapshot;
        expect(reset.telemetry.distanceKm, 0);
        expect(reset.telemetry.maxKmh, 0);
        expect(reset.telemetry.averageKmh, 0);
        expect(reset.telemetry.elapsed, lessThan(const Duration(seconds: 1)));
        expect(reset.trail.length, 1);

        gps.controller.add(
          GpsPosition(
            latitude: 4.81530,
            longitude: -75.69460,
            accuracy: 4,
            timestamp: now.add(const Duration(seconds: 6)),
            speedMps: 10,
          ),
        );
        await Future<void>.delayed(Duration.zero);
        gps.controller.add(
          GpsPosition(
            latitude: 4.81630,
            longitude: -75.69460,
            accuracy: 4,
            timestamp: now.add(const Duration(seconds: 7)),
            speedMps: 11.111,
          ),
        );
        await Future<void>.delayed(Duration.zero);
        expect(tracker.currentSnapshot.telemetry.distanceKm, greaterThan(0));
        expect(tracker.currentSnapshot.telemetry.maxKmh, closeTo(40, .2));
        expect(tracker.currentSnapshot.telemetry.averageKmh, closeTo(38, .2));
        await tracker.dispose();
        await gps.close();
        expect(gps.stopped, isTrue);
      },
    );
  });

  group('Seguridad de notificaciones', () {
    test(
      'solo habilita acciones tras 4 segundos de parada confirmada',
      () async {
        final source = StreamController<LiveGpsSnapshot>.broadcast();
        final controller = NotificationSafetyController(source.stream);
        source.add(_snapshot());
        final updates = Timer.periodic(
          const Duration(milliseconds: 900),
          (_) => source.add(_snapshot()),
        );
        await Future<void>.delayed(const Duration(milliseconds: 150));
        expect(controller.state.actionsAllowed, isFalse);
        await Future<void>.delayed(
          const Duration(seconds: 4, milliseconds: 100),
        );
        updates.cancel();
        expect(controller.state.actionsAllowed, isTrue);
        controller.dispose();
        await source.close();
      },
    );

    test('bloquea inmediatamente al detectar movimiento', () async {
      final source = StreamController<LiveGpsSnapshot>.broadcast();
      final controller = NotificationSafetyController(source.stream);
      source.add(_snapshot());
      final updates = Timer.periodic(
        const Duration(milliseconds: 900),
        (_) => source.add(_snapshot()),
      );
      await Future<void>.delayed(const Duration(seconds: 4, milliseconds: 100));
      expect(controller.state.actionsAllowed, isTrue);
      updates.cancel();
      source.add(_snapshot(speed: 2.0));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(controller.state.actionsAllowed, isFalse);
      controller.dispose();
      await source.close();
    });

    test('mantiene bloqueo con precisión mala o GPS desactualizado', () async {
      final source = StreamController<LiveGpsSnapshot>.broadcast();
      final controller = NotificationSafetyController(source.stream);
      source.add(_snapshot(accuracy: 30));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(controller.state.actionsAllowed, isFalse);
      source.add(_snapshot(age: const Duration(seconds: 3)));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(controller.state.actionsAllowed, isFalse);
      controller.dispose();
      await source.close();
    });
  });

  testWidgets('tacómetro muestra estado sin GPS sin inventar velocidad', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AdventureTheme.dark,
        home: const Scaffold(
          body: SizedBox(
            width: 800,
            height: 400,
            child: TftTachometer(
              rpm: 0,
              speedKmh: 0,
              zone: TachometerZone.normal,
              gpsValid: false,
              showGear: true,
              gearHasSignal: false,
            ),
          ),
        ),
      ),
    );
    expect(find.text('SIN GPS'), findsNWidgets(2));
    expect(find.text('—'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  test('mapTileProviderFactoryProvider crea providers independientes', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final createProvider = container.read(mapTileProviderFactoryProvider);
    final first = createProvider();
    final second = createProvider();
    addTearDown(first.dispose);
    addTearDown(second.dispose);

    expect(identical(first, second), isFalse);
    expect(first.headers['User-Agent'], contains('MotoDashAdventure'));
    expect(
      () => TileLayer(
        urlTemplate: 'https://example.com/{z}/{x}/{y}.png',
        tileProvider: first,
      ),
      returnsNormally,
    );
  });

  test('guía de navegación calcula la próxima maniobra', () {
    const route = ActiveNavigationRoute(
      destination: LatLng(4.8285, -75.6825),
      destinationLabel: 'Destino',
      polyline: [LatLng(4.8100, -75.7000), LatLng(4.8285, -75.6825)],
      steps: [
        RouteStep(
          maneuver: ManeuverType.straight,
          instruction: 'Continúa',
          roadName: 'Avenida',
          location: LatLng(4.8100, -75.7000),
          distanceMeters: 400,
        ),
        RouteStep(
          maneuver: ManeuverType.right,
          instruction: 'Gira a la derecha',
          roadName: 'Carrera',
          location: LatLng(4.8150, -75.6950),
          distanceMeters: 250,
        ),
      ],
      totalDistanceKm: 2.5,
      estimatedDuration: Duration(minutes: 8),
    );
    final guide = OsmRoutingService.guideForPosition(
      route,
      const LatLng(4.8140, -75.6960),
    );
    expect(guide.instruction, 'Gira a la derecha');
    expect(guide.roadName, 'Carrera');
  });
}
