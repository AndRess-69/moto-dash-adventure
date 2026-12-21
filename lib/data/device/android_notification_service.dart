import 'dart:async';

import 'package:flutter/services.dart';

import '../../domain/models/notification_item.dart';
import '../../services/interfaces/notification_service.dart';

/// Lee notificaciones reales de Android mediante
/// `NotificationListenerService` y expone acciones compatibles por notificación.
class AndroidNotificationService implements NotificationService {
  AndroidNotificationService() {
    _startListening();
  }

  static const _methodChannel = MethodChannel(
    'moto_dash_adventure/notifications',
  );
  static const _eventChannel = EventChannel(
    'moto_dash_adventure/notifications_events',
  );

  final _controller = StreamController<List<NotificationItem>>.broadcast();
  StreamSubscription<dynamic>? _eventSubscription;
  List<NotificationItem> _latest = const [];
  bool _started = false;
  bool _hasAccess = false;

  void _startListening() {
    if (_started) return;
    _started = true;
    try {
      _eventSubscription = _eventChannel.receiveBroadcastStream().listen(
        _handleEvent,
        onError: (_) {
          // El acceso puede revocarse mientras la app está abierta.
          _emit(const []);
        },
      );
      unawaited(refresh());
    } on MissingPluginException {
      // Entorno de pruebas o plataformas sin canal nativo.
    }
  }

  void _handleEvent(dynamic event) {
    if (event is! Map) return;
    final granted = event['hasAccess'] as bool?;
    if (granted != null) _hasAccess = granted;
    if (!_hasAccess) {
      _emit(const []);
      return;
    }
    final raw = event['notifications'];
    if (raw is! List) return;
    _emit(
      raw
          .whereType<Map>()
          .map((item) => _itemFromMap(Map<String, dynamic>.from(item)))
          .whereType<NotificationItem>()
          .toList(growable: false),
    );
  }

  NotificationItem? _itemFromMap(Map<String, dynamic> map) {
    final id = (map['id'] as String?)?.trim();
    final packageName = (map['packageName'] as String?)?.trim();
    if (id == null ||
        id.isEmpty ||
        packageName == null ||
        packageName.isEmpty) {
      return null;
    }
    final title = (map['title'] as String?)?.trim();
    final appName = (map['appName'] as String?)?.trim();
    final postTime = (map['postTime'] as num?)?.toInt();
    return NotificationItem(
      id: id,
      appId: packageName,
      appName: (appName != null && appName.isNotEmpty) ? appName : packageName,
      contactName: (title != null && title.isNotEmpty)
          ? title
          : ((appName != null && appName.isNotEmpty) ? appName : packageName),
      preview: (map['text'] as String?)?.trim(),
      receivedAt: DateTime.fromMillisecondsSinceEpoch(
        postTime ?? DateTime.now().millisecondsSinceEpoch,
      ),
      isRead: map['isRead'] as bool? ?? false,
      canReply: map['canReply'] as bool? ?? false,
      canMarkAsRead: map['canMarkAsRead'] as bool? ?? false,
      canOpen: map['canOpen'] as bool? ?? false,
      category: (map['category'] as String?) ?? 'system',
    );
  }

  void _emit(List<NotificationItem> items) {
    _latest = List<NotificationItem>.unmodifiable(items);
    if (!_controller.isClosed) {
      _controller.add(_latest);
    }
  }

  @override
  Stream<List<NotificationItem>> get notificationsStream async* {
    yield _latest;
    yield* _controller.stream;
  }

  @override
  Future<void> show({required String title, required String body}) async {}

  @override
  Future<bool> markAsRead(String notificationId) async {
    final result = await _invokeBool('markAsRead', {'id': notificationId});
    if (result) await refresh();
    return result;
  }

  @override
  Future<bool> dismiss(String notificationId) async {
    final result = await _invokeBool('dismiss', {'id': notificationId});
    if (result) await refresh();
    return result;
  }

  @override
  Future<bool> openNotification(String notificationId) {
    return _invokeBool('openNotification', {'id': notificationId});
  }

  @override
  Future<bool> openApp(String appId) {
    return _invokeBool('openApp', {'packageName': appId});
  }

  @override
  Future<bool> reply(String notificationId, String message) async {
    final result = await _invokeBool('reply', {
      'id': notificationId,
      'message': message,
    });
    if (result) await refresh();
    return result;
  }

  @override
  Future<bool> isAccessGranted() async {
    try {
      final granted =
          await _methodChannel.invokeMethod<bool>(
            'isNotificationAccessGranted',
          ) ??
          false;
      _hasAccess = granted;
      if (!granted) _emit(const []);
      return granted;
    } on MissingPluginException {
      _hasAccess = false;
      return false;
    } on PlatformException {
      _hasAccess = false;
      return false;
    }
  }

  @override
  Future<void> openAccessSettings() async {
    try {
      await _methodChannel.invokeMethod<void>(
        'openNotificationListenerSettings',
      );
    } on MissingPluginException {
      // Ignorar en pruebas.
    } on PlatformException {
      // Ignorar; la app sigue mostrando el estado sin acceso.
    }
  }

  @override
  Future<void> refresh() async {
    try {
      final result = await _methodChannel.invokeMapMethod<String, dynamic>(
        'getNotifications',
      );
      if (result != null) {
        _handleEvent(result);
      }
    } on MissingPluginException {
      // Entorno de pruebas sin canal nativo.
    } on PlatformException {
      // Mantener el último estado conocido.
    }
  }

  Future<bool> _invokeBool(
    String method,
    Map<String, dynamic> arguments,
  ) async {
    try {
      return await _methodChannel.invokeMethod<bool>(method, arguments) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> cancelAll() async {}

  Future<List<Map<String, dynamic>>> getWhatsappMessages() async {
    try {
      final raw =
          await _methodChannel.invokeListMethod<dynamic>(
            'getWhatsappMessages',
          ) ??
          const <dynamic>[];
      return raw
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList(growable: false);
    } on MissingPluginException {
      return const <Map<String, dynamic>>[];
    } on PlatformException {
      return const <Map<String, dynamic>>[];
    }
  }

  Future<bool> setWhatsappIntegration(bool enabled) async {
    if (enabled && !await isAccessGranted()) return false;
    final accepted = await _invokeBool('setWhatsappIntegration', {
      'enabled': enabled,
    });
    if (!accepted) _hasAccess = false;
    return accepted;
  }

  Future<bool> removeWhatsappMessage(String id) {
    return _invokeBool('removeWhatsappMessage', {'id': id});
  }

  Future<bool> clearWhatsappMessages() async {
    try {
      await _methodChannel.invokeMethod<void>('clearWhatsappMessages');
      return true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<void> dispose() async {
    await _eventSubscription?.cancel();
    await _controller.close();
  }
}
