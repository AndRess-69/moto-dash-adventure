import 'package:flutter_test/flutter_test.dart';
import 'package:moto_dash_adventure/domain/models/trip_session.dart';
import 'package:moto_dash_adventure/features/ai_assistant/ai_assistant.dart';

final _now = DateTime(2026, 12, 18, 9, 0);

class _FakeVoiceBackend extends VoiceSynthesisBackend {
  const _FakeVoiceBackend();

  @override
  Future<bool> isAvailable() async => false;

  @override
  Future<void> speak(String text) async {}

  @override
  Future<void> stop() async {}
}

class _FakeActionExecutor extends NovaActionExecutor {
  final List<NovaActionRequest> calls = [];

  @override
  Future<NovaActionResult> execute(NovaActionRequest request) async {
    calls.add(request);
    return NovaActionResult(true, 'Hecho.');
  }
}

class _FakeWhatsappSource implements WhatsappMessageSource {
  _FakeWhatsappSource([List<WhatsappMessage>? messages])
    : messages = List<WhatsappMessage>.from(messages ?? const []);

  List<WhatsappMessage> messages;
  bool access = true;
  bool setResult = true;
  bool enabled = false;
  int removed = 0;
  int cleared = 0;

  @override
  Future<bool> isAccessGranted() async => access;

  @override
  Future<void> openAccessSettings() async {}

  @override
  Future<bool> setEnabled(bool value) async {
    enabled = value && setResult;
    return enabled;
  }

  @override
  Future<List<WhatsappMessage>> pending() async =>
      List<WhatsappMessage>.from(messages);

  @override
  Future<bool> remove(String id) async {
    removed++;
    messages.removeWhere((message) => message.id == id);
    return true;
  }

  @override
  Future<void> clear() async {
    cleared++;
    messages.clear();
  }
}

RideContext _context({double speedKmh = 0}) {
  return RideContext(
    speedKmh: speedKmh,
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

({NovaController controller, _FakeActionExecutor executor}) _setup({
  bool whatsappReadingEnabled = true,
  bool mediaVoiceEnabled = true,
  bool notificationsAllowed = true,
}) {
  final executor = _FakeActionExecutor();
  final controller = NovaController(
    contextReader: _context,
    speech: const SpeechSynthesisService(backend: _FakeVoiceBackend()),
    now: () => _now,
    actions: executor,
    policyReader: () => NovaPolicyContext(
      ride: _context(),
      mediaConnected: true,
      notificationsAllowed: notificationsAllowed,
      mediaVoiceEnabled: mediaVoiceEnabled,
      whatsappReadingEnabled: whatsappReadingEnabled,
    ),
  );
  return (controller: controller, executor: executor);
}

String _lastAssistant(NovaController controller) {
  return controller.state.messages
      .lastWhere((message) => message.role == NovaMessageRole.assistant)
      .text;
}

void main() {
  test('parser reconoce comandos de Fase 3', () {
    const parser = LocalIntentParser();
    const cases = <String, NovaIntentType>{
      'NOVA, detén la música': NovaIntentType.mediaStop,
      'NOVA, para la música': NovaIntentType.mediaStop,
      'NOVA, reproduce música': NovaIntentType.mediaPlayPause,
      'NOVA, continúa la música': NovaIntentType.mediaPlayPause,
      'NOVA, tengo mensajes': NovaIntentType.whatsappCheck,
      'NOVA, quién me escribió': NovaIntentType.whatsappCheck,
      'NOVA, lee el último mensaje': NovaIntentType.whatsappRead,
      'NOVA, lee los pendientes': NovaIntentType.whatsappRead,
      'NOVA, repite': NovaIntentType.whatsappRepeat,
      'NOVA, deja de leer': NovaIntentType.whatsappStop,
      'NOVA, qué pasa con el Q58': NovaIntentType.q58Status,
    };
    for (final entry in cases.entries) {
      expect(parser.parse(entry.key).type, entry.value, reason: entry.key);
    }
  });

  test('Q58 responde limitación sin inventar integración', () async {
    final setup = _setup();
    await setup.controller.submit('NOVA, qué tal el Q58');
    expect(_lastAssistant(setup.controller), contains('no verificada'));
    expect(_lastAssistant(setup.controller), contains('Google Assistant'));
    expect(setup.executor.calls, isEmpty);
  });

  test('multimedia por voz desactivado bloquea detener música', () async {
    final setup = _setup(mediaVoiceEnabled: false);
    await setup.controller.submit('detén la música');
    expect(setup.executor.calls, isEmpty);
    expect(_lastAssistant(setup.controller), contains('desactivado'));
  });

  test('lectura de WhatsApp desactivada bloquea consulta', () async {
    final setup = _setup(whatsappReadingEnabled: false);
    await setup.controller.submit('tengo mensajes');
    expect(setup.executor.calls, isEmpty);
    expect(_lastAssistant(setup.controller), contains('desactivada'));
  });

  test('deja de leer funciona aunque la lectura esté desactivada', () async {
    final setup = _setup(whatsappReadingEnabled: false);
    await setup.controller.submit('deja de leer');
    expect(setup.executor.calls.single.action, NovaAction.whatsappStop);
  });

  test('lee todos los pendientes marca la solicitud completa', () async {
    final setup = _setup();
    await setup.controller.submit('lee los mensajes pendientes');
    expect(setup.executor.calls.single.action, NovaAction.whatsappRead);
    expect(setup.executor.calls.single.allMessages, isTrue);
  });

  test('lector resume y consume mensajes bajo demanda', () async {
    final source = _FakeWhatsappSource([
      WhatsappMessage(
        id: 'old',
        sender: 'Ana',
        content: 'Hola',
        contentAvailable: true,
        receivedAt: _now.subtract(const Duration(minutes: 2)),
      ),
      WhatsappMessage(
        id: 'new',
        sender: 'Luis',
        content: 'Llego tarde',
        contentAvailable: true,
        receivedAt: _now.subtract(const Duration(minutes: 1)),
      ),
    ]);
    final reader = WhatsappMessageReader(source);
    await reader.setEnabled(true);

    final check = await reader.check();
    expect(check.status, WhatsappReadStatus.messages);
    expect(check.text, contains('Luis'));
    expect(check.text, contains('Ana'));
    expect(reader.pendingCount, 2);

    final read = await reader.read();
    expect(read.text, contains('Luis'));
    expect(read.text, contains('Llego tarde'));
    expect(reader.pendingCount, 1);

    final repeat = await reader.repeat();
    expect(repeat.text, contains('Repito'));
    expect(repeat.text, contains('Luis'));

    final stop = await reader.stop();
    expect(stop.status, WhatsappReadStatus.stopped);
    expect(reader.pendingCount, 0);
  });

  test('lector no inventa contenido oculto', () async {
    final source = _FakeWhatsappSource([
      WhatsappMessage(
        id: 'hidden',
        sender: 'Ana',
        content: null,
        contentAvailable: false,
        receivedAt: _now,
      ),
    ]);
    final reader = WhatsappMessageReader(source);
    await reader.setEnabled(true);

    final read = await reader.read();
    expect(read.status, WhatsappReadStatus.contentUnavailable);
    expect(read.text, contains('no expone su contenido'));
  });

  test('lector exige permiso y activación', () async {
    final source = _FakeWhatsappSource();
    final reader = WhatsappMessageReader(source);

    final disabled = await reader.check();
    expect(disabled.status, WhatsappReadStatus.disabled);

    await reader.setEnabled(true);
    source.access = false;
    final noAccess = await reader.check();
    expect(noAccess.status, WhatsappReadStatus.noAccess);
  });
}
