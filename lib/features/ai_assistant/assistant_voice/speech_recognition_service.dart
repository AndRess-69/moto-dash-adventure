import 'dart:async';

import '../../../data/device/android_speech_recognition_service.dart';

export '../../../data/device/android_speech_recognition_service.dart'
    show AndroidSpeechEvent, AndroidSpeechEventType;

abstract class SpeechRecognitionBackend {
  Stream<AndroidSpeechEvent> get events;

  String? get lastErrorCode => null;

  Future<bool> isAvailable();

  Future<bool> hasPermission();

  Future<bool> requestPermission();

  Future<bool> start();

  Future<bool> stop();

  Future<bool> cancel();

  Future<void> dispose();
}

class NativeSpeechRecognitionBackend implements SpeechRecognitionBackend {
  NativeSpeechRecognitionBackend([AndroidSpeechRecognitionService? service])
    : _service = service ?? _UnavailableSpeechRecognitionService();

  final AndroidSpeechRecognitionService _service;

  factory NativeSpeechRecognitionBackend.android() {
    return NativeSpeechRecognitionBackend(
      AndroidSpeechRecognitionService.instance,
    );
  }

  @override
  Stream<AndroidSpeechEvent> get events => _service.events;

  @override
  String? get lastErrorCode => _service.lastErrorCode;

  @override
  Future<bool> isAvailable() => _service.isAvailable();

  @override
  Future<bool> hasPermission() => _service.hasPermission();

  @override
  Future<bool> requestPermission() => _service.requestPermission();

  @override
  Future<bool> start() => _service.start();

  @override
  Future<bool> stop() => _service.stop();

  @override
  Future<bool> cancel() => _service.cancel();

  @override
  Future<void> dispose() => _service.dispose();
}

class _UnavailableSpeechRecognitionService
    implements AndroidSpeechRecognitionService {
  _UnavailableSpeechRecognitionService();

  @override
  Stream<AndroidSpeechEvent> get events => const Stream.empty();

  @override
  String? lastErrorCode;

  @override
  Future<bool> isAvailable() async => false;

  @override
  Future<bool> hasPermission() async => false;

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<bool> start() async => false;

  @override
  Future<bool> stop() async => false;

  @override
  Future<bool> cancel() async => false;

  @override
  Future<void> dispose() async {}
}

class SpeechRecognitionService {
  SpeechRecognitionService([SpeechRecognitionBackend? backend])
    : _backend = backend ?? NativeSpeechRecognitionBackend.android();

  final SpeechRecognitionBackend _backend;

  Stream<AndroidSpeechEvent> get events => _backend.events;

  String? get lastErrorCode => _backend.lastErrorCode;

  Future<bool> isAvailable() => _backend.isAvailable();

  Future<bool> hasPermission() => _backend.hasPermission();

  Future<bool> requestPermission() => _backend.requestPermission();

  Future<bool> start() => _backend.start();

  Future<bool> stop() => _backend.stop();

  Future<bool> cancel() => _backend.cancel();

  Future<void> dispose() => _backend.dispose();
}
