import '../assistant_context/ride_context.dart';
import 'nova_action.dart';

class NovaPolicyContext {
  const NovaPolicyContext({
    required this.ride,
    required this.mediaConnected,
    required this.notificationsAllowed,
    this.mediaVoiceEnabled = true,
    this.whatsappReadingEnabled = true,
  });

  final RideContext ride;
  final bool mediaConnected;
  final bool notificationsAllowed;
  final bool mediaVoiceEnabled;
  final bool whatsappReadingEnabled;
}

class NovaActionDecision {
  const NovaActionDecision({
    required this.allowed,
    required this.reason,
    this.requiresConfirmation = false,
  });

  final bool allowed;
  final String reason;
  final bool requiresConfirmation;
}

class NovaPolicy {
  const NovaPolicy({this.movementSpeedKmh = 5});

  final double movementSpeedKmh;

  bool isMoving(RideContext ride) =>
      ride.hasUsableSpeed && (ride.speedKmh ?? 0) > movementSpeedKmh;

  bool requiresConfirmation(NovaAction action) =>
      action == NovaAction.tripFinish ||
      action == NovaAction.tripReset ||
      action == NovaAction.openWaze;
}

class NovaActionValidator {
  const NovaActionValidator([this.policy = const NovaPolicy()]);

  final NovaPolicy policy;

  NovaActionDecision validate(NovaAction action, NovaPolicyContext context) {
    if (action == NovaAction.openSettings) {
      return const NovaActionDecision(
        allowed: false,
        reason: 'Los ajustes críticos no se pueden cambiar por voz.',
      );
    }
    if (action == NovaAction.openNotifications) {
      return context.notificationsAllowed
          ? const NovaActionDecision(
              allowed: true,
              reason: 'Acciones de notificaciones permitidas.',
            )
          : const NovaActionDecision(
              allowed: false,
              reason: 'Las notificaciones están bloqueadas por seguridad.',
            );
    }
    final whatsappReadAction =
        action == NovaAction.whatsappCheck ||
        action == NovaAction.whatsappRead ||
        action == NovaAction.whatsappRepeat;
    if (whatsappReadAction) {
      if (!context.notificationsAllowed) {
        return const NovaActionDecision(
          allowed: false,
          reason:
              'Lectura bloqueada por seguridad mientras estás en movimiento.',
        );
      }
      if (!context.whatsappReadingEnabled) {
        return const NovaActionDecision(
          allowed: false,
          reason: 'Lectura de WhatsApp desactivada en ajustes.',
        );
      }
      return const NovaActionDecision(
        allowed: true,
        reason: 'Lectura de WhatsApp permitida bajo demanda.',
      );
    }
    if (action == NovaAction.openWaze && policy.isMoving(context.ride)) {
      return const NovaActionDecision(
        allowed: false,
        reason: 'Detén la moto antes de abrir un destino.',
      );
    }
    if (action == NovaAction.openWaze && !context.ride.hasValidCoordinates) {
      return const NovaActionDecision(
        allowed: false,
        reason: 'No hay coordenadas válidas de la app.',
      );
    }
    final mediaAction =
        action == NovaAction.mediaPlayPause ||
        action == NovaAction.mediaNext ||
        action == NovaAction.mediaPrevious ||
        action == NovaAction.mediaStop;
    if (mediaAction && !context.mediaVoiceEnabled) {
      return const NovaActionDecision(
        allowed: false,
        reason: 'Control multimedia por voz desactivado en ajustes.',
      );
    }
    if (mediaAction && !context.mediaConnected) {
      return const NovaActionDecision(
        allowed: false,
        reason: 'No hay una sesión multimedia conectada.',
      );
    }
    return NovaActionDecision(
      allowed: true,
      reason: 'Acción permitida.',
      requiresConfirmation: policy.requiresConfirmation(action),
    );
  }
}
