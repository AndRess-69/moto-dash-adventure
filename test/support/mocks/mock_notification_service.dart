import 'dart:async';

import 'package:moto_dash_adventure/domain/models/notification_item.dart';
import 'package:moto_dash_adventure/services/interfaces/notification_service.dart';

/// MOCK: no publica ni lee notificaciones del sistema.
///
/// Alimenta la pantalla MEDIA con notificaciones de demostración. Las acciones
/// de abrir aplicación y responder devuelven `false` hasta integrar Android.
class MockNotificationService implements NotificationService {
  MockNotificationService() : _items = List<NotificationItem>.of(_seed);

  static final _seed = <NotificationItem>[
    NotificationItem(
      id: 'MOCK-NOTIF-1',
      appId: 'whatsapp',
      appName: 'WhatsApp',
      contactName: 'María Gómez',
      preview: 'Voy llegando al punto de encuentro.',
      receivedAt: DateTime(2026, 12, 4, 18, 34),
      canReply: true,
      canMarkAsRead: true,
      canOpen: true,
      category: 'message',
    ),
    NotificationItem(
      id: 'MOCK-NOTIF-2',
      appId: 'whatsapp',
      appName: 'WhatsApp',
      contactName: 'Carlos Ríos',
      preview: '¿Nos vemos en la Circunvalar?',
      receivedAt: DateTime(2026, 12, 4, 18, 29),
      canReply: true,
      canMarkAsRead: true,
      canOpen: true,
      category: 'message',
    ),
    NotificationItem(
      id: 'MOCK-NOTIF-3',
      appId: 'sms',
      appName: 'Mensajes',
      contactName: 'Banco Demo',
      preview: 'Tu código de verificación es 4821.',
      receivedAt: DateTime(2026, 12, 4, 18, 17),
      isRead: true,
      canOpen: true,
      category: 'message',
    ),
    NotificationItem(
      id: 'MOCK-NOTIF-4',
      appId: 'phone',
      appName: 'Teléfono',
      contactName: 'Juan Pérez',
      receivedAt: DateTime(2026, 12, 4, 17, 58),
      isRead: true,
      canOpen: true,
      category: 'missed_call',
    ),
  ];

  final List<NotificationItem> _items;
  final _controller = StreamController<List<NotificationItem>>.broadcast();
  final List<String> sent = [];

  @override
  Stream<List<NotificationItem>> get notificationsStream async* {
    yield List<NotificationItem>.unmodifiable(_items);
    yield* _controller.stream;
  }

  @override
  Future<void> show({required String title, required String body}) async {
    sent.add('$title: $body');
    _items.insert(
      0,
      NotificationItem(
        id: 'MOCK-NOTIF-${DateTime.now().microsecondsSinceEpoch}',
        appId: 'system',
        appName: 'Sistema DEMO',
        contactName: title,
        preview: body,
        receivedAt: DateTime.now(),
        category: 'system',
      ),
    );
    _emit();
  }

  @override
  Future<bool> markAsRead(String notificationId) async {
    final index = _items.indexWhere((item) => item.id == notificationId);
    if (index < 0 || !_items[index].canMarkAsRead) return false;
    _items[index] = _items[index].copyWith(isRead: true);
    _emit();
    return true;
  }

  @override
  Future<bool> dismiss(String notificationId) async {
    final index = _items.indexWhere((item) => item.id == notificationId);
    if (index < 0) return false;
    _items.removeAt(index);
    _emit();
    return true;
  }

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
  Future<void> cancelAll() async {
    _items.clear();
    sent.clear();
    _emit();
  }

  void _emit() {
    if (!_controller.isClosed) {
      _controller.add(List<NotificationItem>.unmodifiable(_items));
    }
  }
}
