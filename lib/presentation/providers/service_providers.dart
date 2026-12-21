import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/platform/host_platform.dart';
import '../../core/platform/platform_provider.dart';
import '../../domain/models/service_state.dart';
import '../../data/device/android_bluetooth_service.dart';
import '../../data/device/android_compass_service.dart';
import '../../data/device/android_media_service.dart';
import '../../data/device/android_notification_service.dart';
import '../../data/device/flutter_orientation_service.dart';
import '../../data/device/geolocator_gps_service.dart';
import '../../data/device/unavailable_bluetooth_service.dart';
import '../../data/device/unavailable_compass_service.dart';
import '../../data/device/unavailable_platform_services.dart';
import '../../services/interfaces/bluetooth_service.dart';
import '../../services/interfaces/compass_service.dart';
import '../../services/interfaces/gps_service.dart';
import '../../services/interfaces/media_service.dart';
import '../../services/interfaces/notification_service.dart';
import '../../services/interfaces/orientation_service.dart';

final platformProvider = Provider<AppPlatform>((ref) {
  if (kIsWeb) return AppPlatform.web;
  if (isAndroidHost) return AppPlatform.android;
  return AppPlatform.windows;
});

final gpsServiceProvider = Provider<GpsService>((ref) {
  if (!kIsWeb && isAndroidHost) {
    final service = GeolocatorGpsService();
    ref.onDispose(service.dispose);
    return service;
  }
  return UnavailableGpsService();
});

final bluetoothServiceProvider = Provider<BluetoothService>((ref) {
  if (!kIsWeb && isAndroidHost) {
    final service = AndroidBluetoothService();
    ref.onDispose(service.dispose);
    return service;
  }
  return UnavailableBluetoothService();
});
final bluetoothStatusProvider = StreamProvider<ServiceState<BluetoothSnapshot>>(
  (ref) => ref.watch(bluetoothServiceProvider).statusStream,
);
final bluetoothSnapshotProvider = Provider<BluetoothSnapshot?>(
  (ref) => ref.watch(bluetoothStatusProvider).asData?.value.data,
);

final mediaServiceProvider = Provider<MediaService>((ref) {
  if (!kIsWeb && isAndroidHost) {
    final service = AndroidMediaService();
    ref.onDispose(service.dispose);
    return service;
  }
  return UnavailableMediaService();
});

final notificationServiceProvider = Provider<NotificationService>((ref) {
  if (!kIsWeb && isAndroidHost) {
    final service = AndroidNotificationService();
    ref.onDispose(service.dispose);
    return service;
  }
  return UnavailableNotificationService();
});

final orientationServiceProvider = Provider<OrientationService>(
  (ref) => const FlutterOrientationService(),
);

final compassServiceProvider = Provider<CompassService>((ref) {
  if (!kIsWeb && isAndroidHost) {
    return AndroidCompassService();
  }
  return const UnavailableCompassService();
});
