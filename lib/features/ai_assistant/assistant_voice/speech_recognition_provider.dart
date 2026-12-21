import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../assistant_core/nova_activation.dart';
import 'speech_recognition_service.dart';

export 'speech_recognition_service.dart';

enum SpeechListenStatus {
  ready,
  requestingPermission,
  listening,
  processing,
  error,
}

class SpeechRecognitionState {
  const SpeechRecognitionState({
    this.status = SpeechListenStatus.ready,
    this.partialText,
    this.finalText,
    this.errorCode,
    this.errorMessage,
  });

  final SpeechListenStatus status;
  final String? partialText;
  final String? finalText;
  final String? errorCode;
  final String? errorMessage;

  bool get busy =>
      status == SpeechListenStatus.listening ||
      status == SpeechListenStatus.requestingPermission;

  bool get canListen => !busy;

  SpeechRecognitionState copyWith({
    SpeechListenStatus? status,
    String? partialText,
    bool clearPartialText = false,
    String? finalText,
    bool clearFinalText = false,
    String? errorCode,
    bool clearError = false,
    String? errorMessage,
  }) {
    return SpeechRecognitionState(
      status: status ?? this.status,
      partialText: clearPartialText ? null : (partialText ?? this.partialText),
      finalText: clearFinalText ? null : (finalText ?? this.finalText),
      errorCode: clearError ? null : (errorCode ?? this.errorCode),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class SpeechRecognitionController
    extends StateNotifier<SpeechRecognitionState> {
  SpeechRecognitionController(
    this._service, {
    required this.onFinal,
    this.onStateChanged,
  }) : super(const SpeechRecognitionState()) {
    _subscription = _service.events.listen(_handleEvent);
  }

  final SpeechRecognitionService _service;
  final void Function(String text) onFinal;
  final void Function(SpeechRecognitionState state)? onStateChanged;
  StreamSubscription<AndroidSpeechEvent>? _subscription;
  bool _finalHandled = false;

  bool get canListen => state.canListen;

  Future<bool> hasPermission() => _service.hasPermission();

  Future<bool> isAvailable() => _service.isAvailable();

  Future<void> refreshPermission() async {
    final granted = await _service.hasPermission();
    if (!granted && state.status != SpeechListenStatus.ready) {
      await cancel();
    }
  }

  Future<void> listen() async {
    if (!state.canListen) {
      _setState(
        state.copyWith(
          status: SpeechListenStatus.error,
          errorCode: 'session_busy',
          errorMessage: 'Ya hay una escucha activa.',
          clearPartialText: true,
        ),
      );
      return;
    }
    _finalHandled = false;
    _setState(
      const SpeechRecognitionState(status: SpeechListenStatus.listening),
    );
    if (!await _service.hasPermission()) {
      _setState(
        const SpeechRecognitionState(
          status: SpeechListenStatus.requestingPermission,
        ),
      );
      final granted = await _service.requestPermission();
      if (!granted) {
        _setState(
          const SpeechRecognitionState(
            status: SpeechListenStatus.error,
            errorCode: 'permission_denied',
            errorMessage: 'Permiso de micrófono denegado.',
          ),
        );
        return;
      }
    }
    if (!await _service.isAvailable()) {
      _setState(
        const SpeechRecognitionState(
          status: SpeechListenStatus.error,
          errorCode: 'service_unavailable',
          errorMessage: 'Reconocimiento de voz no disponible.',
        ),
      );
      return;
    }
    final started = await _service.start();
    if (!started) {
      _setState(
        SpeechRecognitionState(
          status: SpeechListenStatus.error,
          errorCode: _startErrorCode(_service.lastErrorCode),
          errorMessage: 'No se pudo iniciar la escucha.',
        ),
      );
    }
  }

  String _startErrorCode(String? code) {
    return switch (code) {
      'SESSION_BUSY' || 'busy' => 'busy',
      'PERMISSION_REQUIRED' => 'permission_denied',
      'RECOGNIZER_UNAVAILABLE' || 'plugin_unavailable' => 'service_unavailable',
      _ => 'start_failed',
    };
  }

  Future<void> stop() async {
    if (state.status != SpeechListenStatus.listening) return;
    await _service.stop();
    _setState(state.copyWith(status: SpeechListenStatus.processing));
  }

  Future<void> cancel() async {
    await _service.cancel();
    _finalHandled = true;
    _setState(const SpeechRecognitionState(status: SpeechListenStatus.ready));
  }

  void _setState(SpeechRecognitionState next) {
    state = next;
    onStateChanged?.call(next);
  }

  void _handleEvent(AndroidSpeechEvent event) {
    switch (event.type) {
      case AndroidSpeechEventType.listening:
      case AndroidSpeechEventType.ready:
        _setState(
          state.copyWith(
            status: SpeechListenStatus.listening,
            clearError: true,
            clearPartialText: true,
            clearFinalText: true,
          ),
        );
        break;
      case AndroidSpeechEventType.partial:
        _setState(
          state.copyWith(
            status: SpeechListenStatus.listening,
            partialText: event.text,
            clearError: true,
          ),
        );
        break;
      case AndroidSpeechEventType.processing:
        _setState(state.copyWith(status: SpeechListenStatus.processing));
        break;
      case AndroidSpeechEventType.finalResult:
        if (state.status != SpeechListenStatus.listening &&
            state.status != SpeechListenStatus.processing) {
          break;
        }
        final text = event.text?.trim();
        if (text == null || text.isEmpty) {
          _setState(
            state.copyWith(
              status: SpeechListenStatus.error,
              errorCode: 'empty_result',
              errorMessage: 'No se entendió el comando.',
            ),
          );
          break;
        }
        _setState(
          state.copyWith(
            status: SpeechListenStatus.processing,
            finalText: text,
            clearPartialText: true,
            clearError: true,
          ),
        );
        if (_finalHandled) break;
        _finalHandled = true;
        onFinal(text);
        break;
      case AndroidSpeechEventType.error:
        _setState(
          state.copyWith(
            status: SpeechListenStatus.error,
            errorCode: event.code ?? 'speech_error',
            errorMessage: event.message ?? 'No se pudo reconocer la voz.',
            clearPartialText: true,
          ),
        );
        break;
      case AndroidSpeechEventType.cancelled:
        _finalHandled = true;
        _setState(
          const SpeechRecognitionState(status: SpeechListenStatus.ready),
        );
        break;
    }
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    _subscription = null;
    super.dispose();
  }
}

final speechRecognitionProvider =
    StateNotifierProvider<SpeechRecognitionController, SpeechRecognitionState>((
      ref,
    ) {
      final controller = SpeechRecognitionController(
        SpeechRecognitionService(),
        onFinal: (text) {
          unawaited(
            ref
                .read(novaActivationRouterProvider.notifier)
                .handleRecognizedText(text),
          );
        },
        onStateChanged: (state) {
          ref
              .read(novaActivationRouterProvider.notifier)
              .syncSpeechState(state);
        },
      );
      return controller;
    });

final speechPermissionProvider = FutureProvider<bool>((ref) {
  return ref.read(speechRecognitionProvider.notifier).hasPermission();
});
