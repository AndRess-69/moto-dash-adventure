import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/models/trip_session.dart';
import '../assistant_actions/nova_action.dart';
import '../assistant_actions/nova_action_registry.dart';
import '../assistant_actions/nova_policy.dart';
import '../assistant_context/data_provenance.dart';
import '../assistant_context/ride_context.dart';
import '../assistant_intents/intent.dart';
import '../assistant_intents/intent_type.dart';
import '../assistant_intents/local_intent_parser.dart';
import '../assistant_voice/speech_synthesis_service.dart';
import 'nova_diagnostics.dart';
import 'nova_response.dart';
import 'nova_state.dart';

class NovaController extends StateNotifier<NovaState> {
  NovaController({
    required this.contextReader,
    required this.speech,
    LocalIntentParser? parser,
    DateTime Function()? now,
    this.actions,
    this.policyReader,
    NovaActionValidator? validator,
    this.logger,
  }) : _parser = parser ?? const LocalIntentParser(),
       _now = now ?? DateTime.now,
       _validator = validator ?? const NovaActionValidator(),
       super(const NovaState());

  final RideContext Function() contextReader;
  final SpeechSynthesisService speech;
  final LocalIntentParser _parser;
  final DateTime Function() _now;
  final NovaActionExecutor? actions;
  final NovaPolicyContext Function()? policyReader;
  final NovaActionValidator _validator;
  final NovaDiagnosticLogger? logger;
  final NovaActionRegistry _registry = const NovaActionRegistry();

  int _requestId = 0;
  NovaActionRequest? _pendingAction;

  Future<void> initialize() async {
    final available = await speech.isAvailable();
    if (!mounted) return;
    state = state.copyWith(ttsAvailable: available);
  }

  Future<void> submit(
    String input, {
    NovaInteractionMetadata? diagnosticMetadata,
  }) async {
    final question = input.trim();
    if (question.isEmpty) return;

    final request = ++_requestId;
    final metadata = diagnosticMetadata ?? const NovaInteractionMetadata();
    final draft = NovaDiagnosticDraft(
      at: _now(),
      source: metadata.source,
      recognizedText: question,
      sttErrorCode: metadata.sttErrorCode,
      sttErrorMessage: metadata.sttErrorMessage,
      recognitionDurationMs: metadata.recognitionDurationMs,
    );
    try {
      _append(NovaMessageRole.user, question, _now());
      if (!mounted) return;
      state = state.copyWith(
        status: NovaStatus.processing,
        error: null,
        ttsAvailable: state.ttsAvailable,
      );

      final context = contextReader();
      final confirmation = _pendingAction == null
          ? null
          : _confirmationAnswer(question);
      if (confirmation != null) {
        final pending = _pendingAction!;
        _pendingAction = null;
        await _answerConfirmation(confirmation, pending, request, draft);
        return;
      }
      _pendingAction = null;

      final intent = _parser.parse(question);
      draft.intent = intent.type.name;
      draft.parameters = <String, String>{
        'raw': intent.raw,
        'confidence': intent.confidence.toStringAsFixed(2),
      };
      final action = actions == null ? null : _registry.actionFor(intent.type);
      if (action != null) {
        final allMessages =
            intent.type == NovaIntentType.whatsappRead &&
            RegExp(
              r'(todos|todas|pendientes|los mensajes|varios)',
            ).hasMatch(question.toLowerCase());
        draft.parameters = <String, String>{
          ...draft.parameters,
          'allMessages': '$allMessages',
        };
        await _runAction(
          NovaActionRequest(
            action: action,
            latitude: context.latitude,
            longitude: context.longitude,
            allMessages: allMessages,
          ),
          request,
          draft,
        );
        return;
      }
      final response = _buildResponse(intent, context);
      await _respond(
        response.text,
        request,
        speak: response.speak,
        draft: draft,
      );
    } finally {
      logger?.recordFromDraft(draft);
    }
  }

  Future<void> stopSpeaking() async {
    _requestId++;
    await speech.stop();
    if (!mounted) return;
    state = state.copyWith(status: NovaStatus.available);
  }

  void clearHistory() {
    _pendingAction = null;
    state = state.copyWith(messages: const <NovaMessage>[]);
  }

  Future<void> _answerConfirmation(
    bool accepted,
    NovaActionRequest pending,
    int request,
    NovaDiagnosticDraft draft,
  ) async {
    if (!accepted) {
      draft.action = pending.action.name;
      draft.policyDecision = NovaDiagnosticPolicyDecision.userCancelled;
      draft.policyReason = 'Acción cancelada por el usuario.';
      await _respond('Acción cancelada.', request, draft: draft);
      return;
    }
    await _runAction(pending.copyWith(confirmed: true), request, draft);
  }

  Future<void> _runAction(
    NovaActionRequest action,
    int request,
    NovaDiagnosticDraft draft,
  ) async {
    draft.action = action.action.name;
    draft.parameters = <String, String>{
      ...draft.parameters,
      'allMessages': '${action.allMessages}',
      'confirmed': '${action.confirmed}',
    };
    final reader = policyReader;
    final executor = actions;
    if (reader == null || executor == null) {
      draft.policyDecision = NovaDiagnosticPolicyDecision.denied;
      draft.policyReason = 'No hay ejecutor o política disponible.';
      await _respond(NovaResponse.unknown.text, request, draft: draft);
      return;
    }
    try {
      final decision = _validator.validate(action.action, reader());
      draft.policyDecision = decision.allowed
          ? decision.requiresConfirmation && !action.confirmed
                ? NovaDiagnosticPolicyDecision.requiresConfirmation
                : NovaDiagnosticPolicyDecision.allowed
          : NovaDiagnosticPolicyDecision.denied;
      draft.policyReason = decision.reason;
      if (!decision.allowed) {
        await _respond(decision.reason, request, draft: draft);
        return;
      }
      if (decision.requiresConfirmation && !action.confirmed) {
        _pendingAction = action.copyWith(confirmed: true);
        await _respond(
          _confirmationPrompt(action.action),
          request,
          draft: draft,
        );
        return;
      }
      final result = await executor.execute(action);
      draft.actionResult = result.message;
      draft.sensitiveResult = NovaDiagnosticPrivacy.isSensitiveAction(
        action.action.name,
      );
      await _respond(result.message, request, draft: draft);
    } catch (error) {
      draft.actionResult = 'error: $error';
      await _respond('No pude completar la acción.', request, draft: draft);
    }
  }

  Future<void> _respond(
    String text,
    int request, {
    bool speak = true,
    required NovaDiagnosticDraft draft,
  }) async {
    draft.response = text;
    draft.processingFinishedAt ??= _now();
    draft.responseFinishedAt = _now();
    _append(NovaMessageRole.assistant, text, _now());
    if (request != _requestId || !mounted) return;
    if (!speak) {
      state = state.copyWith(status: NovaStatus.available);
      return;
    }
    state = state.copyWith(status: NovaStatus.speaking);
    try {
      final available = await speech.isAvailable();
      if (request != _requestId || !mounted) return;
      state = state.copyWith(ttsAvailable: available);
      if (!available) {
        draft.ttsErrorCode = 'tts_unavailable';
        draft.ttsErrorMessage = 'TTS no disponible: respuesta en pantalla.';
        state = state.copyWith(status: NovaStatus.available);
        return;
      }
      await speech.speak(text);
      draft.ttsErrorCode = speech.lastErrorCode;
      draft.ttsErrorMessage = speech.lastErrorMessage;
      if (request != _requestId || !mounted) return;
      state = state.copyWith(status: NovaStatus.available);
    } catch (error) {
      draft.ttsErrorCode = 'tts_exception';
      draft.ttsErrorMessage = error.toString();
      if (request != _requestId || !mounted) return;
      state = state.copyWith(status: NovaStatus.error, error: error.toString());
    }
  }

  bool? _confirmationAnswer(String input) {
    final text = input
        .toLowerCase()
        .replaceAll('¿', ' ')
        .replaceAll('?', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (RegExp(
      r'^(s[ií]|si|confirmar|aceptar|ok|vale|afirmativo)$',
    ).hasMatch(text)) {
      return true;
    }
    if (RegExp(r'^(n[oó]|no|cancelar|rechazar|negativo)$').hasMatch(text)) {
      return false;
    }
    return null;
  }

  String _confirmationPrompt(NovaAction action) {
    switch (action) {
      case NovaAction.tripFinish:
        return '¿Confirmas finalizar el viaje? Responde SÍ o NO.';
      case NovaAction.tripReset:
        return '¿Confirmas reiniciar el viaje? Responde SÍ o NO.';
      case NovaAction.openWaze:
        return '¿Confirmas abrir Waze con tu ubicación actual? Responde SÍ o NO.';
      default:
        return '¿Confirmas esta acción? Responde SÍ o NO.';
    }
  }

  void _append(NovaMessageRole role, String text, DateTime at) {
    state = state.copyWith(
      messages: [
        ...state.messages,
        NovaMessage(role: role, text: text, at: at),
      ],
    );
  }

  NovaResponse _buildResponse(NovaIntent intent, RideContext context) {
    switch (intent.type) {
      case NovaIntentType.speed:
        return _speedResponse(context);
      case NovaIntentType.tripDistance:
        return _distanceResponse(context);
      case NovaIntentType.tripAverage:
        return _averageResponse(context);
      case NovaIntentType.tripMax:
        return _maxResponse(context);
      case NovaIntentType.tripElapsed:
        return _elapsedResponse(context);
      case NovaIntentType.gpsStatus:
        return _gpsResponse(context);
      case NovaIntentType.tripStatus:
        return _tripStatusResponse(context);
      case NovaIntentType.tripStart:
      case NovaIntentType.tripPause:
      case NovaIntentType.tripResume:
      case NovaIntentType.tripFinish:
      case NovaIntentType.tripReset:
      case NovaIntentType.openDash:
      case NovaIntentType.openMap:
      case NovaIntentType.openMedia:
      case NovaIntentType.mediaPlayPause:
      case NovaIntentType.mediaNext:
      case NovaIntentType.mediaPrevious:
      case NovaIntentType.mediaStop:
      case NovaIntentType.whatsappCheck:
      case NovaIntentType.whatsappRead:
      case NovaIntentType.whatsappRepeat:
      case NovaIntentType.whatsappStop:
      case NovaIntentType.openWaze:
      case NovaIntentType.notificationAction:
      case NovaIntentType.unknown:
        return NovaResponse.unknown;
      case NovaIntentType.q58Status:
        return const NovaResponse(
          text:
              'Q58 Max: integración no verificada sin dispositivo físico. Google Assistant sigue activo; usa el botón NOVA en pantalla.',
          provenance: DataProvenance.unavailable,
        );
    }
  }

  NovaResponse _speedResponse(RideContext context) {
    if (context.speedProvenance == DataProvenance.stale) {
      return const NovaResponse(
        text: 'GPS desactualizado, no puedo dar la velocidad.',
        provenance: DataProvenance.stale,
      );
    }
    if (!context.hasUsableSpeed) {
      return const NovaResponse(
        text: 'Sin GPS, no puedo dar la velocidad.',
        provenance: DataProvenance.unavailable,
      );
    }
    return NovaResponse(
      text: 'Vas a ${_fixed(context.speedKmh!, 0)} km/h.',
      provenance: DataProvenance.real,
    );
  }

  NovaResponse _distanceResponse(RideContext context) {
    final distance = context.tripDistanceKm;
    if (!context.hasTrip || distance == null) return _noTripResponse();
    return NovaResponse(
      text: 'Llevas ${_fixed(distance, 1)} km en el viaje actual.',
      provenance: DataProvenance.real,
    );
  }

  NovaResponse _averageResponse(RideContext context) {
    final average = context.tripAverageKmh;
    if (!context.hasTrip || average == null) return _noTripResponse();
    return NovaResponse(
      text: 'Promedio del viaje: ${_fixed(average, 0)} km/h.',
      provenance: DataProvenance.real,
    );
  }

  NovaResponse _maxResponse(RideContext context) {
    final max = context.tripMaxKmh;
    if (!context.hasTrip || max == null) return _noTripResponse();
    return NovaResponse(
      text: 'Velocidad máxima del viaje: ${_fixed(max, 0)} km/h.',
      provenance: DataProvenance.real,
    );
  }

  NovaResponse _elapsedResponse(RideContext context) {
    final elapsed = context.tripElapsed;
    if (!context.hasTrip || elapsed == null) return _noTripResponse();
    return NovaResponse(
      text: 'Tiempo de viaje: ${_duration(elapsed)}.',
      provenance: DataProvenance.real,
    );
  }

  NovaResponse _gpsResponse(RideContext context) {
    if (context.gpsConnected) {
      final accuracy = context.gpsAccuracyM;
      final text = accuracy == null
          ? 'GPS activo con señal válida.'
          : 'GPS activo, precisión ${_fixed(accuracy, 0)} m.';
      return NovaResponse(text: text, provenance: DataProvenance.real);
    }
    if (context.speedProvenance == DataProvenance.stale) {
      return const NovaResponse(
        text: 'GPS desactualizado.',
        provenance: DataProvenance.stale,
      );
    }
    return const NovaResponse(
      text: 'Sin GPS.',
      provenance: DataProvenance.unavailable,
    );
  }

  NovaResponse _tripStatusResponse(RideContext context) {
    if (!context.hasTrip) return _noTripResponse();
    final text = switch (context.tripStatus) {
      TripSessionStatus.running => 'Viaje en curso.',
      TripSessionStatus.paused => 'Viaje pausado.',
      TripSessionStatus.finished => 'Viaje finalizado.',
      TripSessionStatus.idle => 'No hay viaje activo.',
    };
    return NovaResponse(text: text, provenance: DataProvenance.real);
  }

  NovaResponse _noTripResponse() {
    return const NovaResponse(
      text: 'No hay viaje activo.',
      provenance: DataProvenance.unavailable,
    );
  }

  String _fixed(double value, int digits) => value.toStringAsFixed(digits);

  String _duration(Duration value) {
    String two(int number) => number.toString().padLeft(2, '0');
    return '${two(value.inHours)}:${two(value.inMinutes % 60)}:${two(value.inSeconds % 60)}';
  }
}
