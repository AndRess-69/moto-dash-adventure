import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moto_dash_adventure/domain/models/trip_session.dart';
import 'package:moto_dash_adventure/features/ai_assistant/ai_assistant.dart';
import 'package:moto_dash_adventure/presentation/providers/settings_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _now = DateTime(2026, 12, 18, 10, 0);

class _FakeSpeechBackend implements SpeechRecognitionBackend {
  final StreamController<AndroidSpeechEvent> _events =
      StreamController<AndroidSpeechEvent>.broadcast(sync: true);

  bool permission = true;
  int starts = 0;
  int cancels = 0;

  @override
  String? lastErrorCode;

  @override
  Stream<AndroidSpeechEvent> get events => _events.stream;

  void emit(AndroidSpeechEvent event) => _events.add(event);

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<bool> hasPermission() async => permission;

  @override
  Future<bool> requestPermission() async => permission;

  @override
  Future<bool> start() async {
    starts++;
    return true;
  }

  @override
  Future<bool> stop() async => true;

  @override
  Future<bool> cancel() async {
    cancels++;
    return true;
  }

  @override
  Future<void> dispose() async => _events.close();
}

class _FakeVoiceBackend extends VoiceSynthesisBackend {
  const _FakeVoiceBackend();

  @override
  Future<bool> isAvailable() async => false;

  @override
  Future<void> speak(String text) async {}

  @override
  Future<void> stop() async {}
}

class _FakeTimerHandle extends NovaTimerHandle {
  _FakeTimerHandle(this.onCancel) : super(() => onCancel());

  final VoidCallback onCancel;
}

class _FakeScheduler extends NovaTimerScheduler {
  final List<Duration> durations = <Duration>[];
  void Function()? callback;
  bool cancelled = false;

  @override
  NovaTimerHandle schedule(Duration duration, void Function() callback) {
    durations.add(duration);
    this.callback = callback;
    cancelled = false;
    return _FakeTimerHandle(() => cancelled = true);
  }

  void fire() => callback?.call();
}

class _FakeWhatsappSource implements WhatsappMessageSource {
  bool access = true;
  bool enabled = false;

  @override
  Future<bool> isAccessGranted() async => access;

  @override
  Future<void> openAccessSettings() async {}

  @override
  Future<bool> setEnabled(bool value) async {
    if (value && !access) return false;
    enabled = value;
    return value;
  }

  @override
  Future<List<WhatsappMessage>> pending() async => const [];

  @override
  Future<bool> remove(String id) async => false;

  @override
  Future<void> clear() async {}
}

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

({
  ProviderContainer container,
  _FakeScheduler scheduler,
  _FakeSpeechBackend speech,
})
_setup({bool novaEnabled = true, bool micEnabled = true}) {
  SharedPreferences.setMockInitialValues({
    'nova_enabled_v1': novaEnabled,
    'nova_mic_enabled_v1': micEnabled,
  });
  final speechBackend = _FakeSpeechBackend();
  final scheduler = _FakeScheduler();
  final nova = NovaController(
    contextReader: _context,
    speech: const SpeechSynthesisService(backend: _FakeVoiceBackend()),
    now: () => _now,
  );
  final container = ProviderContainer(
    overrides: [
      novaControllerProvider.overrideWith((ref) => nova),
      novaFollowupSchedulerProvider.overrideWithValue(scheduler),
      speechRecognitionProvider.overrideWith(
        (ref) => SpeechRecognitionController(
          SpeechRecognitionService(speechBackend),
          onFinal: (text) => unawaited(
            ref
                .read(novaActivationRouterProvider.notifier)
                .handleRecognizedText(text),
          ),
          onStateChanged: (state) => ref
              .read(novaActivationRouterProvider.notifier)
              .syncSpeechState(state),
        ),
      ),
    ],
  );
  addTearDown(container.dispose);
  return (container: container, scheduler: scheduler, speech: speechBackend);
}

void main() {
  test(
    'activación por micrófono abre panel y evita sesión duplicada',
    () async {
      final setup = _setup();
      final router = setup.container.read(
        novaActivationRouterProvider.notifier,
      );

      final started = await router.activateMic();
      expect(started, isTrue);
      expect(setup.speech.starts, 1);
      expect(setup.container.read(novaPanelOpenProvider), isTrue);
      expect(router.state.phase, NovaConversationPhase.listening);

      await router.activateMic();
      expect(setup.speech.starts, 1);
      expect(router.state.errorCode, 'session_busy');
    },
  );

  test('respuesta abre ventana de 10 segundos y cierra al vencer', () async {
    final setup = _setup();
    final router = setup.container.read(novaActivationRouterProvider.notifier);

    await router.submitText('¿A qué velocidad voy?');
    await pumpEventQueue();

    expect(setup.scheduler.durations, [const Duration(seconds: 10)]);
    expect(router.state.phase, NovaConversationPhase.followup);
    expect(setup.container.read(novaPanelOpenProvider), isTrue);

    setup.scheduler.fire();

    expect(router.state.phase, NovaConversationPhase.ready);
    expect(setup.container.read(novaPanelOpenProvider), isFalse);
  });

  test('error busy permite reintentar sin sesión pegada', () async {
    final setup = _setup();
    final router = setup.container.read(novaActivationRouterProvider.notifier);

    await router.activateMic();
    setup.speech.emit(
      const AndroidSpeechEvent(
        type: AndroidSpeechEventType.error,
        code: 'busy',
      ),
    );
    await pumpEventQueue();

    expect(router.state.phase, NovaConversationPhase.error);
    expect(router.state.errorCode, 'busy');
    expect(setup.container.read(speechRecognitionProvider).canListen, isTrue);

    await router.activateMic();
    expect(setup.speech.starts, 2);
  });

  test('micrófono desactivado no abre reconocimiento', () async {
    final setup = _setup(micEnabled: false);
    setup.container.read(appSettingsProvider);
    await pumpEventQueue();
    final router = setup.container.read(novaActivationRouterProvider.notifier);

    final started = await router.activateMic();

    expect(started, isFalse);
    expect(setup.speech.starts, 0);
    expect(router.state.phase, NovaConversationPhase.permissionRequired);
    expect(router.state.errorCode, 'mic_disabled');
  });

  test('WhatsApp solo se activa si el permiso real está concedido', () async {
    final source = _FakeWhatsappSource();
    final reader = WhatsappMessageReader(source);

    source.access = false;
    expect(await reader.syncWithSetting(true), isFalse);
    expect(reader.enabled, isFalse);

    source.access = true;
    expect(await reader.syncWithSetting(true), isTrue);
    expect(reader.enabled, isTrue);

    expect(await reader.syncWithSetting(false), isFalse);
    expect(reader.enabled, isFalse);
  });
}
