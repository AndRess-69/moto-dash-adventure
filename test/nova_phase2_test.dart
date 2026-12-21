import 'package:flutter_test/flutter_test.dart';
import 'package:moto_dash_adventure/domain/models/trip_session.dart';
import 'package:moto_dash_adventure/features/ai_assistant/ai_assistant.dart';

final _now = DateTime(2026, 12, 17, 11, 0);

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
    return NovaActionResult(true, 'Hecho: ${request.action.name}.');
  }
}

RideContext _context({double speedKmh = 0, bool hasCoordinates = true}) {
  return RideContext(
    speedKmh: speedKmh,
    speedProvenance: DataProvenance.real,
    gpsConnected: true,
    gpsAccuracyM: 5,
    hasTrip: true,
    tripStatus: TripSessionStatus.running,
    tripDistanceKm: 1,
    tripAverageKmh: 20,
    tripMaxKmh: 30,
    tripElapsed: const Duration(minutes: 1),
    capturedAt: _now,
    latitude: hasCoordinates ? 4.8 : null,
    longitude: hasCoordinates ? -75.7 : null,
  );
}

({NovaController controller, _FakeActionExecutor executor}) _setup({
  RideContext? context,
  bool mediaConnected = true,
  bool notificationsAllowed = false,
}) {
  var current = context ?? _context();
  final executor = _FakeActionExecutor();
  final controller = NovaController(
    contextReader: () => current,
    speech: const SpeechSynthesisService(backend: _FakeVoiceBackend()),
    now: () => _now,
    actions: executor,
    policyReader: () => NovaPolicyContext(
      ride: current,
      mediaConnected: mediaConnected,
      notificationsAllowed: notificationsAllowed,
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
  test('el parser reconoce las acciones autorizadas', () {
    const parser = LocalIntentParser();
    const cases = <String, NovaIntentType>{
      'iniciar viaje': NovaIntentType.tripStart,
      'pausar el viaje': NovaIntentType.tripPause,
      'reanudar viaje': NovaIntentType.tripResume,
      'finalizar viaje': NovaIntentType.tripFinish,
      'reiniciar viaje': NovaIntentType.tripReset,
      'abrir DASH': NovaIntentType.openDash,
      'ir al mapa': NovaIntentType.openMap,
      'mostrar media': NovaIntentType.openMedia,
      'reproducir música': NovaIntentType.mediaPlayPause,
      'siguiente canción': NovaIntentType.mediaNext,
      'pista anterior': NovaIntentType.mediaPrevious,
      'abrir Waze': NovaIntentType.openWaze,
      'leer notificaciones': NovaIntentType.notificationAction,
      'abre https://malicioso.test': NovaIntentType.unknown,
      'ejecuta dart:ffi': NovaIntentType.unknown,
    };
    for (final entry in cases.entries) {
      expect(parser.parse(entry.key).type, entry.value, reason: entry.key);
    }
  });

  test('el registro solo expone acciones de la allowlist', () {
    const registry = NovaActionRegistry();
    expect(registry.actionFor(NovaIntentType.tripStart), NovaAction.tripStart);
    expect(registry.actionFor(NovaIntentType.openWaze), NovaAction.openWaze);
    expect(registry.actionFor(NovaIntentType.speed), isNull);
    expect(registry.actionFor(NovaIntentType.notificationAction), isNull);
    expect(registry.actionFor(NovaIntentType.unknown), isNull);
  });

  test('NOVA ejecuta TRIP, navegación y multimedia autorizados', () async {
    final setup = _setup();
    final controller = setup.controller;
    final executor = setup.executor;

    for (final phrase in const [
      'iniciar viaje',
      'pausar viaje',
      'reanudar viaje',
      'abrir DASH',
      'abrir mapa',
      'abrir media',
      'reproducir música',
      'siguiente canción',
      'pista anterior',
    ]) {
      await controller.submit(phrase);
    }

    expect(executor.calls.map((call) => call.action).toList(), const [
      NovaAction.tripStart,
      NovaAction.tripPause,
      NovaAction.tripResume,
      NovaAction.openDash,
      NovaAction.openMap,
      NovaAction.openMedia,
      NovaAction.mediaPlayPause,
      NovaAction.mediaNext,
      NovaAction.mediaPrevious,
    ]);
    expect(controller.state.error, isNull);
  });

  test('finalizar y reiniciar TRIP requieren confirmación explícita', () async {
    final setup = _setup();
    final controller = setup.controller;
    final executor = setup.executor;

    await controller.submit('finalizar viaje');
    expect(executor.calls, isEmpty);
    expect(_lastAssistant(controller), contains('Confirmas finalizar'));

    await controller.submit('no');
    expect(executor.calls, isEmpty);
    expect(_lastAssistant(controller), 'Acción cancelada.');

    await controller.submit('finalizar viaje');
    await controller.submit('sí');
    expect(executor.calls.single.action, NovaAction.tripFinish);
    expect(executor.calls.single.confirmed, isTrue);

    await controller.submit('reiniciar viaje');
    await controller.submit('confirmar');
    expect(executor.calls.last.action, NovaAction.tripReset);
  });

  test('Waze usa coordenadas propias y exige confirmación', () async {
    final setup = _setup();
    final controller = setup.controller;
    final executor = setup.executor;

    await controller.submit('abrir Waze');
    expect(executor.calls, isEmpty);
    expect(_lastAssistant(controller), contains('tu ubicación actual'));

    await controller.submit('sí');
    expect(executor.calls.single.action, NovaAction.openWaze);
    expect(executor.calls.single.latitude, 4.8);
    expect(executor.calls.single.longitude, -75.7);
  });

  test('multimedia sin sesión conectada se deniega', () async {
    final setup = _setup(mediaConnected: false);
    await setup.controller.submit('reproducir música');
    expect(setup.executor.calls, isEmpty);
    expect(_lastAssistant(setup.controller), contains('sesión multimedia'));
  });

  test('Waze en movimiento y sin coordenadas se deniega', () async {
    final moving = _setup(context: _context(speedKmh: 62));
    await moving.controller.submit('abrir Waze');
    expect(moving.executor.calls, isEmpty);
    expect(_lastAssistant(moving.controller), contains('Detén la moto'));

    final noCoords = _setup(context: _context(hasCoordinates: false));
    await noCoords.controller.submit('abrir Waze');
    expect(noCoords.executor.calls, isEmpty);
    expect(_lastAssistant(noCoords.controller), contains('coordenadas'));
  });

  test(
    'URL libre, código y comandos desconocidos no ejecutan acciones',
    () async {
      final setup = _setup();
      for (final phrase in const [
        'abre https://malicioso.test',
        'ejecuta dart:ffi',
        'descarga un apk',
      ]) {
        await setup.controller.submit(phrase);
      }
      expect(setup.executor.calls, isEmpty);
      expect(
        _lastAssistant(setup.controller),
        'No entendí la consulta. Puedes preguntarme por tu velocidad o tu viaje.',
      );
    },
  );

  test('la política bloquea ajustes críticos y notificaciones inseguras', () {
    const validator = NovaActionValidator();
    final policy = NovaPolicyContext(
      ride: _context(),
      mediaConnected: true,
      notificationsAllowed: false,
    );
    expect(
      validator.validate(NovaAction.openSettings, policy).allowed,
      isFalse,
    );
    expect(
      validator.validate(NovaAction.openNotifications, policy).allowed,
      isFalse,
    );
  });
}
