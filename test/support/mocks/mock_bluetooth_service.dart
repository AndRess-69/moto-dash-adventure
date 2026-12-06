import 'dart:async';

import 'package:moto_dash_adventure/domain/models/service_state.dart';
import 'package:moto_dash_adventure/services/interfaces/bluetooth_service.dart';

/// Sin integración Bluetooth en Web/escritorio.
///
/// No simula dispositivos ni conexiones: expone el estado no disponible para
/// no presentar un intercomunicador falso como conectado.
class MockBluetoothService implements BluetoothService {
  MockBluetoothService() {
    _controller = StreamController<ServiceState<BluetoothSnapshot>>.broadcast(
      onListen: () => _controller.add(_state),
    );
  }

  late final StreamController<ServiceState<BluetoothSnapshot>> _controller;

  static const _snapshot = BluetoothSnapshot(
    supported: false,
    enabled: false,
    permissionGranted: false,
    canRequestPermission: false,
    message: 'Bluetooth nativo disponible solo en Android.',
  );

  static const _state = ServiceState<BluetoothSnapshot>(
    status: ServiceStatus.unavailable,
    data: _snapshot,
    message: 'Bluetooth nativo disponible solo en Android.',
  );

  @override
  Stream<ServiceState<BluetoothSnapshot>> get statusStream async* {
    yield _state;
    yield* _controller.stream;
  }

  @override
  Future<ServiceState<BluetoothSnapshot>> refresh() async => _state;

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<void> openBluetoothSettings() async {}

  @override
  Future<void> openAppSettings() async {}

  @override
  Future<void> dispose() => _controller.close();
}
