import 'dart:async';

import 'package:flutter/services.dart';

enum AndroidSpeechEventType {
  listening,
  ready,
  partial,
  finalResult,
  processing,
  error,
  cancelled,
}

class AndroidSpeechEvent {
  const AndroidSpeechEvent({
    required this.type,
    this.text,
    this.code,
    this.message,
  });

  final AndroidSpeechEventType type;
  final String? text;
  final String? code;
  final String? message;
}

class AndroidSpeechRecognitionService {
  AndroidSpeechRecognitionService();

  static const _methodChannel = MethodChannel('moto_dash_adventure/stt');
  static const _eventChannel = EventChannel('moto_dash_adventure/stt_events');
  static final instance = AndroidSpeechRecognitionService();

  final _controller = StreamController<AndroidSpeechEvent>.broadcast(
    sync: true,
  );
  StreamSubscription<dynamic>? _subscription;
  bool _listening = false;
  String? lastErrorCode;

  Stream<AndroidSpeechEvent> get events {
    _startListening();
    return _controller.stream;
  }

  void _startListening() {
    if (_listening) return;
    _listening = true;
    try {
      _subscription = _eventChannel.receiveBroadcastStream().listen(
        _handleEvent,
        onError: (Object error) {
          _emit(
            AndroidSpeechEvent(
              type: AndroidSpeechEventType.error,
              code: 'channel_error',
              message: error.toString(),
            ),
          );
        },
      );
    } on MissingPluginException {
      _listening = false;
    }
  }

  void _handleEvent(dynamic event) {
    if (event is! Map) return;
    final map = Map<String, dynamic>.from(event);
    final rawType = (map['type'] as String?)?.trim();
    final type = _eventType(rawType);
    if (type == null) return;
    _emit(
      AndroidSpeechEvent(
        type: type,
        text: (map['text'] as String?)?.trim(),
        code: map['code'] as String?,
        message: map['message'] as String?,
      ),
    );
  }

  AndroidSpeechEventType? _eventType(String? raw) {
    switch (raw) {
      case 'listening':
        return AndroidSpeechEventType.listening;
      case 'ready':
        return AndroidSpeechEventType.ready;
      case 'partial':
        return AndroidSpeechEventType.partial;
      case 'final':
        return AndroidSpeechEventType.finalResult;
      case 'processing':
        return AndroidSpeechEventType.processing;
      case 'error':
        return AndroidSpeechEventType.error;
      case 'cancelled':
        return AndroidSpeechEventType.cancelled;
      default:
        return null;
    }
  }

  void _emit(AndroidSpeechEvent event) {
    if (!_controller.isClosed) _controller.add(event);
  }

  Future<bool> isAvailable() => _invokeBool('isAvailable');

  Future<bool> hasPermission() => _invokeBool('hasPermission');

  Future<bool> requestPermission() => _invokeBool('requestPermission');

  Future<bool> start() => _invokeBool('start');

  Future<bool> stop() => _invokeBool('stop');

  Future<bool> cancel() => _invokeBool('cancel');

  Future<bool> _invokeBool(String method) async {
    lastErrorCode = null;
    try {
      return await _methodChannel.invokeMethod<bool>(method) ?? false;
    } on MissingPluginException {
      lastErrorCode = 'plugin_unavailable';
      return false;
    } on PlatformException catch (error) {
      lastErrorCode = error.code;
      return false;
    }
  }

  Future<void> dispose() async {
    await _subscription?.cancel();
    _subscription = null;
    _listening = false;
    if (!_controller.isClosed) await _controller.close();
  }
}
