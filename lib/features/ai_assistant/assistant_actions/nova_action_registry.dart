import '../assistant_intents/intent_type.dart';
import 'nova_action.dart';

class NovaActionRegistry {
  const NovaActionRegistry();

  NovaAction? actionFor(NovaIntentType intent) {
    switch (intent) {
      case NovaIntentType.tripStart:
        return NovaAction.tripStart;
      case NovaIntentType.tripPause:
        return NovaAction.tripPause;
      case NovaIntentType.tripResume:
        return NovaAction.tripResume;
      case NovaIntentType.tripFinish:
        return NovaAction.tripFinish;
      case NovaIntentType.tripReset:
        return NovaAction.tripReset;
      case NovaIntentType.openDash:
        return NovaAction.openDash;
      case NovaIntentType.openMap:
        return NovaAction.openMap;
      case NovaIntentType.openMedia:
        return NovaAction.openMedia;
      case NovaIntentType.mediaPlayPause:
        return NovaAction.mediaPlayPause;
      case NovaIntentType.mediaNext:
        return NovaAction.mediaNext;
      case NovaIntentType.mediaPrevious:
        return NovaAction.mediaPrevious;
      case NovaIntentType.mediaStop:
        return NovaAction.mediaStop;
      case NovaIntentType.whatsappCheck:
        return NovaAction.whatsappCheck;
      case NovaIntentType.whatsappRead:
        return NovaAction.whatsappRead;
      case NovaIntentType.whatsappRepeat:
        return NovaAction.whatsappRepeat;
      case NovaIntentType.whatsappStop:
        return NovaAction.whatsappStop;
      case NovaIntentType.openWaze:
        return NovaAction.openWaze;
      default:
        return null;
    }
  }
}
