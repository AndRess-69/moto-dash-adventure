import 'package:moto_dash_adventure/services/interfaces/orientation_service.dart';

/// Web y Windows no requieren bloqueo nativo de orientación.
class NoopOrientationService implements OrientationService {
  const NoopOrientationService();

  @override
  Future<void> lockLandscape() async {}

  @override
  Future<void> unlock() async {}
}
