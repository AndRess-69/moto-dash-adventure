import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moto_dash_adventure/domain/models/trip_session.dart';
import 'package:moto_dash_adventure/features/ai_assistant/ai_assistant.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _now = DateTime(2026, 12, 21, 14, 0);

RideContext _context() {
  return RideContext(
    speedKmh: 62,
    speedProvenance: DataProvenance.real,
    gpsConnected: true,
    gpsAccuracyM: 5,
    hasTrip: false,
    tripStatus: TripSessionStatus.idle,
    tripDistanceKm: 0,
    tripAverageKmh: 0,
    tripMaxKmh: 0,
    tripElapsed: Duration.zero,
    capturedAt: _now,
  );
}

class _FakeVoiceBackend extends VoiceSynthesisBackend {
  _FakeVoiceBackend({this.available = true, this.throwOnSpeak = false});

  final bool available;
  final bool throwOnSpeak;
  final List<String> spoken = [];

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<void> speak(String text) async {
    if (throwOnSpeak) throw StateError('TTS falló');
    spoken.add(text);
  }

  @override
  Future<void> stop() async {}
}

class _FakeExecutor implements NovaActionExecutor {
  const _FakeExecutor(this.message);

  final String message;

  @override
  Future<NovaActionResult> execute(NovaActionRequest request) async {
    return NovaActionResult(true, message);
  }
}

NovaPolicyContext _policy({
  bool notificationsAllowed = true,
  bool mediaConnected = true,
  bool whatsappReadingEnabled = false,
}) {
  return NovaPolicyContext(
    ride: _context(),
    mediaConnected: mediaConnected,
    notificationsAllowed: notificationsAllowed,
    whatsappReadingEnabled: whatsappReadingEnabled,
  );
}

Future<({NovaController controller, NovaDiagnosticStore store})> _setup({
  VoiceSynthesisBackend? backend,
  NovaActionExecutor? actions,
  NovaPolicyContext? policy,
}) async {
  SharedPreferences.setMockInitialValues({});
  final store = NovaDiagnosticStore();
  await store.load();
  final controller = NovaController(
    contextReader: _context,
    speech: SpeechSynthesisService(
      backend: backend ?? _FakeVoiceBackend(),
      errorLog: SpeechSynthesisErrorLog(),
    ),
    now: () => _now,
    actions: actions,
    policyReader: policy == null ? null : () => policy,
    logger: NovaDiagnosticLogger(store),
  );
  return (controller: controller, store: store);
}

class _FakeSttBackend implements SpeechRecognitionBackend {
  final StreamController<AndroidSpeechEvent> _events =
      StreamController<AndroidSpeechEvent>.broadcast(sync: true);

  @override
  String? lastErrorCode;

  @override
  Stream<AndroidSpeechEvent> get events => _events.stream;

  void emit(AndroidSpeechEvent event) => _events.add(event);

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<bool> hasPermission() async => true;

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<bool> start() async => true;

  @override
  Future<bool> stop() async => true;

  @override
  Future<bool> cancel() async => true;

  @override
  Future<void> dispose() async => _events.close();
}

void main() {
  test('registra texto final, intent local y respuesta', () async {
    final setup = await _setup();
    await setup.controller.submit(
      '¿A cuánto voy?',
      diagnosticMetadata: const NovaInteractionMetadata(
        source: NovaDiagnosticSource.microphone,
        recognitionDurationMs: 1234,
      ),
    );

    final record = setup.store.records.single;
    expect(record.source, NovaDiagnosticSource.microphone);
    expect(record.recognizedText, '¿A cuánto voy?');
    expect(record.intent, 'speed');
    expect(record.response, contains('62 km/h'));
    expect(record.responseFromLocalEngine, isTrue);
    expect(record.recognitionDurationMs, 1234);
    expect(record.sttErrorCode, isNull);
    expect(record.ttsErrorCode, isNull);
  });

  test('registra consulta desconocida', () async {
    final setup = await _setup();
    await setup.controller.submit(
      'dime un chiste',
      diagnosticMetadata: const NovaInteractionMetadata(
        source: NovaDiagnosticSource.text,
      ),
    );

    final record = setup.store.records.single;
    expect(record.source, NovaDiagnosticSource.text);
    expect(record.intent, 'unknown');
    expect(record.response, contains('No entendí la consulta'));
    expect(record.policyDecision, NovaDiagnosticPolicyDecision.notApplicable);
  });

  test('registra acción permitida y resultado del ejecutor', () async {
    const executor = _FakeExecutor('Viaje iniciado.');
    final setup = await _setup(actions: executor, policy: _policy());
    await setup.controller.submit('iniciar viaje');

    final record = setup.store.records.single;
    expect(record.action, 'tripStart');
    expect(record.policyDecision, NovaDiagnosticPolicyDecision.allowed);
    expect(record.policyReason, 'Acción permitida.');
    expect(record.actionResult, 'Viaje iniciado.');
  });

  test('registra acción bloqueada con motivo de política', () async {
    const executor = _FakeExecutor('No debería ejecutarse.');
    final setup = await _setup(
      actions: executor,
      policy: _policy(mediaConnected: false),
    );
    await setup.controller.submit('reproduce música');

    final record = setup.store.records.single;
    expect(record.action, 'mediaPlayPause');
    expect(record.policyDecision, NovaDiagnosticPolicyDecision.denied);
    expect(record.policyReason, 'No hay una sesión multimedia conectada.');
  });

  test('registra confirmación y acción confirmada', () async {
    const executor = _FakeExecutor('Viaje finalizado.');
    final setup = await _setup(actions: executor, policy: _policy());
    await setup.controller.submit('finalizar viaje');
    expect(
      setup.store.records.single.policyDecision,
      NovaDiagnosticPolicyDecision.requiresConfirmation,
    );

    await setup.controller.submit('sí');
    final record = setup.store.records.first;
    expect(record.action, 'tripFinish');
    expect(record.policyDecision, NovaDiagnosticPolicyDecision.allowed);
    expect(record.actionResult, 'Viaje finalizado.');
    expect(setup.store.records.length, 2);
  });

  test('registra error de STT sin texto final', () async {
    SharedPreferences.setMockInitialValues({
      'nova_enabled_v1': true,
      'nova_mic_enabled_v1': true,
    });
    final stt = _FakeSttBackend();
    final container = ProviderContainer(
      overrides: [
        novaControllerProvider.overrideWith(
          (ref) => NovaController(
            contextReader: _context,
            speech: SpeechSynthesisService(
              backend: _FakeVoiceBackend(available: false),
            ),
            now: () => _now,
          ),
        ),
        speechRecognitionProvider.overrideWith(
          (ref) => SpeechRecognitionController(
            SpeechRecognitionService(stt),
            onFinal: (_) {},
            onStateChanged: (state) => ref
                .read(novaActivationRouterProvider.notifier)
                .syncSpeechState(state),
          ),
        ),
      ],
    );
    addTearDown(() {
      container.dispose();
      unawaited(stt.dispose());
    });

    final router = container.read(novaActivationRouterProvider.notifier);
    await router.activateMic();
    stt.emit(
      const AndroidSpeechEvent(
        type: AndroidSpeechEventType.error,
        code: 'no_speech',
        message: 'No se entendió el comando.',
      ),
    );

    final record = container.read(novaDiagnosticStoreProvider).single;
    expect(record.source, NovaDiagnosticSource.microphone);
    expect(record.intent, 'stt_error');
    expect(record.recognizedText, isEmpty);
    expect(record.sttErrorCode, 'no_speech');
    expect(record.sttErrorMessage, 'No se entendió el comando.');
  });

  test('registra error de TTS', () async {
    final backend = _FakeVoiceBackend(throwOnSpeak: true);
    final setup = await _setup(backend: backend);
    await setup.controller.submit('velocidad');

    final record = setup.store.records.single;
    expect(record.ttsErrorCode, 'speak_failed');
    expect(record.ttsErrorMessage, contains('TTS falló'));
  });

  test('omite contenido sensible de WhatsApp', () async {
    const executor = _FakeExecutor('Ana: hola secreto');
    final setup = await _setup(
      actions: executor,
      policy: _policy(notificationsAllowed: true, whatsappReadingEnabled: true),
    );
    await setup.controller.submit('leer el último mensaje');

    final record = setup.store.records.single;
    final encoded = jsonEncode(record.toJson());
    expect(record.intent, 'whatsappRead');
    expect(record.action, 'whatsappRead');
    expect(encoded, isNot(contains('hola secreto')));
    expect(encoded, contains(NovaDiagnosticPrivacy.omitted));
  });

  test('persiste, limita y borra el historial local', () async {
    SharedPreferences.setMockInitialValues({});
    final store = NovaDiagnosticStore();
    await store.load();
    for (var index = 0; index < 205; index++) {
      store.add(
        NovaDiagnosticRecord(
          at: _now.add(Duration(seconds: index)),
          source: NovaDiagnosticSource.text,
          recognizedText: 'consulta $index',
          intent: 'speed',
          parameters: const <String, String>{},
          responseFromLocalEngine: true,
          response: 'respuesta $index',
        ),
      );
    }
    await store.persistNow();

    final reloaded = NovaDiagnosticStore();
    await reloaded.load();
    expect(reloaded.records.length, NovaDiagnosticStore.maxRecords);
    expect(reloaded.records.first.recognizedText, 'consulta 204');

    await reloaded.clear();
    final cleared = NovaDiagnosticStore();
    await cleared.load();
    expect(cleared.records, isEmpty);
  });
}
