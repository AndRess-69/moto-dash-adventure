import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:moto_dash_adventure/data/device/live_gps_telemetry.dart';
import 'package:moto_dash_adventure/data/device/osm_routing_service.dart';
import 'package:moto_dash_adventure/domain/models/engine_rpm.dart';
import 'package:moto_dash_adventure/domain/models/ride_telemetry.dart';
import 'package:moto_dash_adventure/domain/models/service_state.dart';
import 'package:moto_dash_adventure/domain/models/tachometer_zone.dart';
import 'package:moto_dash_adventure/domain/models/vehicle_speed.dart';
import 'package:moto_dash_adventure/presentation/providers/dashboard_providers.dart';

const _origin = LatLng(4.8000, -75.7000);
const _destination = LatLng(4.8100, -75.7000);

class _FakeRouteService extends OsmRoutingService {
  _FakeRouteService(this.route);

  final ActiveNavigationRoute route;
  int calls = 0;

  @override
  Future<ActiveNavigationRoute> fetchRoute(
    LatLng origin,
    LatLng destination, {
    required String destinationLabel,
    String destinationSubtitle = '',
    List<RouteWaypoint> stops = const [],
  }) async {
    calls++;
    return route;
  }
}

ActiveNavigationRoute _route() => const ActiveNavigationRoute(
  destination: _destination,
  destinationLabel: 'Destino',
  polyline: [_origin, _destination],
  steps: [],
  totalDistanceKm: 1.1,
  estimatedDuration: Duration(minutes: 2),
);

LiveGpsSnapshot _snapshot(LatLng position) => LiveGpsSnapshot(
  telemetry: const RideTelemetry(
    speed: VehicleSpeed(value: 40),
    rpm: EngineRpm(value: 6000, max: 12000),
    zone: TachometerZone.normal,
    distanceKm: 0,
    averageKmh: 40,
    maxKmh: 40,
    elapsed: Duration.zero,
  ),
  status: ServiceStatus.ready,
  statusMessage: 'GPS activo',
  currentLatLng: position,
  accuracyMeters: 5,
  lastPositionAge: Duration.zero,
);

void main() {
  test('calcula la distancia a la polilínea de la ruta', () {
    const onRoute = LatLng(4.8050, -75.7000);
    const offRoute = LatLng(4.8050, -75.6940);

    expect(
      ActiveRouteController.distanceToRouteMeters(_route(), onRoute),
      lessThan(5),
    );
    expect(
      ActiveRouteController.distanceToRouteMeters(_route(), offRoute),
      greaterThan(500),
    );
  });

  test('recalcula tras confirmar el desvío sin perder la ruta', () async {
    final snapshots = StreamController<LiveGpsSnapshot>.broadcast();
    final service = _FakeRouteService(_route());
    final container = ProviderContainer(
      overrides: [
        liveGpsSnapshotProvider.overrideWith((ref) => snapshots.stream),
        osmRoutingServiceProvider.overrideWithValue(service),
        activeRouteProvider.overrideWith((ref) {
          final controller = ActiveRouteController(
            ref,
            service,
            deviationConfirmation: Duration.zero,
            recalculationCooldown: Duration.zero,
          );
          ref.listen<AsyncValue<LiveGpsSnapshot>>(liveGpsSnapshotProvider, (
            _,
            next,
          ) {
            unawaited(controller.evaluateSnapshot(next.asData?.value));
          });
          return controller;
        }),
      ],
    );
    final subscription = container.listen(activeRouteProvider, (_, _) {});
    addTearDown(() {
      subscription.close();
      container.dispose();
      service.dispose();
      unawaited(snapshots.close());
    });

    snapshots.add(_snapshot(_origin));
    await container.read(liveGpsSnapshotProvider.future);
    final controller = container.read(activeRouteProvider.notifier);
    await controller.setDestination(_destination, 'Destino');
    expect(service.calls, 1);
    expect(controller.state.route, isNotNull);

    snapshots.add(_snapshot(const LatLng(4.8050, -75.6940)));
    await Future<void>.delayed(const Duration(milliseconds: 40));

    expect(service.calls, 2);
    expect(controller.state.route, isNotNull);
    expect(controller.state.isOffRoute, isFalse);
  });

  test('no recalcula antes de confirmar el desvío', () async {
    final snapshots = StreamController<LiveGpsSnapshot>.broadcast();
    final service = _FakeRouteService(_route());
    final container = ProviderContainer(
      overrides: [
        liveGpsSnapshotProvider.overrideWith((ref) => snapshots.stream),
        osmRoutingServiceProvider.overrideWithValue(service),
        activeRouteProvider.overrideWith((ref) {
          final controller = ActiveRouteController(
            ref,
            service,
            deviationConfirmation: const Duration(seconds: 30),
            recalculationCooldown: Duration.zero,
          );
          ref.listen<AsyncValue<LiveGpsSnapshot>>(liveGpsSnapshotProvider, (
            _,
            next,
          ) {
            unawaited(controller.evaluateSnapshot(next.asData?.value));
          });
          return controller;
        }),
      ],
    );
    final subscription = container.listen(activeRouteProvider, (_, _) {});
    addTearDown(() {
      subscription.close();
      container.dispose();
      service.dispose();
      unawaited(snapshots.close());
    });

    snapshots.add(_snapshot(_origin));
    await container.read(liveGpsSnapshotProvider.future);
    final controller = container.read(activeRouteProvider.notifier);
    await controller.setDestination(_destination, 'Destino');

    snapshots.add(_snapshot(const LatLng(4.8050, -75.6940)));
    await Future<void>.delayed(const Duration(milliseconds: 40));

    expect(service.calls, 1);
    expect(controller.state.isOffRoute, isTrue);
  });
}
