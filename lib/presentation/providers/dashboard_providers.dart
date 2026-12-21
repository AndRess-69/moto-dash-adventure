import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import '../../core/policies/gps_policies.dart';
import '../../data/device/android_device_bridge.dart';
import '../../data/device/live_gps_telemetry.dart';
import '../../data/device/osm_routing_service.dart';
import '../../domain/models/gear_estimate.dart';
import '../../domain/models/navigation_guide.dart';
import '../../domain/models/ride_telemetry.dart';
import '../../domain/models/route_progress.dart';
import '../../domain/models/service_state.dart';
import '../../domain/navigation/route_geometry.dart';
import 'service_providers.dart';
import 'settings_providers.dart';

enum TelemetryMode { live }

// La aplicación siempre arranca con GPS real; no existe modo de simulación.
final telemetryModeProvider = StateProvider<TelemetryMode>(
  (ref) => TelemetryMode.live,
);
final liveGpsTrackerProvider = Provider<LiveGpsTelemetryTracker>((ref) {
  final tracker = LiveGpsTelemetryTracker(ref.watch(gpsServiceProvider));
  unawaited(tracker.start());
  ref.onDispose(() => unawaited(tracker.dispose()));
  return tracker;
});
final liveGpsSnapshotProvider = StreamProvider<LiveGpsSnapshot>((ref) {
  final tracker = ref.watch(liveGpsTrackerProvider);
  return Stream<LiveGpsSnapshot>.multi((controller) {
    controller.add(tracker.currentSnapshot);
    final sub = tracker.stream.listen(
      controller.add,
      onError: controller.addError,
    );
    controller.onCancel = sub.cancel;
  });
});
final rideTelemetryProvider = StreamProvider<RideTelemetry>((ref) {
  final tracker = ref.watch(liveGpsTrackerProvider);
  return Stream<RideTelemetry>.multi((controller) {
    final current = tracker.currentSnapshot;
    if (current.status == ServiceStatus.ready &&
        current.currentLatLng != null) {
      controller.add(current.telemetry);
    }
    final sub = tracker.stream
        .where(
          (s) => s.status == ServiceStatus.ready && s.currentLatLng != null,
        )
        .map((s) => s.telemetry)
        .listen(controller.add, onError: controller.addError);
    controller.onCancel = sub.cancel;
  });
});
final clockProvider = StreamProvider<DateTime>((ref) async* {
  while (true) {
    yield DateTime.now();
    await Future<void>.delayed(const Duration(seconds: 1));
  }
});

class ActiveRouteState {
  const ActiveRouteState({
    this.route,
    this.isLoading = false,
    this.isRecalculating = false,
    this.isOffRoute = false,
    this.error,
  });
  final ActiveNavigationRoute? route;
  final bool isLoading;
  final bool isRecalculating;
  final bool isOffRoute;
  final String? error;

  ActiveRouteState copyWith({
    bool? isLoading,
    bool? isRecalculating,
    bool? isOffRoute,
    String? error,
    bool clearError = false,
  }) => ActiveRouteState(
    route: route,
    isLoading: isLoading ?? this.isLoading,
    isRecalculating: isRecalculating ?? this.isRecalculating,
    isOffRoute: isOffRoute ?? this.isOffRoute,
    error: clearError ? null : (error ?? this.error),
  );
}

class ActiveRouteController extends StateNotifier<ActiveRouteState> {
  ActiveRouteController(
    this._ref,
    this._routingService, {
    DateTime Function()? now,
    this.deviationConfirmation = const Duration(seconds: 8),
    this.recalculationCooldown = const Duration(seconds: 20),
    this.offRouteThresholdMeters = 55,
  }) : _now = now ?? DateTime.now,
       super(const ActiveRouteState());
  final Ref _ref;
  final OsmRoutingService _routingService;
  final DateTime Function() _now;
  final Duration deviationConfirmation;
  final Duration recalculationCooldown;
  final double offRouteThresholdMeters;
  static const _distanceCalc = Distance();

  int _requestId = 0;
  DateTime? _offRouteSince;
  DateTime? _lastRecalculationAt;

  Future<void> setDestination(
    LatLng destination,
    String label, {
    String subtitle = '',
    List<RouteWaypoint> stops = const [],
  }) async {
    final snapshot = _ref.read(liveGpsSnapshotProvider).asData?.value;
    final origin = _validOrigin(snapshot);
    if (origin == null) {
      state = const ActiveRouteState(
        error: 'Se necesita una posición GPS válida para calcular la ruta.',
      );
      return;
    }
    final requestId = ++_requestId;
    state = const ActiveRouteState(isLoading: true);
    try {
      final route = await _routingService.fetchRoute(
        origin,
        destination,
        destinationLabel: label,
        destinationSubtitle: subtitle,
        stops: stops,
      );
      if (!mounted || requestId != _requestId) return;
      _offRouteSince = null;
      _lastRecalculationAt = null;
      state = ActiveRouteState(route: route);
    } catch (error) {
      if (!mounted || requestId != _requestId) return;
      state = ActiveRouteState(
        error: 'No se pudo calcular la ruta por carretera: $error',
      );
    }
  }

  /// Evalúa si la posición actual se alejó de la ruta y, tras confirmar la
  /// desviación, solicita un recálculo conservando la ruta anterior mientras
  /// llega la respuesta.
  Future<void> evaluateSnapshot(LiveGpsSnapshot? snapshot) async {
    final route = state.route;
    if (route == null) {
      _resetDeviation();
      return;
    }
    final position = _validOrigin(snapshot);
    if (position == null) {
      _resetDeviation();
      return;
    }
    final distance = distanceToRouteMeters(route, position);
    if (distance <= offRouteThresholdMeters) {
      _resetDeviation();
      return;
    }

    final now = _now();
    _offRouteSince ??= now;
    if (!state.isOffRoute) {
      state = state.copyWith(isOffRoute: true, clearError: true);
    }
    if (now.difference(_offRouteSince!) < deviationConfirmation) return;
    if (state.isRecalculating) return;
    final last = _lastRecalculationAt;
    if (last != null && now.difference(last) < recalculationCooldown) return;
    await _recalculate(position, route);
  }

  /// Fuerza un recálculo manual desde la posición actual, útil para el botón
  /// de la pantalla de mapa.
  Future<void> recalculateNow() async {
    final route = state.route;
    final snapshot = _ref.read(liveGpsSnapshotProvider).asData?.value;
    final origin = _validOrigin(snapshot);
    if (route == null) return;
    if (origin == null) {
      state = state.copyWith(
        error: 'Se necesita una posición GPS válida para recalcular la ruta.',
      );
      return;
    }
    await _recalculate(origin, route);
  }

  Future<void> _recalculate(
    LatLng origin,
    ActiveNavigationRoute previousRoute,
  ) async {
    final requestId = ++_requestId;
    _lastRecalculationAt = _now();
    state = state.copyWith(isRecalculating: true, clearError: true);
    try {
      final route = await _routingService.fetchRoute(
        origin,
        previousRoute.destination,
        destinationLabel: previousRoute.destinationLabel,
        destinationSubtitle: previousRoute.destinationSubtitle,
        stops: previousRoute.stops,
      );
      if (!mounted || requestId != _requestId) return;
      _offRouteSince = null;
      state = ActiveRouteState(route: route);
    } catch (error) {
      if (!mounted || requestId != _requestId) return;
      state = state.copyWith(
        isRecalculating: false,
        error: 'No se pudo recalcular la ruta: $error',
      );
    }
  }

  void clearRoute() {
    _requestId++;
    _resetDeviation();
    state = const ActiveRouteState();
  }

  LatLng? _validOrigin(LiveGpsSnapshot? snapshot) {
    final origin = snapshot?.currentLatLng;
    if (snapshot == null ||
        snapshot.status != ServiceStatus.ready ||
        origin == null ||
        !GpsPolicies.isFresh(snapshot.lastPositionAge) ||
        !GpsPolicies.hasAcceptableAccuracy(
          snapshot.accuracyMeters,
          GpsPolicies.navigationMaxAccuracyMeters,
        )) {
      return null;
    }
    return origin;
  }

  void _resetDeviation() {
    _offRouteSince = null;
    if (state.isOffRoute) {
      state = state.copyWith(isOffRoute: false);
    }
  }

  /// Distancia mínima aproximada (metros) entre [position] y la polilínea de la
  /// ruta. Usa una proyección local, suficiente para umbrales de desvío.
  static double distanceToRouteMeters(
    ActiveNavigationRoute route,
    LatLng position,
  ) {
    final polyline = route.polyline;
    if (polyline.isEmpty) {
      return _distanceCalc.as(LengthUnit.Meter, position, route.destination);
    }
    if (polyline.length == 1) {
      return _distanceCalc.as(LengthUnit.Meter, position, polyline.first);
    }

    final metersPerDegreeLat = 111320.0;
    final metersPerDegreeLon =
        metersPerDegreeLat * math.cos(position.latitude * math.pi / 180).abs();
    var best = double.infinity;

    double x(LatLng point) =>
        (point.longitude - position.longitude) * metersPerDegreeLon;
    double y(LatLng point) =>
        (point.latitude - position.latitude) * metersPerDegreeLat;

    for (var i = 0; i < polyline.length - 1; i++) {
      final ax = x(polyline[i]);
      final ay = y(polyline[i]);
      final bx = x(polyline[i + 1]);
      final by = y(polyline[i + 1]);
      final dx = bx - ax;
      final dy = by - ay;
      final lengthSquared = dx * dx + dy * dy;
      final t = lengthSquared == 0
          ? 0.0
          : ((-ax * dx) + (-ay * dy)) / lengthSquared;
      final clamped = t.clamp(0.0, 1.0);
      final px = ax + clamped * dx;
      final py = ay + clamped * dy;
      final distance = math.sqrt(px * px + py * py);
      if (distance < best) best = distance;
    }
    return best;
  }
}

final osmRoutingServiceProvider = Provider<OsmRoutingService>((ref) {
  final service = OsmRoutingService();
  ref.onDispose(service.dispose);
  return service;
});
final activeRouteProvider =
    StateNotifierProvider<ActiveRouteController, ActiveRouteState>((ref) {
      final controller = ActiveRouteController(
        ref,
        ref.watch(osmRoutingServiceProvider),
      );
      ref.listen<AsyncValue<LiveGpsSnapshot>>(liveGpsSnapshotProvider, (
        _,
        next,
      ) {
        unawaited(controller.evaluateSnapshot(next.asData?.value));
      });
      return controller;
    });
final routeProgressProvider = Provider<RouteProgress?>((ref) {
  final route = ref.watch(activeRouteProvider).route;
  final position = ref
      .watch(liveGpsSnapshotProvider)
      .asData
      ?.value
      .currentLatLng;
  if (route == null || position == null) return null;
  return RouteGeometry.progress(route, position);
});
final navigationGuideProvider = Provider<NavigationGuide>((ref) {
  final route = ref.watch(activeRouteProvider).route;
  final progress = ref.watch(routeProgressProvider);
  if (route == null || progress == null) {
    return const NavigationGuide(
      instruction: 'Sin ruta activa',
      roadName: '',
      distanceToManeuverM: 0,
      remainingKm: 0,
      maneuver: ManeuverType.straight,
    );
  }
  return NavigationGuide(
    instruction: progress.nextInstruction,
    roadName: progress.nextRoadName.isEmpty
        ? route.destinationLabel
        : progress.nextRoadName,
    distanceToManeuverM: progress.distanceToNextStepM,
    remainingKm: progress.remainingKm,
    maneuver: progress.nextManeuver,
  );
});
// Centro neutro de vista mundial cuando todavía no hay GPS. No representa ni
// se dibuja como posición del usuario y evita arrancar el mapa en (0, 0).
const kNeutralMapCenter = LatLng(20.0, 0.0);

final activeMapPositionProvider = Provider<LatLng?>(
  (ref) => ref.watch(liveGpsSnapshotProvider).asData?.value.currentLatLng,
);
final activeMapTrailProvider = Provider<List<LatLng>>(
  (ref) => ref.watch(liveGpsSnapshotProvider).asData?.value.trail ?? const [],
);
final gpsConnectedProvider = Provider<bool>((ref) {
  final snapshot = ref.watch(liveGpsSnapshotProvider).asData?.value;
  return snapshot?.status == ServiceStatus.ready &&
      snapshot?.currentLatLng != null &&
      GpsPolicies.isFresh(snapshot?.lastPositionAge);
});
final bluetoothConnectedProvider = Provider<bool>(
  (ref) => ref.watch(bluetoothSnapshotProvider)?.audioConnected ?? false,
);
final gearEstimatorProvider = Provider<GearEstimator>((ref) {
  final profile = ref.watch(activeMotorcycleProfileProvider);
  return GearEstimator(
    boundariesKmh: profile.gearBoundariesKmh,
    hysteresisKmh: GpsPolicies.gearHysteresisKmh,
  );
});
final gearEstimateProvider = Provider<GearEstimate>((ref) {
  final enabled = ref.watch(
    appSettingsProvider.select((s) => s.showGearEstimate),
  );
  final snapshot = ref.watch(liveGpsSnapshotProvider).asData?.value;
  final valid =
      snapshot != null &&
      snapshot.status == ServiceStatus.ready &&
      snapshot.currentLatLng != null &&
      GpsPolicies.isFresh(snapshot.lastPositionAge) &&
      GpsPolicies.hasAcceptableAccuracy(
        snapshot.accuracyMeters,
        GpsPolicies.gearMaxAccuracyMeters,
      );
  return ref
      .watch(gearEstimatorProvider)
      .update(
        enabled: enabled,
        gpsValid: valid,
        speedKmh: valid ? snapshot.telemetry.speed.kmh : null,
      );
});
typedef BatteryLevelReader = Future<int?> Function();

final batteryLevelReaderProvider = Provider<BatteryLevelReader>(
  (ref) => AndroidDeviceBridge.getBatteryLevel,
);

/// Intervalo de refresco del nivel de batería mostrado en la barra superior.
final batteryRefreshIntervalProvider = Provider<Duration>(
  (ref) => const Duration(minutes: 1),
);

/// Lee la batería de inmediato y la refresca periódicamente mientras haya
/// consumidores. El temporizador se cancela al liberar el provider.
final batteryLevelProvider = StreamProvider<int?>((ref) {
  final reader = ref.watch(batteryLevelReaderProvider);
  final interval = ref.watch(batteryRefreshIntervalProvider);
  final controller = StreamController<int?>();
  Timer? timer;

  Future<void> poll() async {
    try {
      final level = await reader();
      if (!controller.isClosed) controller.add(level);
    } on Object catch (error) {
      if (!controller.isClosed) controller.addError(error);
    }
  }

  unawaited(poll());
  timer = Timer.periodic(interval, (_) => unawaited(poll()));
  ref.onDispose(() {
    timer?.cancel();
    unawaited(controller.close());
  });
  return controller.stream;
});

class NotificationSafetyState {
  const NotificationSafetyState({
    this.actionsAllowed = false,
    this.reason = 'Esperando confirmación de parada',
  });
  final bool actionsAllowed;
  final String reason;
}

class NotificationSafetyController
    extends StateNotifier<NotificationSafetyState> {
  NotificationSafetyController(
    Stream<LiveGpsSnapshot> source, {
    LiveGpsSnapshot? initialSnapshot,
  }) : super(const NotificationSafetyState()) {
    final initial = initialSnapshot;
    if (initial != null) _evaluate(initial);
    _subscription = source.listen(
      _evaluate,
      onError: (_) => _lock('Error GPS'),
      onDone: () => _lock('GPS interrumpido'),
    );
    _freshnessTimer = Timer.periodic(GpsPolicies.freshnessCheckInterval, (_) {
      if (_lastSnapshot == null || !GpsPolicies.isFresh(_currentPositionAge)) {
        _lock('GPS desactualizado');
      }
    });
  }
  final Stopwatch _sinceSnapshot = Stopwatch()..start();
  StreamSubscription<LiveGpsSnapshot>? _subscription;
  Timer? _freshnessTimer;
  Timer? _stoppedTimer;
  LiveGpsSnapshot? _lastSnapshot;

  Duration? get _currentPositionAge {
    final age = _lastSnapshot?.lastPositionAge;
    if (age == null || age.isNegative) return null;
    return age + _sinceSnapshot.elapsed;
  }

  bool _hasSafeStop(LiveGpsSnapshot snapshot, Duration? age) {
    return snapshot.status == ServiceStatus.ready &&
        snapshot.currentLatLng != null &&
        GpsPolicies.isFresh(age) &&
        GpsPolicies.hasAcceptableAccuracy(
          snapshot.accuracyMeters,
          GpsPolicies.notificationMaxAccuracyMeters,
        ) &&
        snapshot.telemetry.speed.kmh <
            GpsPolicies.notificationStationaryMaxSpeedKmh;
  }

  void _lock(String reason) {
    _stoppedTimer?.cancel();
    _stoppedTimer = null;
    if (state.actionsAllowed || state.reason != reason) {
      state = NotificationSafetyState(reason: reason);
    }
  }

  void _evaluate(LiveGpsSnapshot snapshot) {
    _lastSnapshot = snapshot;
    _sinceSnapshot.reset();
    final age = _currentPositionAge;
    if (snapshot.status != ServiceStatus.ready ||
        snapshot.currentLatLng == null) {
      _lock('GPS sin señal reciente');
      return;
    }
    if (!GpsPolicies.isFresh(age)) {
      _lock('GPS desactualizado');
      return;
    }
    if (!GpsPolicies.hasAcceptableAccuracy(
      snapshot.accuracyMeters,
      GpsPolicies.notificationMaxAccuracyMeters,
    )) {
      _lock('Precisión GPS insuficiente');
      return;
    }
    if (snapshot.telemetry.speed.kmh >=
        GpsPolicies.notificationStationaryMaxSpeedKmh) {
      _lock('Acciones bloqueadas: vehículo en movimiento');
      return;
    }
    if (state.actionsAllowed) return;
    if (_stoppedTimer == null) {
      state = const NotificationSafetyState(reason: 'Confirmando parada…');
      _stoppedTimer = Timer(GpsPolicies.notificationStopConfirmation, () {
        final latest = _lastSnapshot;
        if (latest != null && _hasSafeStop(latest, _currentPositionAge)) {
          state = const NotificationSafetyState(
            actionsAllowed: true,
            reason: 'Moto detenida',
          );
        } else {
          _lock('No se pudo confirmar la parada');
        }
        _stoppedTimer = null;
      });
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _freshnessTimer?.cancel();
    _stoppedTimer?.cancel();
    super.dispose();
  }
}

final notificationSafetyProvider =
    StateNotifierProvider<
      NotificationSafetyController,
      NotificationSafetyState
    >((ref) {
      final tracker = ref.watch(liveGpsTrackerProvider);
      return NotificationSafetyController(
        tracker.stream,
        initialSnapshot: tracker.currentSnapshot,
      );
    });
