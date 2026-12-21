import '../../../data/device/voice_guidance_service.dart';

abstract class VoiceSynthesisBackend {
  const VoiceSynthesisBackend();

  Future<bool> isAvailable();
  Future<void> speak(String text);
  Future<void> stop();
}

class NativeVoiceSynthesisBackend extends VoiceSynthesisBackend {
  const NativeVoiceSynthesisBackend();

  @override
  Future<bool> isAvailable() => VoiceGuidanceService.isAvailable();

  @override
  Future<void> speak(String text) =>
      VoiceGuidanceService.speak(text, waitForCompletion: true);

  @override
  Future<void> stop() => VoiceGuidanceService.stop();
}

class SpeechSynthesisErrorLog {
  String? code;
  String? message;

  void record(String nextCode, String nextMessage) {
    code = nextCode;
    message = nextMessage;
  }

  void clear() {
    code = null;
    message = null;
  }
}

class SpeechSynthesisDiagnostics {
  static String? get lastErrorCode => VoiceGuidanceService.lastErrorCode;

  static String? get lastErrorMessage => VoiceGuidanceService.lastErrorMessage;

  static void clear() => VoiceGuidanceService.clearLastError();
}

class SpeechSynthesisService {
  const SpeechSynthesisService({VoiceSynthesisBackend? backend, this.errorLog})
    : _backend = backend ?? const NativeVoiceSynthesisBackend();

  final VoiceSynthesisBackend _backend;
  final SpeechSynthesisErrorLog? errorLog;

  String? get lastErrorCode =>
      errorLog?.code ?? SpeechSynthesisDiagnostics.lastErrorCode;

  String? get lastErrorMessage =>
      errorLog?.message ?? SpeechSynthesisDiagnostics.lastErrorMessage;

  Future<bool> isAvailable() async {
    try {
      return await _backend.isAvailable();
    } catch (_) {
      return false;
    }
  }

  Future<void> speak(String text) async {
    final phrase = text.trim();
    if (phrase.isEmpty) return;
    errorLog?.clear();
    SpeechSynthesisDiagnostics.clear();
    try {
      await _backend.speak(phrase);
    } catch (error) {
      const code = 'speak_failed';
      final message = error.toString();
      errorLog?.record(code, message);
      return;
    }
  }

  Future<void> stop() async {
    try {
      await _backend.stop();
    } catch (_) {
      return;
    }
  }
}
