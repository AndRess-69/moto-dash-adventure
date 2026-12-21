# Nuevo DASH (diurno/nocturno): instrucciones para OpenCode

Copia la carpeta `lib/features/dash_v2/` dentro del proyecto Flutter (respeta la ruta o adáptala).
Sin dependencias nuevas (solo flutter/material). Requiere Dart 3+.

## PROMPT PARA OPENCODE
Integra la carpeta lib/features/dash_v2/ en Moto Dash Adventure para REEMPLAZAR el DASH actual.
- NO modifiques MAPA, MEDIA, GPS, Bluetooth, notificaciones, ni dependencias.
- Localiza la pantalla/widgets del DASH actual y sustituye su UI por `DashScreen`
  (lib/features/dash_v2/widgets/dash_screen.dart). Conserva toda la lógica y estado existentes.
- Crea un adaptador que construya `DashData` desde los providers/servicios reales
  (velocidad, marcha, rpm, distancia, promedio, máxima, tiempo de viaje, crucero, GPS+precisión,
  Bluetooth, batería, hora). No dupliques servicios: solo lee su estado.
- `DashTachProfile` debe construirse desde el perfil de moto actual
  (maxRpm, redlineRpm, labelStepRpm). Si no existe, usa los valores por defecto.
- Las 3 estadísticas visibles (de 4: distance, average, max, time) deben venir de los ajustes
  existentes; si no hay, crea un ajuste con el mecanismo de persistencia ya usado.
- `onTabSelected` (0=DASH, 1=MAPA, 2=MEDIA) debe conectarse a la navegación actual.
- Tema: `themeMode: DashThemeMode.auto` (hora 06-18 día). Si el proyecto ya tiene sensor de luz
  o tema propio, pásalo con `isNightOverride`.
- Si faltan datos (p. ej. RPM sin OBD), estímalos o muestra 0 sin inventar servicios.
- Borra `dash_demo_page.dart` si no se necesita (y su export en dash_v2.dart).
- Ejecuta `flutter analyze`, corrige solo errores de dash_v2 y del adaptador, prueba en
  720x1600, 1080x2340 y 1080x2388 (Samsung A15, A05s, Honor X7d), día y noche, y luego
  `flutter build apk --release`.
