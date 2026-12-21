enum NovaAction {
  tripStart,
  tripPause,
  tripResume,
  tripFinish,
  tripReset,
  openDash,
  openMap,
  openMedia,
  mediaPlayPause,
  mediaNext,
  mediaPrevious,
  mediaStop,
  whatsappCheck,
  whatsappRead,
  whatsappRepeat,
  whatsappStop,
  openWaze,
  openSettings,
  openNotifications,
}

enum NovaPage { dash, map, media }

class NovaActionRequest {
  const NovaActionRequest({
    required this.action,
    this.latitude,
    this.longitude,
    this.confirmed = false,
    this.allMessages = false,
  });

  final NovaAction action;
  final double? latitude;
  final double? longitude;
  final bool confirmed;
  final bool allMessages;

  NovaActionRequest copyWith({bool? confirmed, bool? allMessages}) =>
      NovaActionRequest(
        action: action,
        latitude: latitude,
        longitude: longitude,
        confirmed: confirmed ?? this.confirmed,
        allMessages: allMessages ?? this.allMessages,
      );
}

class NovaActionResult {
  const NovaActionResult(this.ok, this.message);

  final bool ok;
  final String message;
}

abstract class NovaNavigationHandler {
  const NovaNavigationHandler();

  void openPage(NovaPage page);
}

abstract class NovaActionExecutor {
  const NovaActionExecutor();

  Future<NovaActionResult> execute(NovaActionRequest request);
}
