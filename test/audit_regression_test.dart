import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:moto_dash_adventure/data/device/live_gps_telemetry.dart';
import 'package:moto_dash_adventure/data/device/osm_routing_service.dart';
import 'package:moto_dash_adventure/domain/models/engine_rpm.dart';
import 'package:moto_dash_adventure/domain/models/gps_position.dart';
import 'package:moto_dash_adventure/domain/models/ride_telemetry.dart';
import 'package:moto_dash_adventure/domain/models/service_state.dart';
import 'package:moto_dash_adventure/domain/models/tachometer_zone.dart';
import 'package:moto_dash_adventure/domain/models/vehicle_speed.dart';
import 'package:moto_dash_adventure/presentation/providers/dashboard_providers.dart';
import 'package:moto_dash_adventure/presentation/providers/trip_providers.dart';
import 'package:moto_dash_adventure/services/interfaces/gps_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CountingGpsService implements GpsService {
  final controller = StreamController<GpsPosition>.broadcast();
  int startCalls = 0;
  int stopCalls = 0;

  @override
  Stream<GpsPosition> get positionStream => controller.stream;

  @override
  Future<ServiceState<GpsPosition>> start() async {
    startCalls++;
    return const ServiceState(status: ServiceStatus.ready);
  }

  @override
  Future<void> stop() async {
    stopCalls++;
  }

  Future<void> close() => controller.close();
}

class _SlowGpsService implements GpsService {
  final controller = StreamController<GpsPosition>.broadcast();
  final gate = Completer<void>();

  @override
  Stream<GpsPosition> get positionStream => controller.stream;

  @override
  Future<ServiceState<GpsPosition>> start() async {
    await gate.future;
    return const ServiceState(
      status: ServiceStatus.ready,
      message: 'GPS activo · buscando señal',
    );
  }

  @override
  Future<void> stop() async {}

  Future<void> close() => controller.close();
}

class _RecordingClient extends http.BaseClient {
  int requests = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests++;
    return http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode('[]')),
      200,
      request: request,
    );
  }
}

LiveGpsSnapshot _tripSnapshot(LatLng position) => LiveGpsSnapshot(
  telemetry: const RideTelemetry(
    speed: VehicleSpeed(value: 20),
    rpm: EngineRpm(value: 3000, max: 12000),
    zone: TachometerZone.normal,
    distanceKm: 0,
    averageKmh: 20,
    maxKmh: 20,
    elapsed: Duration.zero,
  ),
  status: ServiceStatus.ready,
  statusMessage: 'GPS activo',
  currentLatLng: position,
  accuracyMeters: 5,
  lastPositionAge: Duration.zero,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('reiniciar el tracker no duplica subscripciones', () async {
    final gps = _CountingGpsService();
    final tracker = LiveGpsTelemetryTracker(gps);
    addTearDown(() async {
      await tracker.dispose();
      await gps.close();
    });

    await tracker.start();
    await tracker.restartAfterResume();
    final emitted = <LiveGpsSnapshot>[];
    final sub = tracker.stream.listen(emitted.add);
    addTearDown(sub.cancel);

    gps.controller.add(
      GpsPosition(
        latitude: 4.8,
        longitude: -75.7,
        accuracy: 5,
        timestamp: DateTime(2026),
        speedMps: 0,
      ),
    );
    await Future<void>.delayed(Duration.zero);

    expect(emitted.length, 1);
  });

  test('un fix recibido durante start no se sobrescribe', () async {
    final gps = _SlowGpsService();
    final tracker = LiveGpsTelemetryTracker(gps);
    addTearDown(() async {
      await tracker.dispose();
      await gps.close();
    });

    final starting = tracker.start();
    await Future<void>.delayed(Duration.zero);
    gps.controller.add(
      GpsPosition(
        latitude: 4.8,
        longitude: -75.7,
        accuracy: 5,
        timestamp: DateTime(2026),
        speedMps: 0,
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(tracker.currentSnapshot.status, ServiceStatus.ready);

    gps.gate.complete();
    await starting;
    expect(tracker.currentSnapshot.status, ServiceStatus.ready);
    expect(tracker.currentSnapshot.statusMessage, contains('±5 m'));
  });

  test('resetTrip deja velocidad y telemetría coherentes', () async {
    final gps = _CountingGpsService();
    final tracker = LiveGpsTelemetryTracker(gps);
    addTearDown(() async {
      await tracker.dispose();
      await gps.close();
    });

    await tracker.start();
    gps.controller.add(
      GpsPosition(
        latitude: 4.8,
        longitude: -75.7,
        accuracy: 5,
        timestamp: DateTime(2026),
        speedMps: 20,
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(tracker.currentSnapshot.telemetry.speed.kmh, greaterThan(0));

    tracker.resetTrip();
    expect(tracker.currentSnapshot.telemetry.speed.kmh, 0);
    expect(tracker.currentSnapshot.telemetry.maxKmh, 0);
    expect(tracker.currentSnapshot.telemetry.distanceKm, 0);
  });

  test('el viaje no se congela tras un salto GPS', () async {
    SharedPreferences.setMockInitialValues({});
    final now = DateTime(2026, 12, 15, 12);
    var current = now;
    final controller = ManualTripController(now: () => current);
    addTearDown(controller.dispose);

    await controller.start();
    await Future<void>.delayed(Duration.zero);

    controller.ingest(_tripSnapshot(const LatLng(4.8, -75.7)));
    current = now.add(const Duration(seconds: 10));
    controller.ingest(_tripSnapshot(const LatLng(4.801, -75.7)));
    expect(controller.state.distanceKm, greaterThan(0));
    final beforeJump = controller.state.distanceKm;

    current = now.add(const Duration(seconds: 11));
    controller.ingest(_tripSnapshot(const LatLng(4.9, -75.7)));
    expect(controller.state.distanceKm, beforeJump);

    current = now.add(const Duration(seconds: 21));
    controller.ingest(_tripSnapshot(const LatLng(4.9001, -75.7)));
    expect(controller.state.distanceKm, greaterThan(beforeJump));
  });

  test('batteryLevelProvider aísla errores del lector', () async {
    final container = ProviderContainer(
      overrides: [
        batteryLevelReaderProvider.overrideWithValue(() async {
          throw StateError('canal no disponible');
        }),
      ],
    );
    addTearDown(container.dispose);

    final errors = <Object>[];
    final subscription = container.listen<AsyncValue<int?>>(
      batteryLevelProvider,
      (_, next) {
        final error = next.error;
        if (error != null) errors.add(error);
      },
      fireImmediately: true,
    );
    addTearDown(subscription.close);
    await Future<void>.delayed(Duration.zero);

    expect(errors, isNotEmpty);
  });

  test('la seguridad siembra el snapshot inicial', () {
    final controller = NotificationSafetyController(
      const Stream<LiveGpsSnapshot>.empty(),
      initialSnapshot: LiveGpsSnapshot(
        telemetry: const RideTelemetry(
          speed: VehicleSpeed(value: 0),
          rpm: EngineRpm(value: 0, max: 12000),
          zone: TachometerZone.normal,
          distanceKm: 0,
          averageKmh: 0,
          maxKmh: 0,
          elapsed: Duration.zero,
        ),
        status: ServiceStatus.ready,
        statusMessage: 'GPS activo',
        currentLatLng: const LatLng(4.8, -75.7),
        accuracyMeters: 5,
        lastPositionAge: Duration.zero,
      ),
    );
    addTearDown(controller.dispose);
    expect(controller.state.reason, 'Confirmando parada…');
  });

  test(
    'las búsquedas concurrentes respetan el espaciado de Nominatim',
    () async {
      OsmRoutingService.resetSearchStateForTest();
      final client = _RecordingClient();
      final service = OsmRoutingService(client: client);
      addTearDown(() {
        service.dispose();
        OsmRoutingService.resetSearchStateForTest();
      });

      final results = await Future.wait([
        service.searchDestination('medellin'),
        service.searchDestination('bogota'),
      ]);
      expect(results.length, 2);
      expect(client.requests, 2);
    },
  );
}
