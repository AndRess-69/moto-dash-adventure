import '../../domain/models/media_track.dart';
import '../../domain/models/notification_item.dart';
import '../../domain/models/service_state.dart';
import '../../domain/models/gps_position.dart';
import '../../services/interfaces/gps_service.dart';
import '../../services/interfaces/media_service.dart';
import '../../services/interfaces/notification_service.dart';

class UnavailableGpsService implements GpsService {
  @override
  Stream<GpsPosition> get positionStream => const Stream<GpsPosition>.empty();
  @override
  Future<ServiceState<GpsPosition>> start() async => const ServiceState(
    status: ServiceStatus.unavailable,
    message: 'GPS no disponible en esta plataforma',
  );
  @override
  Future<void> stop() async {}
}

class UnavailableMediaService implements MediaService {
  @override
  Stream<MediaTrack> get currentTrackStream => const Stream<MediaTrack>.empty();
  @override
  Stream<Duration> get positionStream => const Stream<Duration>.empty();
  @override
  Future<ServiceState<MediaTrack>> play() async => const ServiceState(
    status: ServiceStatus.unavailable,
    message: 'Control multimedia no disponible en esta plataforma',
  );
  @override
  Future<void> pause() async {}
  @override
  Future<void> next() async {}
  @override
  Future<void> previous() async {}
}

class UnavailableNotificationService implements NotificationService {
  @override
  Stream<List<NotificationItem>> get notificationsStream =>
      Stream.value(const <NotificationItem>[]);
  @override
  Future<void> show({required String title, required String body}) async {}
  @override
  Future<bool> markAsRead(String notificationId) async => false;
  @override
  Future<bool> dismiss(String notificationId) async => false;
  @override
  Future<bool> openNotification(String notificationId) async => false;
  @override
  Future<bool> openApp(String appId) async => false;
  @override
  Future<bool> reply(String notificationId, String message) async => false;
  @override
  Future<bool> isAccessGranted() async => false;
  @override
  Future<void> openAccessSettings() async {}
  @override
  Future<void> refresh() async {}
  @override
  Future<void> cancelAll() async {}
}
