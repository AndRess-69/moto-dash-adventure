import 'package:flutter/foundation.dart';

import 'intent_type.dart';

@immutable
class NovaIntent {
  const NovaIntent({required this.type, this.raw = '', this.confidence = 1.0});

  final NovaIntentType type;
  final String raw;
  final double confidence;
}
