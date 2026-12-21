import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class VoiceGuidanceService {
  static const _channel = MethodChannel('moto_dash_adventure/tts');
  static const _eventChannel = EventChannel('moto_dash_adventure/tts_events');

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static String? lastErrorCode;
  static String? lastErrorMessage;

  static void clearLastError() {
    lastErrorCode = null;
    lastErrorMessage = null;
  }

  static Future<bool> isAvailable() async {
    if (!_isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('isAvailable') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<void> speak(
    String text, {
    double rate = 0.95,
    double pitch = 1.0,
    bool waitForCompletion = false,
  }) async {
    final phrase = text.trim();
    if (!_isAndroid || phrase.isEmpty) return;
    clearLastError();
    final utteranceId = 'nova-tts-${DateTime.now().microsecondsSinceEpoch}';
    final completion = Completer<void>();
    StreamSubscription<dynamic>? subscription;
    try {
      if (waitForCompletion) {
        subscription = _eventChannel.receiveBroadcastStream().listen(
          (event) {
            if (event is! Map) return;
            final id = event['id'] as String?;
            if (id != null && id != utteranceId) return;
            final type = event['type'] as String?;
            if (type == 'error') {
              lastErrorCode = event['code'] as String? ?? 'tts_error';
              lastErrorMessage =
                  event['message'] as String? ?? 'Error de síntesis de voz.';
            }
            if (type == 'done' || type == 'error' || type == 'stopped') {
              if (!completion.isCompleted) completion.complete();
            }
          },
          onError: (Object _) {
            if (!completion.isCompleted) completion.complete();
          },
          onDone: () {
            if (!completion.isCompleted) completion.complete();
          },
        );
      }
      final accepted =
          await _channel.invokeMethod<bool>('speak', {
            'text': phrase,
            'rate': rate.clamp(0.5, 1.5),
            'pitch': pitch.clamp(0.5, 1.5),
            'utteranceId': utteranceId,
          }) ??
          false;
      if (!accepted || !waitForCompletion) {
        if (!completion.isCompleted) completion.complete();
        return;
      }
      await completion.future.timeout(const Duration(seconds: 30));
    } on MissingPluginException {
      lastErrorCode = 'plugin_unavailable';
      lastErrorMessage = 'El motor de voz no está disponible.';
      if (!completion.isCompleted) completion.complete();
    } on PlatformException catch (error) {
      lastErrorCode = error.code;
      lastErrorMessage = error.message ?? 'Error del motor de voz.';
      if (!completion.isCompleted) completion.complete();
    } on TimeoutException {
      lastErrorCode = 'timeout';
      lastErrorMessage = 'La síntesis de voz tardó demasiado.';
      return;
    } finally {
      await subscription?.cancel();
    }
  }

  static Future<void> stop() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('stop');
    } on MissingPluginException {
      // Ignorar.
    } on PlatformException {
      // Ignorar.
    }
  }
}
