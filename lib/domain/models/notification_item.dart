/// Notificación recibida de una aplicación externa mediante Android.
class NotificationItem {
  const NotificationItem({
    required this.id,
    required this.appId,
    required this.appName,
    required this.contactName,
    required this.receivedAt,
    this.preview,
    this.isRead = false,
    this.canReply = false,
    this.canMarkAsRead = false,
    this.canOpen = false,
    this.category = 'system',
  });

  final String id;

  /// Identificador del paquete Android (o id del mock en Web).
  final String appId;
  final String appName;
  final String contactName;
  final String? preview;
  final DateTime receivedAt;
  final bool isRead;

  /// La app de origen expone una acción RemoteInput compatible.
  final bool canReply;

  /// La app de origen expone una acción explícita para marcar como leída.
  final bool canMarkAsRead;

  /// La notificación tiene un contentIntent para abrir la app de origen.
  final bool canOpen;

  /// `call`, `missed_call`, `message` o `system`.
  final String category;

  NotificationItem copyWith({bool? isRead}) {
    return NotificationItem(
      id: id,
      appId: appId,
      appName: appName,
      contactName: contactName,
      preview: preview,
      receivedAt: receivedAt,
      isRead: isRead ?? this.isRead,
      canReply: canReply,
      canMarkAsRead: canMarkAsRead,
      canOpen: canOpen,
      category: category,
    );
  }
}
