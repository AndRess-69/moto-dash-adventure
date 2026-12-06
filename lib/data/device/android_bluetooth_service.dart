import 'dart:async';

import 'package:flutter/services.dart';

import '../../domain/models/service_state.dart';
import '../../services/interfaces/bluetooth_service.dart';

/// Estado Bluetooth real mediante canales nativos Android.
///
/// Solo consulta adaptador, permiso, dispositivos vinculados y perfiles de audio
/// conectados. No crea conexiones genéricas ni empareja dispositivos.
class AndroidBluetoothService implements BluetoothService {
  AndroidBluetoothService() {
    _startListening();
  }

  static const _methodChannel = MethodChannel('moto_dash_adventure/bluetooth');
  static const _eventChannel = EventChannel(
    'moto_dash_adventure/bluetooth_events',
  );

  final _controller =
      StreamController<ServiceState<BluetoothSnapshot>>.broadcast();
  StreamSubscription<dynamic>? _eventSubscription;
  ServiceState<BluetoothSnapshot> _latest = _unavailableState;
  bool _started = false;

  static const _unavailableState = ServiceState<BluetoothSnapshot>(
    status: ServiceStatus.unavailable,
    data: BluetoothSnapshot(
      supported: false,
      enabled: false,
      permissionGranted: false,
      canRequestPermission: false,
      message: 'Bluetooth nativo no disponible.',
    ),
    message: 'Bluetooth nativo no disponible.',
  );

  void _startListening() {
    if (_started) return;
    _started = true;
    try {
      _eventSubscription = _eventChannel.receiveBroadcastStream().listen(
        _handleEvent,
        onError: (_) {
          _emit(
            ServiceState<BluetoothSnapshot>(
              status: ServiceStatus.error,
              data: _latest.data,
              message: 'No se pudo leer el estado Bluetooth.',
            ),
          );
        },
      );
      unawaited(refresh());
    } on MissingPluginException {
      _emit(_unavailableState);
    }
  }

  void _handleEvent(dynamic event) {
    if (event is! Map) return;
    final snapshot = _snapshotFromMap(Map<String, dynamic>.from(event));
    if (snapshot == null) return;
    _emit(_stateFor(snapshot));
  }

  BluetoothSnapshot? _snapshotFromMap(Map<String, dynamic> map) {
    final supported = map['supported'] as bool?;
    if (supported == null) return null;
    final rawDevices = map['devices'];
    final devices = <BluetoothDevice>[];
    if (rawDevices is List) {
      for (final rawDevice in rawDevices.whereType<Map>()) {
        final device = Map<String, dynamic>.from(rawDevice);
        final id = (device['id'] as String?)?.trim();
        if (id == null || id.isEmpty) continue;
        final name = (device['name'] as String?)?.trim();
        final rawProfiles = device['profiles'];
        final profiles = <BluetoothProfileInfo>[];
        if (rawProfiles is List) {
          for (final rawProfile in rawProfiles.whereType<Map>()) {
            final profile = Map<String, dynamic>.from(rawProfile);
            final profileId = (profile['id'] as String?)?.trim();
            if (profileId == null || profileId.isEmpty) continue;
            profiles.add(
              BluetoothProfileInfo(
                id: profileId,
                name: (profile['name'] as String?)?.trim() ?? profileId,
                connected: profile['connected'] as bool? ?? false,
              ),
            );
          }
        }
        devices.add(
          BluetoothDevice(
            id: id,
            name: (name == null || name.isEmpty) ? id : name,
            isBonded: device['isBonded'] as bool? ?? true,
            audioConnected: device['audioConnected'] as bool? ?? false,
            profiles: List<BluetoothProfileInfo>.unmodifiable(profiles),
          ),
        );
      }
    }
    return BluetoothSnapshot(
      supported: supported,
      enabled: map['enabled'] as bool? ?? false,
      permissionGranted: map['permissionGranted'] as bool? ?? false,
      canRequestPermission: map['canRequestPermission'] as bool? ?? false,
      devices: List<BluetoothDevice>.unmodifiable(devices),
      message: (map['message'] as String?)?.trim(),
    );
  }

  ServiceState<BluetoothSnapshot> _stateFor(BluetoothSnapshot snapshot) {
    final status = switch (snapshot) {
      BluetoothSnapshot(supported: false) => ServiceStatus.unavailable,
      BluetoothSnapshot(permissionGranted: false) => ServiceStatus.disconnected,
      BluetoothSnapshot(enabled: false) => ServiceStatus.disconnected,
      _ => ServiceStatus.ready,
    };
    return ServiceState<BluetoothSnapshot>(
      status: status,
      data: snapshot,
      message: snapshot.message,
    );
  }

  void _emit(ServiceState<BluetoothSnapshot> state) {
    _latest = state;
    if (!_controller.isClosed) {
      _controller.add(state);
    }
  }

  @override
  Stream<ServiceState<BluetoothSnapshot>> get statusStream async* {
    yield _latest;
    yield* _controller.stream;
  }

  @override
  Future<ServiceState<BluetoothSnapshot>> refresh() async {
    try {
      final result = await _methodChannel.invokeMapMethod<String, dynamic>(
        'getBluetoothStatus',
      );
      if (result != null) {
        final snapshot = _snapshotFromMap(result);
        if (snapshot != null) {
          final state = _stateFor(snapshot);
          _emit(state);
          return state;
        }
      }
    } on MissingPluginException {
      _emit(_unavailableState);
      return _unavailableState;
    } on PlatformException catch (error) {
      final state = ServiceState<BluetoothSnapshot>(
        status: ServiceStatus.error,
        data: _latest.data,
        message: error.message ?? 'No se pudo leer el estado Bluetooth.',
      );
      _emit(state);
      return state;
    }
    return _latest;
  }

  @override
  Future<bool> requestPermission() async {
    try {
      return await _methodChannel.invokeMethod<bool>(
            'requestBluetoothPermission',
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> openBluetoothSettings() async {
    try {
      await _methodChannel.invokeMethod<void>('openBluetoothSettings');
    } on MissingPluginException {
      // Sin canal nativo.
    } on PlatformException {
      // La UI mantiene el último estado conocido.
    }
  }

  @override
  Future<void> openAppSettings() async {
    try {
      await _methodChannel.invokeMethod<void>('openAppSettings');
    } on MissingPluginException {
      // Sin canal nativo.
    } on PlatformException {
      // La UI mantiene el último estado conocido.
    }
  }

  @override
  Future<void> dispose() async {
    await _eventSubscription?.cancel();
    await _controller.close();
  }
}
