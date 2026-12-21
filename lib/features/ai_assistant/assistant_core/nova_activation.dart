import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../presentation/providers/settings_providers.dart';
import 'nova_diagnostics.dart';
import 'nova_providers.dart';
import 'nova_state.dart';
import '../assistant_voice/speech_recognition_provider.dart';

enum NovaActivationSource { screenButton, text, q58, wakeWord, system }

enum NovaConversationPhase {
  ready,
  listening,
  processing,
  speaking,
  followup,
  error,
  permissionRequired,
  closed,
}

@immutable
class NovaConversationState {
  const NovaConversationState({
    this.phase = NovaConversationPhase.ready,
    this.source,
    this.errorCode,
    this.errorMessage,
  });

  final NovaConversationPhase phase;
  final NovaActivationSource? source;
  final String? errorCode;
  final String? errorMessage;

  bool get canListen =>
      phase == NovaConversationPhase.ready ||
      phase == NovaConversationPhase.followup ||
      phase == NovaConversationPhase.error;

  NovaConversationState copyWith({
    NovaConversationPhase? phase,
    NovaActivationSource? source,
    bool clearSource = false,
    String? errorCode,
    bool clearError = false,
    String? errorMessage,
  }) {
    return NovaConversationState(
      phase: phase ?? this.phase,
      source: clearSource ? null : (source ?? this.source),
      errorCode: clearError ? null : (errorCode ?? this.errorCode),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class NovaTimerHandle {
  const NovaTimerHandle(this.cancel);

  final void Function() cancel;
}

class NovaTimerScheduler {
  const NovaTimerScheduler();

  NovaTimerHandle schedule(Duration duration, void Function() callback) {
    final timer = Timer(duration, callback);
    return NovaTimerHandle(timer.cancel);
  }
}

class NovaActivationRouter extends StateNotifier<NovaConversationState> {
  NovaActivationRouter(
    this._ref, {
    this.followupDuration = const Duration(seconds: 10),
    this.scheduler = const NovaTimerScheduler(),
  }) : super(const NovaConversationState()) {
    _attachNovaListener();
  }

  final Ref _ref;
  final Duration followupDuration;
  final NovaTimerScheduler scheduler;

  NovaTimerHandle? _followupTimer;
  bool _awaitingResponse = false;
  DateTime? _listeningStartedAt;
  String? _lastSttErrorCode;
  String? _lastSttErrorMessage;
  bool _sttFailureLogged = false;

  void _attachNovaListener() {
    _ref.listen<NovaState>(novaControllerProvider, (previous, next) {
      if (next.status == NovaStatus.speaking &&
          state.phase != NovaConversationPhase.speaking) {
        state = state.copyWith(
          phase: NovaConversationPhase.speaking,
          clearError: true,
        );
      }
      final finishedSpeaking =
          previous?.status == NovaStatus.speaking &&
          next.status != NovaStatus.speaking;
      final finishedWithoutSpeech =
          previous?.status == NovaStatus.processing &&
          next.status == NovaStatus.available;
      if (finishedSpeaking || finishedWithoutSpeech) _onResponseFinished();
    });
  }

  Future<bool> activate(NovaActivationSource source) {
    if (source == NovaActivationSource.text) {
      openPanel();
      return Future.value(true);
    }
    return activateMic(source: source);
  }

  void openPanel() {
    _ref.read(novaPanelOpenProvider.notifier).state = true;
  }

  void togglePanel() {
    final notifier = _ref.read(novaPanelOpenProvider.notifier);
    if (notifier.state) {
      closeConversation();
      return;
    }
    notifier.state = true;
  }

  Future<bool> activateMic({
    NovaActivationSource source = NovaActivationSource.screenButton,
  }) async {
    final settings = _ref.read(appSettingsProvider);
    if (!settings.novaEnabled || !settings.novaMicEnabled) {
      state = state.copyWith(
        phase: NovaConversationPhase.permissionRequired,
        source: source,
        errorCode: settings.novaEnabled ? 'mic_disabled' : 'nova_disabled',
        errorMessage: settings.novaEnabled
            ? 'Micrófono desactivado en ajustes.'
            : 'NOVA desactivado en ajustes.',
      );
      return false;
    }
    openPanel();
    final speech = _ref.read(speechRecognitionProvider.notifier);
    if (!speech.canListen) {
      state = state.copyWith(
        phase: NovaConversationPhase.error,
        source: source,
        errorCode: 'session_busy',
        errorMessage: 'Ya hay una escucha activa.',
      );
      return false;
    }
    _cancelFollowup();
    _newGeneration();
    _awaitingResponse = false;
    _listeningStartedAt = DateTime.now();
    _lastSttErrorCode = null;
    _lastSttErrorMessage = null;
    _sttFailureLogged = false;
    state = state.copyWith(
      phase: NovaConversationPhase.listening,
      source: source,
      clearError: true,
    );
    await speech.listen();
    return state.phase == NovaConversationPhase.listening;
  }

  Future<void> handleRecognizedText(
    String text, {
    NovaActivationSource? source,
  }) async {
    final settings = _ref.read(appSettingsProvider);
    if (!settings.novaEnabled || text.trim().isEmpty) {
      await cancelConversation();
      return;
    }
    _cancelFollowup();
    _newGeneration();
    _awaitingResponse = true;
    _sttFailureLogged = true;
    final activationSource = source ?? state.source;
    final fromMicrophone = activationSource != NovaActivationSource.text;
    final metadata = NovaInteractionMetadata(
      source: _diagnosticSource(activationSource),
      recognitionDurationMs: fromMicrophone && _listeningStartedAt != null
          ? DateTime.now().difference(_listeningStartedAt!).inMilliseconds
          : null,
      sttErrorCode: fromMicrophone ? _lastSttErrorCode : null,
      sttErrorMessage: fromMicrophone ? _lastSttErrorMessage : null,
    );
    state = state.copyWith(
      phase: NovaConversationPhase.processing,
      clearError: true,
    );
    await _ref
        .read(novaControllerProvider.notifier)
        .submit(text, diagnosticMetadata: metadata);
  }

  Future<void> submitText(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    openPanel();
    await handleRecognizedText(trimmed, source: NovaActivationSource.text);
  }

  void syncSpeechState(SpeechRecognitionState speech) {
    if (speech.status == SpeechListenStatus.requestingPermission) {
      _lastSttErrorCode = 'permission_required';
      _lastSttErrorMessage = 'Permiso de micrófono requerido.';
      _logSttFailure(code: _lastSttErrorCode!, message: _lastSttErrorMessage);
      state = state.copyWith(
        phase: NovaConversationPhase.permissionRequired,
        errorCode: 'permission_required',
        errorMessage: 'Permiso de micrófono requerido.',
      );
      return;
    }
    if (speech.status == SpeechListenStatus.error) {
      final code = speech.errorCode ?? 'speech_error';
      _lastSttErrorCode = code;
      _lastSttErrorMessage = speech.errorMessage;
      _logSttFailure(code: code, message: speech.errorMessage);
      state = state.copyWith(
        phase: code == 'permission_denied'
            ? NovaConversationPhase.permissionRequired
            : NovaConversationPhase.error,
        errorCode: code,
        errorMessage: speech.errorMessage,
      );
      if ((code == 'no_speech' || code == 'timeout') &&
          state.phase == NovaConversationPhase.followup) {
        closeConversation(stopSpeech: false);
      }
      return;
    }
    if (speech.status == SpeechListenStatus.listening &&
        state.phase != NovaConversationPhase.listening) {
      state = state.copyWith(
        phase: NovaConversationPhase.listening,
        clearError: true,
      );
    }
  }

  Future<void> cancelConversation() async {
    _cancelFollowup();
    _newGeneration();
    _awaitingResponse = false;
    _sttFailureLogged = true;
    await _ref.read(speechRecognitionProvider.notifier).cancel();
    state = const NovaConversationState();
  }

  void closeConversation({bool stopSpeech = true}) {
    _cancelFollowup();
    _newGeneration();
    _awaitingResponse = false;
    _sttFailureLogged = true;
    unawaited(_ref.read(speechRecognitionProvider.notifier).cancel());
    if (stopSpeech) {
      unawaited(_ref.read(novaControllerProvider.notifier).stopSpeaking());
    }
    _ref.read(novaPanelOpenProvider.notifier).state = false;
    state = const NovaConversationState();
  }

  void _logSttFailure({required String code, required String? message}) {
    if (_sttFailureLogged) return;
    _sttFailureLogged = true;
    _ref
        .read(novaDiagnosticLoggerProvider)
        .record(
          NovaDiagnosticRecord(
            at: DateTime.now(),
            source: _diagnosticSource(state.source),
            recognizedText: '',
            intent: 'stt_error',
            parameters: const <String, String>{},
            responseFromLocalEngine: true,
            response: message ?? 'No se pudo reconocer la voz.',
            sttErrorCode: code,
            sttErrorMessage: message,
            recognitionDurationMs: _listeningStartedAt == null
                ? null
                : DateTime.now()
                      .difference(_listeningStartedAt!)
                      .inMilliseconds,
          ),
        );
  }

  NovaDiagnosticSource _diagnosticSource(NovaActivationSource? source) {
    return switch (source) {
      NovaActivationSource.text => NovaDiagnosticSource.text,
      null => NovaDiagnosticSource.other,
      _ => NovaDiagnosticSource.microphone,
    };
  }

  void _cancelFollowup() {
    _followupTimer?.cancel();
    _followupTimer = null;
  }

  void _onResponseFinished() {
    if (!_awaitingResponse) return;
    _awaitingResponse = false;
    final generation = _generation;
    state = state.copyWith(
      phase: NovaConversationPhase.followup,
      clearError: true,
    );
    _followupTimer?.cancel();
    _followupTimer = scheduler.schedule(followupDuration, () {
      if (!mounted || generation != _generation) return;
      closeConversation(stopSpeech: false);
    });
  }

  int _generation = 0;

  void _newGeneration() {
    _generation++;
  }

  @override
  void dispose() {
    _cancelFollowup();
    super.dispose();
  }
}

final novaPanelOpenProvider = StateProvider<bool>((ref) => false);

final novaDraftProvider = StateProvider<String>((ref) => '');

final novaFollowupSchedulerProvider = Provider<NovaTimerScheduler>((ref) {
  return const NovaTimerScheduler();
});

final novaActivationRouterProvider =
    StateNotifierProvider<NovaActivationRouter, NovaConversationState>((ref) {
      return NovaActivationRouter(
        ref,
        scheduler: ref.read(novaFollowupSchedulerProvider),
      );
    });
