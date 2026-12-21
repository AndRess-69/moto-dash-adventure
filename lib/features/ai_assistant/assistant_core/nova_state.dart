import 'package:flutter/foundation.dart';

enum NovaStatus { available, processing, speaking, error }

enum NovaMessageRole { user, assistant }

@immutable
class NovaMessage {
  const NovaMessage({required this.role, required this.text, required this.at});

  final NovaMessageRole role;
  final String text;
  final DateTime at;
}

@immutable
class NovaState {
  const NovaState({
    this.status = NovaStatus.available,
    this.messages = const <NovaMessage>[],
    this.ttsAvailable = false,
    this.error,
  });

  final NovaStatus status;
  final List<NovaMessage> messages;
  final bool ttsAvailable;
  final String? error;

  NovaState copyWith({
    NovaStatus? status,
    List<NovaMessage>? messages,
    bool? ttsAvailable,
    Object? error = _sentinel,
  }) {
    return NovaState(
      status: status ?? this.status,
      messages: messages ?? this.messages,
      ttsAvailable: ttsAvailable ?? this.ttsAvailable,
      error: identical(error, _sentinel) ? this.error : error as String?,
    );
  }

  static const Object _sentinel = Object();
}
