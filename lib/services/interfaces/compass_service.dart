import '../../domain/models/compass_reading.dart';

abstract class CompassService {
  Stream<CompassReading> get readings;
}
