import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:moto_dash_adventure/domain/models/trip_session.dart';
import 'package:moto_dash_adventure/features/ai_assistant/ai_assistant.dart';
import 'package:moto_dash_adventure/features/dash_v2/models/dash_data.dart';

final _now = DateTime(2026, 12, 17, 10, 0);

class _FakeVoiceBackend extends VoiceSynthesisBackend {
  _FakeVoiceBackend({this.available = true});

  final bool available;
  final List<String> spoken = [];
  int stopCalls = 0;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<void> speak(String text) async {
    spoken.add(text);
  }

  @override
  Future<void> stop() async {
    stopCalls++;
  }
}

class _DelayedVoiceBackend extends VoiceSynthesisBackend {
  final Completer<bool> availability = Completer<bool>();
  final List<String> spoken = [];

  @override
  Future<bool> isAvailable() => availability.future;

  @override
  Future<void> speak(String text) async {
    spoken.add(text);
  }

  @override
  Future<void> stop() async {}
}

RideContext _context({
  bool gpsConnected = true,
  bool hasPositionSample = true,
  double speedKmh = 62,
  TripSession? trip,
}) {
  final session =
      trip ??
      const TripSession(
        status: TripSessionStatus.running,
        distanceKm: 12.4,
        maxSpeedKmh: 86,
        accumulated: Duration(minutes: 12, seconds: 30),
      );
  final data = DashData(
    speedKmh: speedKmh,
    gear: null,
    rpm: 0,
    distanceKm: session.distanceKm,
    avgSpeedKmh: session.averageKmhAt(_now),
    maxSpeedKmh: session.maxSpeedKmh,
    elapsed: session.elapsedAt(_now),
    time: _now,
    gpsActive: gpsConnected,
    gpsAccuracyM: 5,
  );
  return const RideContextCollector().build(
    data: data,
    gpsConnected: gpsConnected,
    trip: session,
    hasPositionSample: hasPositionSample,
    now: _now,
  );
}

NovaController _controller(
  RideContext context, {
  VoiceSynthesisBackend? backend,
}) {
  return NovaController(
    contextReader: () => context,
    speech: SpeechSynthesisService(backend: backend ?? _FakeVoiceBackend()),
    now: () => _now,
  );
}

String _lastAssistant(NovaController controller) {
  return controller.state.messages
      .lastWhere((message) => message.role == NovaMessageRole.assistant)
      .text;
}

void main() {
  test('el parser local reconoce sinónimos y rechaza lo desconocido', () {
    const parser = LocalIntentParser();
    const cases = <String, NovaIntentType>{
      'velocidad': NovaIntentType.speed,
      '¿A cuánto voy?': NovaIntentType.speed,
      '¿Qué velocidad llevo?': NovaIntentType.speed,
      'distancia': NovaIntentType.tripDistance,
      '¿Cuánto llevo recorrido?': NovaIntentType.tripDistance,
      'kilómetros': NovaIntentType.tripDistance,
      'promedio': NovaIntentType.tripAverage,
      'velocidad media': NovaIntentType.tripAverage,
      'máxima': NovaIntentType.tripMax,
      'velocidad máxima': NovaIntentType.tripMax,
      'tiempo': NovaIntentType.tripElapsed,
      'duración del viaje': NovaIntentType.tripElapsed,
      '¿Cuánto tiempo llevo de viaje?': NovaIntentType.tripElapsed,
      '¿Tengo GPS?': NovaIntentType.gpsStatus,
      'estado del GPS': NovaIntentType.gpsStatus,
      '¿Tengo un viaje activo?': NovaIntentType.tripStatus,
      'estado del viaje': NovaIntentType.tripStatus,
      '¿Cuánto falta para llegar?': NovaIntentType.unknown,
      'dime un chiste': NovaIntentType.unknown,
    };
    for (final entry in cases.entries) {
      expect(parser.parse(entry.key).type, entry.value, reason: entry.key);
    }
  });

  test('el contexto con GPS conectado usa datos reales del viaje', () {
    final context = _context();
    expect(context.gpsConnected, isTrue);
    expect(context.speedKmh, 62);
    expect(context.speedProvenance, DataProvenance.real);
    expect(context.hasUsableSpeed, isTrue);
    expect(context.hasTrip, isTrue);
    expect(context.tripDistanceKm, 12.4);
    expect(context.tripMaxKmh, 86);
    expect(context.tripElapsed, const Duration(minutes: 12, seconds: 30));
    expect(context.tripAverageKmh, closeTo(59.5, 0.1));
  });

  test('el contexto distingue datos vencidos de GPS sin señal', () {
    final stale = _context(gpsConnected: false, hasPositionSample: true);
    expect(stale.speedProvenance, DataProvenance.stale);
    expect(stale.speedKmh, isNull);
    expect(stale.hasUsableSpeed, isFalse);

    final unavailable = _context(gpsConnected: false, hasPositionSample: false);
    expect(unavailable.speedProvenance, DataProvenance.unavailable);
    expect(unavailable.speedKmh, isNull);
  });

  test('el contexto sin TRIP no expone métricas inventadas', () {
    final context = _context(trip: const TripSession.idle());
    expect(context.hasTrip, isFalse);
    expect(context.tripDistanceKm, isNull);
    expect(context.tripAverageKmh, isNull);
    expect(context.tripMaxKmh, isNull);
    expect(context.tripElapsed, isNull);
  });

  test(
    'NOVA responde consultas de telemetría y viaje con datos reales',
    () async {
      final controller = _controller(_context());
      await controller.submit('¿A qué velocidad voy?');
      expect(_lastAssistant(controller), 'Vas a 62 km/h.');

      await controller.submit('¿Cuánto llevo recorrido?');
      expect(_lastAssistant(controller), 'Llevas 12.4 km en el viaje actual.');

      await controller.submit('¿Cuál es mi velocidad promedio?');
      expect(_lastAssistant(controller), 'Promedio del viaje: 60 km/h.');

      await controller.submit('¿Cuál es mi velocidad máxima?');
      expect(
        _lastAssistant(controller),
        'Velocidad máxima del viaje: 86 km/h.',
      );

      await controller.submit('¿Cuánto tiempo llevo de viaje?');
      expect(_lastAssistant(controller), 'Tiempo de viaje: 00:12:30.');
    },
  );

  test('NOVA no inventa velocidad ni métricas de viaje', () async {
    final noGps = _controller(
      _context(gpsConnected: false, hasPositionSample: false),
    );
    await noGps.submit('velocidad');
    expect(_lastAssistant(noGps), 'Sin GPS, no puedo dar la velocidad.');

    final stale = _controller(
      _context(gpsConnected: false, hasPositionSample: true),
    );
    await stale.submit('¿Qué velocidad llevo?');
    expect(
      _lastAssistant(stale),
      'GPS desactualizado, no puedo dar la velocidad.',
    );

    final noTrip = _controller(_context(trip: const TripSession.idle()));
    for (final question in const [
      'distancia',
      'promedio',
      'máxima',
      'tiempo',
    ]) {
      await noTrip.submit(question);
      expect(_lastAssistant(noTrip), 'No hay viaje activo.');
    }
  });

  test('NOVA distingue el estado del GPS y del viaje', () async {
    final connected = _controller(_context());
    await connected.submit('¿Tengo GPS?');
    expect(_lastAssistant(connected), 'GPS activo, precisión 5 m.');

    final noGps = _controller(
      _context(gpsConnected: false, hasPositionSample: false),
    );
    await noGps.submit('estado del GPS');
    expect(_lastAssistant(noGps), 'Sin GPS.');

    final stale = _controller(
      _context(gpsConnected: false, hasPositionSample: true),
    );
    await stale.submit('GPS');
    expect(_lastAssistant(stale), 'GPS desactualizado.');

    final running = _controller(_context());
    await running.submit('¿Tengo un viaje activo?');
    expect(_lastAssistant(running), 'Viaje en curso.');

    final idle = _controller(_context(trip: const TripSession.idle()));
    await idle.submit('estado del viaje');
    expect(_lastAssistant(idle), 'No hay viaje activo.');

    final paused = _controller(
      _context(
        trip: const TripSession(
          status: TripSessionStatus.paused,
          distanceKm: 3,
          maxSpeedKmh: 40,
          accumulated: Duration(minutes: 5),
        ),
      ),
    );
    await paused.submit('viaje');
    expect(_lastAssistant(paused), 'Viaje pausado.');
  });

  test('NOVA responde una consulta no reconocida con el mensaje fijo', () async {
    final controller = _controller(_context());
    await controller.submit('¿Cuánto falta para llegar?');
    expect(
      _lastAssistant(controller),
      'No entendí la consulta. Puedes preguntarme por tu velocidad o tu viaje.',
    );
  });

  test(
    'el estado de NOVA muestra procesamiento, habla y limpia historial',
    () async {
      final backend = _DelayedVoiceBackend();
      final controller = _controller(_context(), backend: backend);
      expect(controller.state.status, NovaStatus.available);

      final pending = controller.submit('velocidad');
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.status, NovaStatus.speaking);

      backend.availability.complete(true);
      await pending;
      expect(controller.state.status, NovaStatus.available);
      expect(backend.spoken, ['Vas a 62 km/h.']);
      expect(controller.state.messages.length, 2);

      await controller.stopSpeaking();
      expect(controller.state.status, NovaStatus.available);

      controller.clearHistory();
      expect(controller.state.messages, isEmpty);
    },
  );

  test('NOVA muestra la respuesta aunque el TTS no esté disponible', () async {
    final backend = _FakeVoiceBackend(available: false);
    final controller = _controller(_context(), backend: backend);
    await controller.submit('velocidad');

    expect(controller.state.ttsAvailable, isFalse);
    expect(controller.state.status, NovaStatus.available);
    expect(backend.spoken, isEmpty);
    expect(_lastAssistant(controller), 'Vas a 62 km/h.');
  });
}
