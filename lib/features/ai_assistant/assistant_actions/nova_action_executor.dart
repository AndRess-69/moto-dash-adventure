import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/device/android_device_bridge.dart';
import '../../../presentation/providers/media_player_provider.dart';
import '../../../presentation/providers/trip_providers.dart';
import '../assistant_messages/whatsapp_message_providers.dart';
import '../assistant_messages/whatsapp_message_reader.dart';
import 'nova_action.dart';
import 'nova_navigation_provider.dart';

class RiverpodNovaActionExecutor extends NovaActionExecutor {
  const RiverpodNovaActionExecutor(this._ref);

  final Ref _ref;

  @override
  Future<NovaActionResult> execute(NovaActionRequest request) async {
    try {
      switch (request.action) {
        case NovaAction.tripStart:
          await _ref.read(manualTripProvider.notifier).start();
          return const NovaActionResult(true, 'Viaje iniciado.');
        case NovaAction.tripPause:
          await _ref.read(manualTripProvider.notifier).pause();
          return const NovaActionResult(true, 'Viaje pausado.');
        case NovaAction.tripResume:
          await _ref.read(manualTripProvider.notifier).resume();
          return const NovaActionResult(true, 'Viaje reanudado.');
        case NovaAction.tripFinish:
          await _ref.read(manualTripProvider.notifier).finish();
          return const NovaActionResult(true, 'Viaje finalizado.');
        case NovaAction.tripReset:
          await _ref.read(manualTripProvider.notifier).resetTrip();
          return const NovaActionResult(true, 'Viaje reiniciado.');
        case NovaAction.openDash:
          return _openPage(NovaPage.dash, 'Abriendo DASH.');
        case NovaAction.openMap:
          return _openPage(NovaPage.map, 'Abriendo MAPA.');
        case NovaAction.openMedia:
          return _openPage(NovaPage.media, 'Abriendo MEDIA.');
        case NovaAction.mediaPlayPause:
          await _ref.read(mediaPlayerProvider.notifier).togglePlay();
          return const NovaActionResult(true, 'Reproducción alternada.');
        case NovaAction.mediaNext:
          await _ref.read(mediaPlayerProvider.notifier).next();
          return const NovaActionResult(true, 'Siguiente pista.');
        case NovaAction.mediaPrevious:
          await _ref.read(mediaPlayerProvider.notifier).previous();
          return const NovaActionResult(true, 'Pista anterior.');
        case NovaAction.mediaStop:
          await _ref.read(mediaPlayerProvider.notifier).pause();
          return const NovaActionResult(true, 'Reproducción detenida.');
        case NovaAction.whatsappCheck:
          return _whatsappResult(
            await _ref.read(whatsappMessageReaderProvider).check(),
          );
        case NovaAction.whatsappRead:
          return _whatsappResult(
            await _ref
                .read(whatsappMessageReaderProvider)
                .read(all: request.allMessages),
          );
        case NovaAction.whatsappRepeat:
          return _whatsappResult(
            await _ref.read(whatsappMessageReaderProvider).repeat(),
          );
        case NovaAction.whatsappStop:
          return _whatsappResult(
            await _ref.read(whatsappMessageReaderProvider).stop(),
          );
        case NovaAction.openWaze:
          final opened = await AndroidDeviceBridge.openWazeNavigation(
            request.latitude!,
            request.longitude!,
          );
          return NovaActionResult(
            opened,
            opened
                ? 'Abriendo Waze con tu ubicación actual.'
                : 'No se pudo abrir Waze.',
          );
        case NovaAction.openSettings:
        case NovaAction.openNotifications:
          return const NovaActionResult(false, 'Acción no autorizada.');
      }
    } catch (_) {
      return const NovaActionResult(false, 'No pude completar la acción.');
    }
  }

  NovaActionResult _whatsappResult(WhatsappReadResult result) {
    final ok =
        result.status != WhatsappReadStatus.disabled &&
        result.status != WhatsappReadStatus.noAccess;
    return NovaActionResult(ok, result.text);
  }

  NovaActionResult _openPage(NovaPage page, String message) {
    final handler = _ref.read(novaNavigationHandlerProvider);
    if (handler == null) {
      return const NovaActionResult(false, 'Navegación no disponible.');
    }
    handler.openPage(page);
    return NovaActionResult(true, message);
  }
}
