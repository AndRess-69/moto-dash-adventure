import 'dart:async';

import 'package:latlong2/latlong.dart';

import '../../core/policies/gps_policies.dart';
import '../../domain/models/engine_rpm.dart';
import '../../domain/models/gps_position.dart';
import '../../domain/models/ride_telemetry.dart';
import '../../domain/models/service_state.dart';
import '../../domain/models/tachometer_zone.dart';
import '../../domain/models/vehicle_speed.dart';
import '../../services/interfaces/gps_service.dart';

/// Instantánea completa de viaje calculada a partir del GPS real.
class LiveGpsSnapshot {
  const LiveGpsSnapshot({
    required this.telemetry,
    required this.status,
    required this.statusMessage,
    this.currentLatLng,
    this.headingDeg,
    this.accuracyMeters,
    this.lastPositionAge,
    this.trail = const [],
  });

  final RideTelemetry telemetry;
  final ServiceStatus status;
  final String statusMessage;
  final LatLng? currentLatLng;
  final double? headingDeg;
  final double? accuracyMeters;

  /// Antigüedad monotónica de la última posición recibida.
  final Duration? lastPositionAge;
  final List<LatLng> trail;
}

/// Convierte un stream real de [GpsService] en telemetría de viaje y rastro
/// para el mapa, filtrando ruido estacionario del GPS.
class LiveGpsTelemetryTracker {
  LiveGpsTelemetryTracker(this._gpsService, {Duration Function()? monotonicNow})
    : _monotonicNow = monotonicNow ?? _defaultMonotonicNow;

  static final Stopwatch _processClock = Stopwatch()..start();

  static Duration _defaultMonotonicNow() => _processClock.elapsed;

  final GpsService _gpsService;
  final Duration Function() _monotonicNow;
  static const _distanceCalc = Distance();

  StreamSubscription<GpsPosition>? _gpsSub;
  Timer? _clockTimer;
  final _controller = StreamController<LiveGpsSnapshot>.broadcast();

  Duration? _startedAtElapsed;
  int _startId = 0;
  GpsPosition? _lastAcceptedPoint;
  double _distanceKm = 0.0;
  double _maxKmh = 0.0;
  double _speedSum = 0.0;
  int _samples = 0;
  double _currentKmh = 0.0;
  LatLng? _currentLatLng;
  double? _headingDeg;
  double? _accuracyMeters;
  Duration? _lastPositionElapsed;
  Duration? _lastAcceptedElapsed;
  final List<LatLng> _trail = <LatLng>[];
  ServiceStatus _status = ServiceStatus.connecting;
  String _statusMessage = 'Iniciando GPS...';
  bool _suspended = false;

  Stream<LiveGpsSnapshot> get stream => _controller.stream;

  LiveGpsSnapshot get currentSnapshot => _buildSnapshot();

  Future<void> start() async {
    final startId = ++_startId;
    _suspended = false;
    _startedAtElapsed ??= _monotonicNow();
    _status = ServiceStatus.connecting;
    _statusMessage = 'Conectando GPS...';
    _emit();

    await _gpsSub?.cancel();
    _gpsSub = null;
    _gpsSub = _gpsService.positionStream.listen(
      _onPosition,
      onError: (Object error) {
        _markInterrupted('Error GPS: $error', status: ServiceStatus.error);
      },
      onDone: () {
        _markInterrupted('GPS interrumpido');
      },
    );

    _clockTimer?.cancel();
    _clockTimer = Timer.periodic(GpsPolicies.telemetryEmitInterval, (_) {
      final age = _positionAge;
      if (age != null &&
          age >= GpsPolicies.staleTelemetryMaxAge &&
          _status == ServiceStatus.ready) {
        _status = ServiceStatus.unavailable;
        _statusMessage = 'Señal GPS desactualizada';
        _currentKmh = 0.0;
      }
      _emit();
    });

    final result = await _gpsService.start();
    if (_suspended || startId != _startId || _controller.isClosed) {
      _emit();
      return;
    }
    if (_status == ServiceStatus.ready && _lastPositionElapsed != null) {
      return;
    }
    _status = result.status;
    _statusMessage =
        result.message ?? (result.isReady ? 'GPS activo' : 'Sin GPS');
    if (result.data != null) {
      _onPosition(result.data!);
    } else {
      _emit();
    }
  }

  /// Invalida la posición actual y corta la entrada de datos al suspender la
  /// app. Las posiciones que lleguen tarde se ignoran hasta reanudar.
  void markInterrupted([String message = 'GPS suspendido']) {
    _startId++;
    _suspended = true;
    _clockTimer?.cancel();
    _clockTimer = null;
    unawaited(_gpsSub?.cancel());
    _gpsSub = null;
    unawaited(_gpsService.stop());
    _markInterrupted(message);
  }

  /// Vuelve a abrir el stream tras reanudar la app. La posición anterior no se
  /// reutiliza hasta recibir una nueva lectura.
  Future<void> restartAfterResume() async {
    _markInterrupted('Reconectando GPS...', status: ServiceStatus.connecting);
    await start();
  }

  void resetTrip() {
    _startedAtElapsed = _monotonicNow();
    _distanceKm = 0.0;
    _maxKmh = 0.0;
    _speedSum = 0.0;
    _samples = 0;
    _currentKmh = 0.0;
    _lastAcceptedPoint = null;
    _lastAcceptedElapsed = null;
    _trail.clear();
    if (_currentLatLng != null) {
      _trail.add(_currentLatLng!);
    }
    _emit();
  }

  void _onPosition(GpsPosition position) {
    if (_suspended) return;
    final validCoordinates =
        position.latitude.isFinite &&
        position.longitude.isFinite &&
        position.latitude >= -90 &&
        position.latitude <= 90 &&
        position.longitude >= -180 &&
        position.longitude <= 180 &&
        !(position.latitude == 0 && position.longitude == 0);
    if (!validCoordinates) {
      _status = ServiceStatus.connecting;
      _statusMessage = 'Esperando señal GPS válida...';
      _emit();
      return;
    }

    final now = _monotonicNow();
    final point = LatLng(position.latitude, position.longitude);
    _currentLatLng = point;
    _headingDeg = position.heading;
    _accuracyMeters = position.accuracy;
    _lastPositionElapsed = now;
    _status = ServiceStatus.ready;
    _statusMessage = 'GPS activo (±${position.accuracy.round()} m)';

    // Ruido típico de GPS parado es < 1.5 km/h.
    var kmh = position.speedKmh ?? 0.0;
    if (kmh < GpsPolicies.stopNoiseMaxSpeedKmh) {
      kmh = 0.0;
    }

    final previous = _lastAcceptedPoint;
    if (previous != null) {
      final deltaMeters = _distanceCalc.as(
        LengthUnit.Meter,
        LatLng(previous.latitude, previous.longitude),
        point,
      );
      final elapsedSec = _lastAcceptedElapsed == null
          ? 0.0
          : (now - _lastAcceptedElapsed!).inMilliseconds / 1000.0;

      // Filtrar saltos irreales o deriva cuando la precisión es muy baja.
      final goodAccuracy =
          position.accuracy <= GpsPolicies.trailMaxAccuracyMeters;
      if (goodAccuracy && deltaMeters >= GpsPolicies.trailMinDistanceMeters) {
        _distanceKm += deltaMeters / 1000.0;
        _lastAcceptedPoint = position;
        _lastAcceptedElapsed = now;
        _appendTrail(point);
        if (position.speedMps == null && elapsedSec > 0.2) {
          final derived = (deltaMeters / elapsedSec) * 3.6;
          kmh = derived < GpsPolicies.stopNoiseMaxSpeedKmh
              ? 0.0
              : derived.clamp(0.0, GpsPolicies.maxDerivedSpeedKmh);
        }
      }
    } else {
      _lastAcceptedPoint = position;
      _lastAcceptedElapsed = now;
      _appendTrail(point);
    }

    _currentKmh = kmh;
    if (kmh > _maxKmh) _maxKmh = kmh;
    _speedSum += kmh;
    _samples++;
    _emit();
  }

  void _markInterrupted(
    String message, {
    ServiceStatus status = ServiceStatus.unavailable,
  }) {
    _lastPositionElapsed = null;
    _lastAcceptedElapsed = null;
    _lastAcceptedPoint = null;
    _currentKmh = 0.0;
    _accuracyMeters = null;
    _status = status;
    _statusMessage = message;
    _emit();
  }

  Duration? get _positionAge => _ageSince(_lastPositionElapsed);

  Duration? _ageSince(Duration? start) {
    if (start == null) return null;
    final age = _monotonicNow() - start;
    return age.isNegative ? Duration.zero : age;
  }

  void _appendTrail(LatLng point) {
    if (_trail.length > 800) {
      _trail.removeAt(0);
    }
    _trail.add(point);
  }

  LiveGpsSnapshot _buildSnapshot() {
    final elapsed = _ageSince(_startedAtElapsed) ?? Duration.zero;
    final avg = _samples == 0 ? 0.0 : _speedSum / _samples;
    final rpm = TachometerZone.virtualRpmForSpeed(_currentKmh);

    return LiveGpsSnapshot(
      telemetry: RideTelemetry(
        speed: VehicleSpeed(value: _currentKmh),
        rpm: EngineRpm(value: rpm, max: TachometerZone.maxVirtualRpm),
        zone: TachometerZone.forSpeed(_currentKmh),
        distanceKm: _distanceKm,
        averageKmh: avg,
        maxKmh: _maxKmh,
        elapsed: elapsed,
      ),
      status: _status,
      statusMessage: _statusMessage,
      currentLatLng: _currentLatLng,
      headingDeg: _headingDeg,
      accuracyMeters: _accuracyMeters,
      lastPositionAge: _positionAge,
      trail: List<LatLng>.unmodifiable(_trail),
    );
  }

  void _emit() {
    if (!_controller.isClosed) {
      _controller.add(_buildSnapshot());
    }
  }

  Future<void> dispose() async {
    _clockTimer?.cancel();
    await _gpsSub?.cancel();
    await _gpsService.stop();
    await _controller.close();
  }
}
