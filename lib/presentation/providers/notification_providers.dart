import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/models/notification_item.dart';
import '../../services/interfaces/notification_service.dart';
import 'service_providers.dart';

/// Fuente de notificaciones reales desacoplada de la interfaz.
final notificationFeedProvider = StreamProvider<List<NotificationItem>>((ref) {
  return ref.watch(notificationServiceProvider).notificationsStream;
});

final notificationAccessProvider = FutureProvider<bool>((ref) {
  return ref.watch(notificationServiceProvider).isAccessGranted();
});

class NotificationController {
  NotificationController(this._service);

  final NotificationService _service;

  Future<bool> markAsRead(String notificationId) {
    return _service.markAsRead(notificationId);
  }

  Future<bool> dismiss(String notificationId) {
    return _service.dismiss(notificationId);
  }

  Future<bool> openNotification(String notificationId) {
    return _service.openNotification(notificationId);
  }

  Future<bool> openApp(String appId) => _service.openApp(appId);

  Future<bool> reply(String notificationId, String message) {
    return _service.reply(notificationId, message);
  }

  Future<void> openAccessSettings() => _service.openAccessSettings();

  Future<void> refresh() => _service.refresh();

  Future<void> cancelAll() => _service.cancelAll();
}

final notificationControllerProvider = Provider<NotificationController>((ref) {
  return NotificationController(ref.watch(notificationServiceProvider));
});
