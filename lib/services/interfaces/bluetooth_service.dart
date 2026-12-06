import '../../domain/models/service_state.dart';

class BluetoothProfileInfo {
  const BluetoothProfileInfo({
    required this.id,
    required this.name,
    required this.connected,
  });

  final String id;
  final String name;
  final bool connected;
}

class BluetoothDevice {
  const BluetoothDevice({
    required this.id,
    required this.name,
    this.isBonded = true,
    this.audioConnected = false,
    this.profiles = const [],
  });

  final String id;
  final String name;
  final bool isBonded;
  final bool audioConnected;
  final List<BluetoothProfileInfo> profiles;

  List<BluetoothProfileInfo> get connectedProfiles =>
      profiles.where((profile) => profile.connected).toList(growable: false);

  @override
  String toString() => 'BluetoothDevice($name, $id)';
}

class BluetoothSnapshot {
  const BluetoothSnapshot({
    required this.supported,
    required this.enabled,
    required this.permissionGranted,
    required this.canRequestPermission,
    this.devices = const [],
    this.message,
  });

  final bool supported;
  final bool enabled;
  final bool permissionGranted;
  final bool canRequestPermission;
  final List<BluetoothDevice> devices;
  final String? message;

  bool get audioConnected => devices.any((device) => device.audioConnected);

  List<BluetoothDevice> get audioDevices =>
      devices.where((device) => device.audioConnected).toList(growable: false);

  List<BluetoothDevice> get bondedDevices =>
      devices.where((device) => device.isBonded).toList(growable: false);
}

abstract class BluetoothService {
  Stream<ServiceState<BluetoothSnapshot>> get statusStream;

  Future<ServiceState<BluetoothSnapshot>> refresh();

  Future<bool> requestPermission();

  Future<void> openBluetoothSettings();

  Future<void> openAppSettings();

  Future<void> dispose();
}
