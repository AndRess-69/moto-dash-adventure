import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:moto_dash_adventure/features/ai_assistant/assistant_voice/speech_recognition_provider.dart';

class FakeSpeechBackend implements SpeechRecognitionBackend {
  final StreamController<AndroidSpeechEvent> _events =
      StreamController<AndroidSpeechEvent>.broadcast(sync: true);

  bool permission = true;
  bool requestPermissionResult = true;
  bool available = true;
  bool startResult = true;
  int permissionRequests = 0;
  int starts = 0;
  int cancels = 0;
  int stops = 0;

  @override
  Stream<AndroidSpeechEvent> get events => _events.stream;

  @override
  String? lastErrorCode;

  void emit(AndroidSpeechEvent event) => _events.add(event);

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<bool> hasPermission() async => permission;

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    permission = requestPermissionResult;
    return requestPermissionResult;
  }

  @override
  Future<bool> start() async {
    starts++;
    return startResult;
  }

  @override
  Future<bool> stop() async {
    stops++;
    return true;
  }

  @override
  Future<bool> cancel() async {
    cancels++;
    return true;
  }

  @override
  Future<void> dispose() async => _events.close();
}

void main() {
  test(
    'resultado parcial y final llegan una sola vez al controlador',
    () async {
      final backend = FakeSpeechBackend();
      final finals = <String>[];
      final controller = SpeechRecognitionController(
        SpeechRecognitionService(backend),
        onFinal: finals.add,
      );
      addTearDown(controller.dispose);

      await controller.listen();
      expect(controller.state.status, SpeechListenStatus.listening);
      expect(backend.starts, 1);

      backend.emit(
        const AndroidSpeechEvent(
          type: AndroidSpeechEventType.partial,
          text: 'NOVA',
        ),
      );
      await pumpEventQueue();
      expect(controller.state.partialText, 'NOVA');

      backend.emit(
        const AndroidSpeechEvent(
          type: AndroidSpeechEventType.finalResult,
          text: 'NOVA, dime la velocidad',
        ),
      );
      await pumpEventQueue();
      expect(controller.state.status, SpeechListenStatus.processing);
      expect(controller.state.finalText, 'NOVA, dime la velocidad');
      expect(finals, ['NOVA, dime la velocidad']);

      backend.emit(
        const AndroidSpeechEvent(
          type: AndroidSpeechEventType.finalResult,
          text: 'NOVA, dime la velocidad',
        ),
      );
      await pumpEventQueue();
      expect(finals, ['NOVA, dime la velocidad']);
    },
  );

  test('permiso denegado no inicia reconocimiento', () async {
    final backend = FakeSpeechBackend()..permission = false;
    final controller = SpeechRecognitionController(
      SpeechRecognitionService(backend),
      onFinal: (_) => fail('No debería enviar texto'),
    );
    addTearDown(controller.dispose);

    backend.requestPermissionResult = false;
    await controller.listen();

    expect(controller.state.status, SpeechListenStatus.error);
    expect(controller.state.errorCode, 'permission_denied');
    expect(backend.starts, 0);
  });

  test('servicio no disponible informa error', () async {
    final backend = FakeSpeechBackend()..available = false;
    final controller = SpeechRecognitionController(
      SpeechRecognitionService(backend),
      onFinal: (_) => fail('No debería enviar texto'),
    );
    addTearDown(controller.dispose);

    await controller.listen();

    expect(controller.state.status, SpeechListenStatus.error);
    expect(controller.state.errorCode, 'service_unavailable');
    expect(backend.starts, 0);
  });

  test('evento de error se refleja en el estado', () async {
    final backend = FakeSpeechBackend();
    final controller = SpeechRecognitionController(
      SpeechRecognitionService(backend),
      onFinal: (_) => fail('No debería enviar texto'),
    );
    addTearDown(controller.dispose);

    await controller.listen();
    backend.emit(
      const AndroidSpeechEvent(
        type: AndroidSpeechEventType.error,
        code: 'no_speech',
        message: 'No se detectó voz.',
      ),
    );
    await pumpEventQueue();

    expect(controller.state.status, SpeechListenStatus.error);
    expect(controller.state.errorCode, 'no_speech');
    expect(controller.state.errorMessage, 'No se detectó voz.');
  });

  test('cancelar deja estado listo y libera backend', () async {
    final backend = FakeSpeechBackend();
    final controller = SpeechRecognitionController(
      SpeechRecognitionService(backend),
      onFinal: (_) => fail('No debería enviar texto'),
    );
    addTearDown(controller.dispose);

    await controller.listen();
    await controller.cancel();

    expect(controller.state.status, SpeechListenStatus.ready);
    expect(backend.cancels, 1);
  });

  test('segunda escucha activa se rechaza', () async {
    final backend = FakeSpeechBackend();
    final controller = SpeechRecognitionController(
      SpeechRecognitionService(backend),
      onFinal: (_) => fail('No debería enviar texto'),
    );
    addTearDown(controller.dispose);

    await controller.listen();
    await controller.listen();

    expect(controller.state.status, SpeechListenStatus.error);
    expect(controller.state.errorCode, 'session_busy');
    expect(backend.starts, 1);
  });

  test('resultado final vacío no envía texto', () async {
    final backend = FakeSpeechBackend();
    final controller = SpeechRecognitionController(
      SpeechRecognitionService(backend),
      onFinal: (_) => fail('No debería enviar texto'),
    );
    addTearDown(controller.dispose);

    await controller.listen();
    backend.emit(
      const AndroidSpeechEvent(type: AndroidSpeechEventType.finalResult),
    );
    await pumpEventQueue();

    expect(controller.state.status, SpeechListenStatus.error);
    expect(controller.state.errorCode, 'empty_result');
  });

  test('permiso revocado al volver cancela la escucha', () async {
    final backend = FakeSpeechBackend();
    final controller = SpeechRecognitionController(
      SpeechRecognitionService(backend),
      onFinal: (_) => fail('No debería enviar texto'),
    );
    addTearDown(controller.dispose);

    await controller.listen();
    backend.permission = false;
    await controller.refreshPermission();

    expect(controller.state.status, SpeechListenStatus.ready);
    expect(backend.cancels, 1);
  });
}
