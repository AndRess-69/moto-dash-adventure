import 'dart:async';

import 'package:moto_dash_adventure/domain/models/gps_position.dart';
import 'package:moto_dash_adventure/domain/models/service_state.dart';
import 'package:moto_dash_adventure/services/interfaces/gps_service.dart';

/// MOCK: genera posiciones simuladas. No representa datos GPS reales.
class MockGpsService implements GpsService {
  MockGpsService({this.interval = const Duration(seconds: 1)});

  final Duration interval;
  final _controller = StreamController<GpsPosition>.broadcast();
  Timer? _timer;
  double _step = 0;

  static const _baseLatitude = 4.8143;
  static const _baseLongitude = -75.6946;

  @override
  Stream<GpsPosition> get positionStream => _controller.stream;

  @override
  Future<ServiceState<GpsPosition>> start() async {
    _timer?.cancel();
    _timer = Timer.periodic(interval, (_) {
      _step += 0.0001;
      final position = GpsPosition(
        latitude: _baseLatitude + _step,
        longitude: _baseLongitude + _step,
        accuracy: 5.0,
        timestamp: DateTime.now(),
      );
      _controller.add(position);
    });

    return const ServiceState(
      status: ServiceStatus.ready,
      message: 'MOCK GPS activo (datos simulados)',
    );
  }

  @override
  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
  }
}
