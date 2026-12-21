import '../../../data/device/android_notification_service.dart';
import 'whatsapp_message.dart';

abstract class WhatsappMessageSource {
  Future<bool> isAccessGranted();

  Future<void> openAccessSettings();

  Future<bool> setEnabled(bool enabled);

  Future<List<WhatsappMessage>> pending();

  Future<bool> remove(String id);

  Future<void> clear();
}

class NativeWhatsappMessageSource implements WhatsappMessageSource {
  NativeWhatsappMessageSource(this._service);

  final AndroidNotificationService _service;

  @override
  Future<bool> isAccessGranted() => _service.isAccessGranted();

  @override
  Future<void> openAccessSettings() => _service.openAccessSettings();

  @override
  Future<bool> setEnabled(bool enabled) =>
      _service.setWhatsappIntegration(enabled);

  @override
  Future<List<WhatsappMessage>> pending() async {
    final raw = await _service.getWhatsappMessages();
    return raw
        .map(_messageFromMap)
        .whereType<WhatsappMessage>()
        .toList(growable: false);
  }

  @override
  Future<bool> remove(String id) => _service.removeWhatsappMessage(id);

  @override
  Future<void> clear() async {
    await _service.clearWhatsappMessages();
  }

  WhatsappMessage? _messageFromMap(Map<String, dynamic> map) {
    final id = (map['id'] as String?)?.trim();
    if (id == null || id.isEmpty) return null;
    final sender = (map['sender'] as String?)?.trim();
    final content = (map['content'] as String?)?.trim();
    final contentAvailable =
        map['contentAvailable'] as bool? ??
        (content != null && content.isNotEmpty);
    final postTime = (map['postTime'] as num?)?.toInt();
    return WhatsappMessage(
      id: id,
      sender: (sender != null && sender.isNotEmpty) ? sender : 'WhatsApp',
      content: (content != null && content.isEmpty) ? null : content,
      contentAvailable: contentAvailable,
      receivedAt: DateTime.fromMillisecondsSinceEpoch(
        postTime ?? DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }
}

class UnavailableWhatsappMessageSource implements WhatsappMessageSource {
  const UnavailableWhatsappMessageSource();

  @override
  Future<bool> isAccessGranted() async => false;

  @override
  Future<void> openAccessSettings() async {}

  @override
  Future<bool> setEnabled(bool enabled) async => false;

  @override
  Future<List<WhatsappMessage>> pending() async => const [];

  @override
  Future<bool> remove(String id) async => false;

  @override
  Future<void> clear() async {}
}
