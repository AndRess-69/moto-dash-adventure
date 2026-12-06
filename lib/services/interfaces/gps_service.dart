import '../../domain/models/gps_position.dart';
import '../../domain/models/service_state.dart';

abstract class GpsService {
  Stream<GpsPosition> get positionStream;

  Future<ServiceState<GpsPosition>> start();

  Future<void> stop();
}
