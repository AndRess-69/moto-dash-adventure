import 'package:flutter/foundation.dart';

import 'intent.dart';
import 'intent_type.dart';

class LocalIntentParser {
  const LocalIntentParser();

  NovaIntent parse(String input) {
    final text = _normalize(input);
    if (text.isEmpty) {
      return NovaIntent(type: NovaIntentType.unknown, raw: input);
    }
    for (final rule in _rules) {
      if (rule.pattern.hasMatch(text)) {
        return NovaIntent(type: rule.type, raw: input);
      }
    }
    return NovaIntent(type: NovaIntentType.unknown, raw: input);
  }

  String _normalize(String input) {
    return input
        .toLowerCase()
        .replaceAll('¿', ' ')
        .replaceAll('?', ' ')
        .replaceAll('¡', ' ')
        .replaceAll('!', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static final List<_Rule> _rules = [
    _Rule(
      NovaIntentType.tripReset,
      RegExp(r'(reiniciar|borrar|resetear)\s+(el\s+)?(viaje|trip)'),
    ),
    _Rule(
      NovaIntentType.tripFinish,
      RegExp(r'(finalizar|terminar|detener)\s+(el\s+)?(viaje|trip)'),
    ),
    _Rule(NovaIntentType.tripPause, RegExp(r'pausar\s+(el\s+)?(viaje|trip)')),
    _Rule(
      NovaIntentType.tripResume,
      RegExp(r'(reanudar|continuar)\s+(el\s+)?(viaje|trip)'),
    ),
    _Rule(
      NovaIntentType.tripStart,
      RegExp(r'(iniciar|empezar|comenzar|arrancar)\s+(el\s+)?(viaje|trip)'),
    ),
    _Rule(
      NovaIntentType.whatsappStop,
      RegExp(
        r'(deja|det[eé]n|para|parar|corta)\s+(de\s+)?leer(\s+(los\s+)?(mensajes|whatsapp))?',
      ),
    ),
    _Rule(
      NovaIntentType.whatsappCheck,
      RegExp(
        r'((tengo|hay)\s+(mensajes?|whats(app)?)|qui[eé]n\s+me\s+escribi[oó])',
      ),
    ),
    _Rule(
      NovaIntentType.whatsappRepeat,
      RegExp(r'\b(repite|repetir|otra vez)\b'),
    ),
    _Rule(
      NovaIntentType.whatsappRead,
      RegExp(
        r'(lee|leer|l[eé]elo|l[eé]elos|mu[eé]strame|dime)\s+(el\s+|los\s+|las\s+)?([uú]?ltimo|[uú]?ltima|mensaje|mensajes|pendientes|whatsapp|whats|contenido)',
      ),
    ),
    _Rule(
      NovaIntentType.q58Status,
      RegExp(r'(\bq58\b|bot[oó]n\s+del\s+auricular|auricular)'),
    ),
    _Rule(
      NovaIntentType.mediaStop,
      RegExp(
        r'(det[eé]n|para|parar|pausa)\s+(la\s+)?(m[uú]sica|reproducci[oó]n|canci[oó]n|pista)',
      ),
    ),
    _Rule(
      NovaIntentType.mediaNext,
      RegExp(r'((siguiente|avanzar)\s+(canci[oó]n|pista|track)|next)'),
    ),
    _Rule(
      NovaIntentType.mediaPrevious,
      RegExp(
        r'((anterior|retroceder)\s+(canci[oó]n|pista|track)|pista anterior|previous)',
      ),
    ),
    _Rule(
      NovaIntentType.mediaPlayPause,
      RegExp(
        r'(reproducir|reproduce|play|poner\s+m[uú]sica|pausar\s+m[uú]sica|continuar\s+(la\s+)?(m[uú]sica|reproducci[oó]n)|contin[uú]a\s+(la\s+)?(m[uú]sica|reproducci[oó]n)|pause)',
      ),
    ),
    _Rule(NovaIntentType.openWaze, RegExp(r'\bwaze\b')),
    _Rule(
      NovaIntentType.openDash,
      RegExp(
        r'(abrir|ir al|ir a|mostrar|ver)\s+(el\s+)?(dash|instrumentos|panel)',
      ),
    ),
    _Rule(
      NovaIntentType.openMap,
      RegExp(r'(abrir|ir al|ir a|mostrar|ver)\s+(el\s+)?(mapa|navegaci[oó]n)'),
    ),
    _Rule(
      NovaIntentType.openMedia,
      RegExp(
        r'(abrir|ir al|ir a|mostrar|ver)\s+(el\s+)?(media|multimedia|m[uú]sica)',
      ),
    ),
    _Rule(
      NovaIntentType.notificationAction,
      RegExp(r'(notificaci[oó]n|notificaciones|responder|descartar)'),
    ),
    _Rule(
      NovaIntentType.tripMax,
      RegExp(r'(velocidad\s+(m[aá]xima|maxima)|m[aá]xima|maxima|pico)'),
    ),
    _Rule(
      NovaIntentType.tripAverage,
      RegExp(r'(promedio|velocidad\s+media|media\s+de\s+velocidad|average)'),
    ),
    _Rule(
      NovaIntentType.tripElapsed,
      RegExp(r'(tiempo|duraci[oó]n|cu[aá]nto tiempo|cuanto tiempo)'),
    ),
    _Rule(
      NovaIntentType.tripDistance,
      RegExp(
        r'(distancia|recorrido|kil[oó]metros|kilometros|\bkm\b|cu[aá]nto llevo|cuanto llevo)',
      ),
    ),
    _Rule(
      NovaIntentType.gpsStatus,
      RegExp(r'(\bgps\b|señal|senal|ubicaci[oó]n|ubicacion)'),
    ),
    _Rule(NovaIntentType.tripStatus, RegExp(r'(viaje|trip|en curso|activo)')),
    _Rule(
      NovaIntentType.speed,
      RegExp(
        r'(velocidad|a cu[aá]nto voy|a cuanto voy|km/h|kmh|r[aá]pido|rapido|voy a)',
      ),
    ),
  ];
}

@immutable
class _Rule {
  const _Rule(this.type, this.pattern);

  final NovaIntentType type;
  final RegExp pattern;
}
