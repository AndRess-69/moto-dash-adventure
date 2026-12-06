import 'dart:async';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import '../../core/policies/gps_policies.dart';
import '../../data/device/android_device_bridge.dart';
import '../../data/device/live_gps_telemetry.dart';
import '../../data/device/osm_routing_service.dart';
import '../../domain/models/gear_estimate.dart';
import '../../domain/models/navigation_guide.dart';
import '../../domain/models/ride_telemetry.dart';
import '../../domain/models/service_state.dart';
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
  const ActiveRouteState({this.route, this.isLoading = false, this.error});
  final ActiveNavigationRoute? route;
  final bool isLoading;
  final String? error;
}

class ActiveRouteController extends StateNotifier<ActiveRouteState> {
  ActiveRouteController(this._ref, this._routingService)
    : super(const ActiveRouteState());
  final Ref _ref;
  final OsmRoutingService _routingService;
  Future<void> setDestination(LatLng destination, String label) async {
    final snapshot = _ref.read(liveGpsSnapshotProvider).asData?.value;
    final origin = snapshot?.currentLatLng;
    if (snapshot == null ||
        snapshot.status != ServiceStatus.ready ||
        origin == null ||
        !GpsPolicies.isFresh(snapshot.lastPositionAge) ||
        !GpsPolicies.hasAcceptableAccuracy(
          snapshot.accuracyMeters,
          GpsPolicies.navigationMaxAccuracyMeters,
        )) {
      state = const ActiveRouteState(
        error: 'Se necesita una posición GPS válida para calcular la ruta.',
      );
      return;
    }
    state = ActiveRouteState(isLoading: true);
    try {
      final route = await _routingService.fetchRoute(
        origin,
        destination,
        destinationLabel: label,
      );
      state = ActiveRouteState(route: route);
    } catch (error) {
      state = ActiveRouteState(
        error: 'No se pudo calcular la ruta por carretera: $error',
      );
    }
  }

  void clearRoute() {
    state = const ActiveRouteState();
  }
}

final osmRoutingServiceProvider = Provider<OsmRoutingService>((ref) {
  final service = OsmRoutingService();
  ref.onDispose(service.dispose);
  return service;
});
final activeRouteProvider =
    StateNotifierProvider<ActiveRouteController, ActiveRouteState>(
      (ref) => ActiveRouteController(ref, ref.watch(osmRoutingServiceProvider)),
    );
final navigationGuideProvider = Provider<NavigationGuide>((ref) {
  final route = ref.watch(activeRouteProvider).route;
  final position = ref
      .watch(liveGpsSnapshotProvider)
      .asData
      ?.value
      .currentLatLng;
  if (route == null || position == null) {
    return const NavigationGuide(
      instruction: 'Sin ruta activa',
      roadName: '',
      distanceToManeuverM: 0,
      remainingKm: 0,
      maneuver: ManeuverType.straight,
    );
  }
  return OsmRoutingService.guideForPosition(route, position);
});
typedef MapTileProviderFactory = TileProvider Function();

final mapTileProviderFactoryProvider = Provider<MapTileProviderFactory>((ref) {
  return () => NetworkTileProvider(
    headers: <String, String>{
      'User-Agent': 'MotoDashAdventure/0.1 (Android motorcycle dashboard)',
    },
  );
});
// Coordenada neutral para inicializar la cámara; jamás se dibuja como posición del usuario.
final activeMapPositionProvider = Provider<LatLng>(
  (ref) =>
      ref.watch(liveGpsSnapshotProvider).asData?.value.currentLatLng ??
      const LatLng(0, 0),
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
final gearEstimatorProvider = Provider<GearEstimator>(
  (ref) => GearEstimator(hysteresisKmh: GpsPolicies.gearHysteresisKmh),
);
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
final batteryLevelProvider = FutureProvider<int?>(
  (ref) async => AndroidDeviceBridge.getBatteryLevel(),
);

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
  NotificationSafetyController(Stream<LiveGpsSnapshot> source)
    : super(const NotificationSafetyState()) {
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
      return NotificationSafetyController(tracker.stream);
    });
