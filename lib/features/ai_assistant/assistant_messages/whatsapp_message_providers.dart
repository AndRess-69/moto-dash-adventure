import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/device/android_notification_service.dart';
import '../../../presentation/providers/service_providers.dart';
import 'whatsapp_message_reader.dart';
import 'whatsapp_message_source.dart';

final whatsappMessageSourceProvider = Provider<WhatsappMessageSource>((ref) {
  final service = ref.read(notificationServiceProvider);
  if (service is AndroidNotificationService) {
    return NativeWhatsappMessageSource(service);
  }
  return const UnavailableWhatsappMessageSource();
});

final whatsappMessageReaderProvider = Provider<WhatsappMessageReader>((ref) {
  final reader = WhatsappMessageReader(ref.read(whatsappMessageSourceProvider));
  ref.onDispose(() => unawaited(reader.setEnabled(false)));
  return reader;
});
