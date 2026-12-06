import 'dart:async';

import 'package:latlong2/latlong.dart';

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
    this.lastPositionAt,
    this.trail = const [],
  });

  final RideTelemetry telemetry;
  final ServiceStatus status;
  final String statusMessage;
  final LatLng? currentLatLng;
  final double? headingDeg;
  final double? accuracyMeters;
  final DateTime? lastPositionAt;
  final List<LatLng> trail;
}

/// Convierte un stream real de [GpsService] en telemetría de viaje y rastro
/// para el mapa, filtrando ruido estacionario del GPS.
class LiveGpsTelemetryTracker {
  LiveGpsTelemetryTracker(this._gpsService);

  final GpsService _gpsService;
  static const _distanceCalc = Distance();

  StreamSubscription<GpsPosition>? _gpsSub;
  Timer? _clockTimer;
  final _controller = StreamController<LiveGpsSnapshot>.broadcast();

  DateTime? _startedAt;
  GpsPosition? _lastAcceptedPoint;
  double _distanceKm = 0.0;
  double _maxKmh = 0.0;
  double _speedSum = 0.0;
  int _samples = 0;
  double _currentKmh = 0.0;
  LatLng? _currentLatLng;
  double? _headingDeg;
  double? _accuracyMeters;
  DateTime? _lastPositionAt;
  final List<LatLng> _trail = <LatLng>[];
  ServiceStatus _status = ServiceStatus.connecting;
  String _statusMessage = 'Iniciando GPS...';

  Stream<LiveGpsSnapshot> get stream => _controller.stream;

  LiveGpsSnapshot get currentSnapshot => _buildSnapshot();

  Future<void> start() async {
    _startedAt ??= DateTime.now();
    _status = ServiceStatus.connecting;
    _statusMessage = 'Conectando GPS...';
    _emit();

    _gpsSub?.cancel();
    _gpsSub = _gpsService.positionStream.listen(
      _onPosition,
      onError: (Object error) {
        _status = ServiceStatus.error;
        _statusMessage = 'Error GPS: $error';
        _emit();
      },
    );

    _clockTimer?.cancel();
    _clockTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (_lastPositionAt != null && DateTime.now().difference(_lastPositionAt!) > const Duration(seconds: 3)) {
        _status = ServiceStatus.unavailable;
        _statusMessage = 'Señal GPS desactualizada';
      }
      _emit();
    });

    final result = await _gpsService.start();
    _status = result.status;
    _statusMessage =
        result.message ?? (result.isReady ? 'GPS activo' : 'Sin GPS');
    if (result.data != null) {
      _onPosition(result.data!);
    } else {
      _emit();
    }
  }

  void resetTrip() {
    _startedAt = DateTime.now();
    _distanceKm = 0.0;
    _maxKmh = 0.0;
    _speedSum = 0.0;
    _samples = 0;
    _lastAcceptedPoint = null;
    _trail.clear();
    if (_currentLatLng != null) {
      _trail.add(_currentLatLng!);
    }
    _emit();
  }

  void _onPosition(GpsPosition position) {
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

    final point = LatLng(position.latitude, position.longitude);
    _currentLatLng = point;
    _headingDeg = position.heading;
    _accuracyMeters = position.accuracy;
    _lastPositionAt = position.timestamp;
    _status = ServiceStatus.ready;
    _statusMessage = 'GPS activo (±${position.accuracy.round()} m)';

    // Ruido típico de GPS parado es < 1.5 km/h.
    var kmh = position.speedKmh ?? 0.0;
    if (kmh < 1.5) {
      kmh = 0.0;
    }

    final previous = _lastAcceptedPoint;
    if (previous != null) {
      final deltaMeters = _distanceCalc.as(
        LengthUnit.Meter,
        LatLng(previous.latitude, previous.longitude),
        point,
      );
      final elapsedSec =
          position.timestamp.difference(previous.timestamp).inMilliseconds /
          1000.0;

      // Filtrar saltos irreales o deriva cuando la precisión es muy baja.
      final goodAccuracy = position.accuracy <= 45.0;
      if (goodAccuracy && deltaMeters >= 2.5) {
        _distanceKm += deltaMeters / 1000.0;
        _lastAcceptedPoint = position;
        _appendTrail(point);
        if (position.speedMps == null && elapsedSec > 0.2) {
          final derived = (deltaMeters / elapsedSec) * 3.6;
          kmh = derived < 1.5 ? 0.0 : derived.clamp(0.0, 220.0);
        }
      }
    } else {
      _lastAcceptedPoint = position;
      _appendTrail(point);
    }

    _currentKmh = kmh;
    if (kmh > _maxKmh) _maxKmh = kmh;
    _speedSum += kmh;
    _samples++;
    _emit();
  }

  void _appendTrail(LatLng point) {
    if (_trail.length > 800) {
      _trail.removeAt(0);
    }
    _trail.add(point);
  }

  LiveGpsSnapshot _buildSnapshot() {
    final elapsed = _startedAt == null
        ? Duration.zero
        : DateTime.now().difference(_startedAt!);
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
      lastPositionAt: _lastPositionAt,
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
