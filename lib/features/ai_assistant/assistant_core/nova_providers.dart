import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../presentation/providers/dashboard_providers.dart';
import '../../../presentation/providers/media_player_provider.dart';
import '../../../presentation/providers/settings_providers.dart';
import '../assistant_actions/nova_action_executor.dart';
import '../assistant_actions/nova_policy.dart';
import '../assistant_context/context_collector.dart';
import '../assistant_context/ride_context.dart';
import '../assistant_voice/speech_synthesis_service.dart';
import 'nova_controller.dart';
import 'nova_diagnostics.dart';
import 'nova_state.dart';

final rideContextProvider = Provider<RideContext>((ref) {
  return const RideContextCollector().collect(ref);
});

final novaControllerProvider = StateNotifierProvider<NovaController, NovaState>(
  (ref) {
    final controller = NovaController(
      contextReader: () => ref.read(rideContextProvider),
      speech: SpeechSynthesisService(errorLog: SpeechSynthesisErrorLog()),
      logger: ref.read(novaDiagnosticLoggerProvider),
      actions: RiverpodNovaActionExecutor(ref),
      policyReader: () => NovaPolicyContext(
        ride: ref.read(rideContextProvider),
        mediaConnected: ref.read(mediaPlayerProvider).connected,
        mediaVoiceEnabled: ref.read(appSettingsProvider).novaMediaVoiceEnabled,
        notificationsAllowed: ref
            .read(notificationSafetyProvider)
            .actionsAllowed,
        whatsappReadingEnabled: ref
            .read(appSettingsProvider)
            .novaWhatsappReadingEnabled,
      ),
    );
    unawaited(controller.initialize());
    return controller;
  },
);
