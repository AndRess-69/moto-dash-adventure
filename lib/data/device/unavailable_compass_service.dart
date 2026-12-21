import '../../domain/models/compass_reading.dart';
import '../../services/interfaces/compass_service.dart';

class UnavailableCompassService implements CompassService {
  const UnavailableCompassService();

  @override
  Stream<CompassReading> get readings =>
      Stream<CompassReading>.value(const CompassReading.unavailable());
}
