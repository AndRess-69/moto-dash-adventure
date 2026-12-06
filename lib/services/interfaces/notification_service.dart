import '../../domain/models/notification_item.dart';

/// Contrato desacoplado para notificaciones del sistema.
abstract class NotificationService {
  /// Emite la lista actual y luego cada actualización.
  Stream<List<NotificationItem>> get notificationsStream;

  Future<void> show({required String title, required String body});

  /// Solo debe devolver `true` cuando la notificación expone una acción
  /// compatible para marcarla como leída. Android no ofrece una API universal.
  Future<bool> markAsRead(String notificationId);

  /// Descarta la notificación del sistema y de la lista local.
  Future<bool> dismiss(String notificationId);

  /// Abre la aplicación o pantalla de origen usando el contentIntent real.
  Future<bool> openNotification(String notificationId);

  /// Acción abstracta para abrir la app externa por paquete.
  Future<bool> openApp(String appId);

  /// Acción abstracta para respuesta rápida. Requiere RemoteInput nativo.
  Future<bool> reply(String notificationId, String message);

  Future<bool> isAccessGranted();

  Future<void> openAccessSettings();

  Future<void> refresh();

  Future<void> cancelAll();
}
