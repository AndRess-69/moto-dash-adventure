class WhatsappMessage {
  const WhatsappMessage({
    required this.id,
    required this.sender,
    this.content,
    required this.contentAvailable,
    required this.receivedAt,
  });

  final String id;
  final String sender;
  final String? content;
  final bool contentAvailable;
  final DateTime receivedAt;

  String get preview {
    if (!contentAvailable || content == null || content!.trim().isEmpty) {
      return 'Contenido no disponible en la notificación.';
    }
    return content!.trim();
  }
}
