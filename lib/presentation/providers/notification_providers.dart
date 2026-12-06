import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/models/notification_item.dart';
import '../../services/interfaces/notification_service.dart';
import 'dashboard_providers.dart';
import 'service_providers.dart';

/// Fuente de notificaciones reales desacoplada de la interfaz.
final notificationFeedProvider = StreamProvider<List<NotificationItem>>((ref) {
  return ref.watch(notificationServiceProvider).notificationsStream;
});

final notificationAccessProvider = FutureProvider<bool>((ref) {
  return ref.watch(notificationServiceProvider).isAccessGranted();
});

typedef NotificationSafetyReader = NotificationSafetyState Function();

class NotificationController {
  NotificationController(this._service, {required this.safetyReader});

  final NotificationService _service;
  final NotificationSafetyReader safetyReader;

  /// Estado de seguridad leído en el momento exacto de cada acción.
  NotificationSafetyState get safety => safetyReader();

  bool get actionsAllowed => safety.actionsAllowed;

  String get blockReason => safety.reason;

  Future<bool> _runGuarded(Future<bool> Function() action) async {
    if (!actionsAllowed) return false;
    return action();
  }

  Future<bool> markAsRead(String notificationId) {
    return _runGuarded(() => _service.markAsRead(notificationId));
  }

  Future<bool> dismiss(String notificationId) {
    return _runGuarded(() => _service.dismiss(notificationId));
  }

  Future<bool> openNotification(String notificationId) {
    return _runGuarded(() => _service.openNotification(notificationId));
  }

  Future<bool> openApp(String appId) {
    return _runGuarded(() => _service.openApp(appId));
  }

  Future<bool> reply(String notificationId, String message) {
    return _runGuarded(() => _service.reply(notificationId, message));
  }

  Future<void> openAccessSettings() => _service.openAccessSettings();

  Future<void> refresh() => _service.refresh();

  Future<void> cancelAll() async {
    if (!actionsAllowed) return;
    await _service.cancelAll();
  }
}

final notificationControllerProvider = Provider<NotificationController>((ref) {
  return NotificationController(
    ref.watch(notificationServiceProvider),
    safetyReader: () => ref.read(notificationSafetyProvider),
  );
});
