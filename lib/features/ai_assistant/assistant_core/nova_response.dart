import 'package:flutter/foundation.dart';

import '../assistant_context/data_provenance.dart';

@immutable
class NovaResponse {
  const NovaResponse({
    required this.text,
    this.speak = true,
    this.provenance = DataProvenance.unavailable,
  });

  final String text;
  final bool speak;
  final DataProvenance provenance;

  static const NovaResponse unknown = NovaResponse(
    text:
        'No entendí la consulta. Puedes preguntarme por tu velocidad o tu viaje.',
  );
}
