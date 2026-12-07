import '../../domain/models/service_state.dart';
import '../../services/interfaces/bluetooth_service.dart';

class UnavailableBluetoothService implements BluetoothService {
  static const _state = ServiceState<BluetoothSnapshot>(
    status: ServiceStatus.unavailable,
    message: 'Bluetooth no disponible en esta plataforma',
  );
  @override
  Stream<ServiceState<BluetoothSnapshot>> get statusStream =>
      Stream.value(_state);
  @override
  Future<ServiceState<BluetoothSnapshot>> refresh() async => _state;
  @override
  Future<bool> requestPermission() async => false;
  @override
  Future<void> openBluetoothSettings() async {}
  @override
  Future<void> openAppSettings() async {}
  @override
  Future<void> dispose() async {}
}
