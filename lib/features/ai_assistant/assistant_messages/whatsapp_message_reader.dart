import 'whatsapp_message.dart';
import 'whatsapp_message_source.dart';

enum WhatsappReadStatus {
  disabled,
  noAccess,
  noMessages,
  messages,
  contentUnavailable,
  stopped,
}

class WhatsappReadResult {
  const WhatsappReadResult({
    required this.status,
    required this.text,
    this.count = 0,
  });

  final WhatsappReadStatus status;
  final String text;
  final int count;
}

class WhatsappMessageReader {
  WhatsappMessageReader(this._source);

  final WhatsappMessageSource _source;
  List<WhatsappMessage> _pending = const [];
  WhatsappMessage? _last;
  bool _enabled = false;

  bool get enabled => _enabled;
  int get pendingCount => _pending.length;

  Future<bool> isAccessGranted() => _source.isAccessGranted();

  Future<void> openAccessSettings() => _source.openAccessSettings();

  Future<bool> setEnabled(bool enabled) async {
    final accepted = await _source.setEnabled(enabled);
    _enabled = enabled && accepted;
    if (!_enabled) {
      _pending = const [];
      _last = null;
      await _source.clear();
    }
    return _enabled;
  }

  Future<bool> syncWithSetting(bool desiredEnabled) async {
    final access = await isAccessGranted();
    if (!desiredEnabled || !access) return setEnabled(false);
    if (_enabled) {
      await _reload();
      return true;
    }
    return setEnabled(true);
  }

  Future<WhatsappReadResult> check() async {
    final guard = await _guard();
    if (guard != null) return guard;
    await _reload();
    if (_pending.isEmpty) {
      return const WhatsappReadResult(
        status: WhatsappReadStatus.noMessages,
        text: 'No hay mensajes de WhatsApp pendientes.',
      );
    }
    final senders = _senderList();
    return WhatsappReadResult(
      status: WhatsappReadStatus.messages,
      count: _pending.length,
      text: _pending.length == 1
          ? 'Tienes un mensaje pendiente de $senders.'
          : 'Tienes ${_pending.length} mensajes pendientes de $senders.',
    );
  }

  Future<WhatsappReadResult> read({bool all = false}) async {
    final guard = await _guard();
    if (guard != null) return guard;
    await _reload();
    if (_pending.isEmpty) {
      return const WhatsappReadResult(
        status: WhatsappReadStatus.noMessages,
        text: 'No hay mensajes de WhatsApp pendientes.',
      );
    }
    if (all) {
      final selected = _pending.take(3).toList(growable: false);
      final parts = <String>[];
      for (final message in selected) {
        parts.add('${message.sender}: ${message.preview}');
        await _consume(message);
      }
      return WhatsappReadResult(
        status: WhatsappReadStatus.messages,
        count: selected.length,
        text: 'Mensajes: ${parts.join(' · ')}',
      );
    }
    final message = _pending.first;
    await _consume(message);
    if (!message.contentAvailable) {
      return WhatsappReadResult(
        status: WhatsappReadStatus.contentUnavailable,
        count: 1,
        text:
            'Hay un mensaje de ${message.sender}, pero Android no expone su contenido.',
      );
    }
    return WhatsappReadResult(
      status: WhatsappReadStatus.messages,
      count: 1,
      text: '${message.sender} dice: ${message.preview}',
    );
  }

  Future<WhatsappReadResult> repeat() async {
    final guard = await _guard();
    if (guard != null) return guard;
    final message = _last;
    if (message == null) {
      return const WhatsappReadResult(
        status: WhatsappReadStatus.noMessages,
        text: 'No acabo de leer ningún mensaje.',
      );
    }
    if (!message.contentAvailable) {
      return WhatsappReadResult(
        status: WhatsappReadStatus.contentUnavailable,
        count: 1,
        text:
            'El último mensaje era de ${message.sender}, pero su contenido no estaba disponible.',
      );
    }
    return WhatsappReadResult(
      status: WhatsappReadStatus.messages,
      count: 1,
      text: 'Repito: ${message.sender} dice: ${message.preview}',
    );
  }

  Future<WhatsappReadResult> stop() async {
    _pending = const [];
    _last = null;
    await _source.clear();
    return const WhatsappReadResult(
      status: WhatsappReadStatus.stopped,
      text: 'Lectura de WhatsApp detenida.',
    );
  }

  Future<WhatsappReadResult?> _guard() async {
    if (!_enabled) {
      return const WhatsappReadResult(
        status: WhatsappReadStatus.disabled,
        text: 'Lectura de WhatsApp desactivada en ajustes.',
      );
    }
    if (!await _source.isAccessGranted()) {
      return const WhatsappReadResult(
        status: WhatsappReadStatus.noAccess,
        text: 'Falta permiso de acceso a notificaciones para leer WhatsApp.',
      );
    }
    return null;
  }

  Future<void> _reload() async {
    final incoming = await _source.pending();
    final merged = <String, WhatsappMessage>{};
    for (final message in _pending) {
      merged[message.id] = message;
    }
    for (final message in incoming) {
      merged[message.id] = message;
    }
    final sorted = merged.values.toList()
      ..sort((a, b) => b.receivedAt.compareTo(a.receivedAt));
    _pending = sorted.take(8).toList(growable: false);
  }

  Future<void> _consume(WhatsappMessage message) async {
    _pending = _pending.where((item) => item.id != message.id).toList();
    _last = message;
    await _source.remove(message.id);
    if (_pending.isEmpty) await _source.clear();
  }

  String _senderList() {
    final senders = <String>[];
    for (final message in _pending) {
      if (!senders.contains(message.sender)) senders.add(message.sender);
    }
    return senders.take(3).join(', ');
  }
}
