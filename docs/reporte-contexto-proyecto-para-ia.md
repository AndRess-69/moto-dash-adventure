# Informe de contexto del proyecto — Moto Dash Adventure

> Documento de traspaso de conocimiento. Está pensado para entregarse a otra IA (o persona) que vaya a continuar el proyecto sin haberlo leído antes.
> Fecha de generación: 2026-12-17. Estado observado: árbol de trabajo con cambios sin commitear (ver §3).

---

## 1. Resumen ejecutivo

**Moto Dash Adventure** es una app Flutter/Dart de tablero horizontal para motocicleta (orientación landscape, pensada para móvil Android). Combina:

- **DASH**: tacómetro virtual, velocidad GPS real, marcha/RPM/rumbo **estimados**, viaje manual persistente.
- **MAPA**: MapLibre GL + OpenFreeMap, búsqueda Nominatim, rutas OSRM, navegación tipo Waze con cámara de seguimiento, avisos TTS y mapas offline.
- **MEDIA / NOTIFICACIONES / BLUETOOTH**: integraciones nativas Android mediante `MethodChannel`/`EventChannel`.
- **Ajustes**: perfiles de moto editables, tema, estadísticas, escala de UI, zoom, mapas offline; persistencia en `SharedPreferences`.

Principios rectores observados en código y documentación:

1. **GPS real obligatorio** en producción; no hay modo DEMO. Los mocks viven solo en `test/`.
2. **Fail-closed**: ante GPS ausente, viejo, impreciso o cambiante, se muestra `—` / "sin dato"; nunca se inventa velocidad, posición, batería ni clima.
3. **Seguridad**: las acciones sobre notificaciones se bloquean si el teléfono está en movimiento o el GPS no es fiable (4 s de parada confirmada).
4. **RPM y marcha son estimaciones** a partir de velocidad GPS + perfil; nunca se presentan como lectura de ECU/OBD.
5. **Sin claves de pago**: MapLibre/OpenFreeMap + OSRM público; Google Maps/Routes/Navigation SDK **no** integrados.

---

## 2. Identidad, versión y entorno

| Dato | Valor |
|---|---|
| Nombre paquete | `moto_dash_adventure` |
| Descripción | "Moto Dash Adventure - Dashboard multiplataforma para motocicleta." |
| Versión | `0.3.0+3` (`pubspec.yaml:4`) |
| SDK Dart | `^3.12.2` (`pubspec.yaml:7`) |
| ApplicationId Android | `com.example.moto_dash_adventure` (pendiente de cambiar) |
| Plataformas | Android (principal), web y Windows (stubs no disponibles) |
| Flutter SDK local | `C:\Users\USUARIO\flutter_sdk` (**Flutter no está en PATH**) |
| Android SDK local | `C:\Users\USUARIO\AppData\Local\Android\Sdk` (`android/local.properties`) |
| Gradle | 9.1.0-all; AGP 9.0.1; Kotlin 2.3.20; Java/Kotlin target 17 |

Dependencias principales (`pubspec.yaml:9-25`): `flutter_riverpod ^2.6.1`, `flutter_map ^7.0.2` (residual), `latlong2 ^0.9.1`, `geolocator ^13.0.2`, `just_audio ^0.9.42` (declarada, media se controla por canales nativos), `http ^1.2.2`, `shared_preferences ^2.5.6`, `maplibre_gl 0.28.1`. Fuentes Barlow / BarlowCondensed en `assets/fonts/`.

Comandos documentados (`README.md:37-45`):

```powershell
flutter pub get
flutter run -d chrome
flutter test
flutter analyze
flutter build apk --debug
flutter build apk --release
flutter build web --release
```

En la práctica se usó `flutter analyze --no-pub` y `flutter test --no-pub` con el SDK local (`README.md:63`).

---

## 3. Estado actual del repositorio (leer antes de tocar nada)

```text
git log --oneline -3
5773e25 chore: snapshot before MapLibre migration
96937a1 fix: complete phase A and B reliability hardening
2737879 chore: baseline before phase A audit
```

- **No hay remoto Git configurado.**
- Hay **29 archivos modificados** (+3.223 / -773 líneas) y muchos archivos nuevos sin trackear. El commit `5773e25` es un snapshot anterior a la migración MapLibre.
- Sin trackear, entre otros: `Nuevo_dash/`, `docs/reporte-version-actual-2026-12-16.md`, `lib/features/dash_v2/`, `lib/domain/navigation/`, `lib/presentation/widgets/map/`, `lib/data/device/{android_compass_service,voice_guidance_service,unavailable_compass_service}.dart`, `lib/domain/models/{compass_reading,motorcycle_profile,navigation_route,offline_map_region,route_progress,rpm_estimate,trip_session}.dart`, `lib/presentation/providers/{dash_v2_providers,heading_providers,offline_map_providers,trip_providers}.dart`, `test/{audit_regression,dash_v2_behavior,heading_filter,motorcycle_profile,offline_map_estimator}_test.dart`, `android/.../CompassSensorStream.kt`.
- **Implicación**: el código "real" de la app es el del working tree, no el último commit. Cualquier rollback debe hacerse con cuidado; documenta `docs/reporte-version-actual-2026-12-16.md` que ya se restauró una vez desde backup tras un intento de split-screen (ver §13).
- Validación histórica (`README.md:63`): 2026-12-09, `dart format lib test` limpio, `flutter analyze --no-pub` sin incidencias, `flutter test --no-pub` 86 pruebas OK, APK debug/release y web release compilados. **Esos resultados son anteriores a los cambios actuales del working tree**: volver a ejecutar antes de dar nada por válido.

---

## 4. Mapa de carpetas

```text
lib/
  main.dart                    Entry point + MaterialApp +PageView (DASH/MAPA/MEDIA)
  core/
    platform/                  Detección de host (android/web/windows)
    policies/gps_policies.dart Umbrales centralizados de frescura/precisión/seguridad
    theme/                     AdventureColors / AdventureTheme
  services/interfaces/         Contratos: gps, bluetooth, media, notification, compass, orientation
  data/device/                 Adaptadores concretos + puentes nativos + servicios de red
  domain/
    models/                    Value objects inmutables
    navigation/route_geometry.dart  Proyección de posición sobre polilínea
  presentation/
    providers/                 Grafo Riverpod (estado, derivados, controladores)
    screens/                   DashboardScreen, offline_region_picker_screen
    widgets/                   Paneles, tacómetro legacy, map/, etc.
  features/dash_v2/            Nuevo DASH autocontenido (models/theme/widgets)
android/app/src/main/
  AndroidManifest.xml
  kotlin/com/example/moto_dash_adventure/{MainActivity.kt,CompassSensorStream.kt,MotoMediaNotificationListener.kt}
assets/, web/, windows/, docs/, test/, dist/, build/, Nuevo_dash/
```

`Nuevo_dash/` es un **prototipo/fuente de integración** sin trackear con `LEEME_OPENCODE.md`: instrucciones para copiar `lib/features/dash_v2/` y reemplazar el DASH manteniendo la lógica existente. Ya existe una versión integrada en `lib/features/dash_v2/`, pero con diferencias (ver §14).

---

## 5. Arquitectura y flujos principales

### 5.1 Entrada y navegación

- `lib/main.dart`: `WidgetsFlutterBinding.ensureInitialized()`, `FlutterOrientationService().lockLandscape()` y `runApp(ProviderScope(child: MotoDashAdventureApp()))`. Tema `AdventureTheme.dark`.
- `MotoDashAdventureApp` decide la página inicial desde `Uri.base.queryParameters['page']`: `mapa|map → 1`, `media|notificaciones → 2`, otro → 0 (`main.dart`, `_initialPageFromUri`).
- `lib/presentation/screens/dashboard_screen.dart`: `ConsumerStatefulWidget` + `WidgetsBindingObserver`, `PageController`/`PageView` con etiquetas `['DASH','MAPA','MEDIA']`. Transición de 420 ms `Curves.easeInOutCubic`. Ajustes se abren como `showModalBottomSheet` con `SettingsSheet`.
- En `paused/hidden/detached` pausa `manualTripProvider` y llama a `liveGpsTrackerProvider.markInterrupted()`; en `resumed` llama a `restartAfterResume()`. **Este es el punto crítico del problema de split-screen / Waze (§14)**.
- DASH usa `DashScreen` de `features/dash_v2`; MAPA = `_MapPage` (fila 74/26 mapa/panel en ancho, columna en estrecho) y MEDIA = `MultimediaPanel` + `NotificationsPanel`. `_DashActivityRail` muestra tarjeta de maniobra y/o media cuando hay ruta o playback real.

### 5.2 Flujo GPS / telemetría

```text
GeolocatorGpsService (geolocator)
  → GpsPosition (domain)
  → LiveGpsTelemetryTracker (LiveGpsSnapshot)
  → liveGpsSnapshotProvider
      ├→ rideTelemetryProvider → DASH (velocidad/zona/RPM virtual)
      ├→ dashDataProvider      → DashScreen (velocidad, stats)
      ├→ ManualTripController.ingest() → TripSession persistido
      ├→ ActiveRouteController.evaluateSnapshot() → desvío/recalc
      ├→ HeadingFilter → headingReadingProvider
      └→ NotificationSafetyController → seguridad de notificaciones
```

`geolocator_gps_service.dart`: `AndroidSettings` con `LocationAccuracy.bestForNavigation`, `distanceFilter: 0`, intervalo 500 ms; no emite última posición conocida. Errores de permiso/servicio → `ServiceState.unavailable`.

`live_gps_telemetry.dart`: usa reloj monotónico (`Stopwatch`) para la edad del fix; descarta coords inválidas/`(0,0)`, ruido <1,5 km/h, deltas de rastro <2,5 m y datos con precisión pobre; rastro limitado a 800 puntos; emite cada 500 ms aunque no haya fixes nuevos; expone `markInterrupted()`, `restartAfterResume()`, `resetTrip()`.

`GpsPolicies` (`lib/core/policies/gps_policies.dart`): frescura 2 s, telemetría stale 3 s, chequeo 300 ms, emisión 500 ms; notificaciones: confirmación de parada 4 s, precisión ≤15 m, velocidad <1,5 km/h; gear/navegación: precisión ≤25 m, histéresis 3 km/h, desvío y rastro según constantes; `maxDerivedSpeedKmh = 220`.

### 5.3 DASH (`lib/features/dash_v2/`)

- `models/dash_data.dart`: `DashStat {distance, average, max, time}` con `.label/.icon/.format()`; `DashTachProfile` (`maxRpm`, `redlineRpm`, `labelStepRpm`, `segmentsPerThousand`); `DashData` con velocidad, marcha, RPM, métricas, flags GPS/BT/batería, `rpmAvailable/rpmEstimated`, gearLabel (`EST` por defecto).
- `theme/dash_palette.dart`: `DashThemeMode {auto, day, night}`; auto = día 07:00–17:59, noche 18:00–06:59 (`DashPalette.resolve(...)`).
- `widgets/dash_screen.dart`: `StatelessWidget` sin `Scaffold`; escala `min(width/1440, height/720)`; panel lateral `LIMPIO | TRIP | MAPA`; `DashMetrics` es un `InheritedWidget` con factor `u()`.
- Widgets: `dash_tachometer.dart` (`CustomPaint`, clave `dash-rpm-value`), `dash_speed_display.dart` (`dash-speed-value`), `dash_gear_indicator.dart` (`dash-gear-value`), `dash_cruise_bar.dart`, `dash_stats_panel.dart`, `dash_trip_panel.dart` (INICIAR/PAUSAR/FINALIZAR/REANUDAR/NUEVO VIAJE/BORRAR), `dash_top_bar.dart`, `dash_bottom_nav.dart`, `dash_skewed_panel.dart`.
- Barrel `dash_v2.dart` exporta solo una parte; algunos widgets se importan directamente.
- Widgets legacy **no usados** por la UI actual: `instrument_cluster.dart`, `tft_tachometer.dart`, `gauge_widget.dart`, `bottom_stats_bar.dart`, `top_status_bar.dart` (algunos siguen siendo usados por tests antiguos).

### 5.4 MAPA y navegación

- `lib/presentation/widgets/map/navigation_map.dart`: envoltorio sobre `ml.MapLibreMap`. Constantes: `kMapUserAgent = 'MotoDashAdventure/0.2.0 (Android motorcycle dashboard)'`, estilos `https://tiles.openfreemap.org/styles/dark` y `/styles/liberty`, atribución OSM/OpenFreeMap, tilt 42, zoom 2–19, timeout de estilo 18 s. Inyectable en tests vía `navigationMapBuilderProvider`. Expone `NavigationMapHandle {centerOn, zoomBy, fitRoute, resetNorth}`. Dibuja ruta completada/pendiente, rastro, posición y destino; desactiva brújula/logo nativos (los dibuja el panel).
- `lib/presentation/widgets/navigation_panel.dart`: `ConsumerStatefulWidget`; cámara follow con zoom por velocidad (17.4 / 16.8 / 15.8 / 14.9 / 14.1), tilt ±6 sobre 42, look-ahead `90 + kmh*0.8` (máx. 170 m); avisos TTS en bandas 800/300/80 m; botones de recentrar, zoom, recalcular, Waze, ajustes de ubicación; long-press con mapa expandido fija destino personalizado; comparte `ManeuverSummaryCard` con DASH.
- `lib/data/device/osm_routing_service.dart`: Nominatim (búsqueda jsonv2, `accept-language: es`, `viewbox` ±0,8° con GPS, cola 1 req/s, caché 100 entradas / 1 h) + OSRM `https://router.project-osrm.org/route/v1/driving/...` (`overview=full&geometries=geojson&steps=true`). Perfil `driving` (no moto). Genera instrucciones en español y `NavigationGuide`.
- `lib/domain/navigation/route_geometry.dart`: proyecta la posición sobre la polilínea, separa recorrido/pendiente, selecciona siguiente maniobra y detecta llegada.
- `dashboard_providers.dart` → `ActiveRouteController`: exige GPS fresco y preciso; desvío >55 m confirmado 8 s; recálculo con cooldown 20 s conservando la ruta anterior; estados de carga/recalculando/fuera de ruta/error.

### 5.5 Viaje, ajustes, brújula, voz

- `trip_providers.dart`: `ManualTripController` sobre `TripSession`, clave `manual_trip_session_v1`; `start/pause/resume/finish/resetTrip/ingest`; restaura sesiones pausando las que estaban en curso; rechaza saltos imposibles salvo deltas <35 m; persiste con throttling por tiempo/distancia.
- `settings_providers.dart`: `AppSettings` (showGearEstimate, uiScale .85–1.15, initialZoom 8–18, followGps, perfiles, tema, 3 stats, `DashSidePanelMode`, voiceGuidance) persistida en SharedPreferences (`motorcycle_profiles_v1`, `dash_theme_mode_v1`, `dash_stats_v1`, `dash_side_panel_mode_v1`, `voice_guidance_enabled_v1`). `setDashStats` exige exactamente 3 (la UI de `DashScreen` admite 1–4).
- `heading_providers.dart`: `HeadingFilter` suaviza 0,28 con wrap 360°, prioriza sensor fresco/fiable (<2,5 s) y usa GPS solo a ≥5 km/h; cambio de fuente con alpha 0,5.
- `voice_guidance_service.dart`: `MethodChannel('moto_dash_adventure/tts')`, `isAvailable/speak/stop`, rate/pitch 0,5–1,5; implementado en `MainActivity.kt` con `TextToSpeech`.

### 5.6 Notificaciones, media y Bluetooth

- Seguridad: `NotificationSafetyController` escucha GPS + timer de 300 ms; bloquea si no hay edad, si es stale, si la precisión es mala o si hay movimiento; requiere 4 s de parada. `NotificationController._runGuarded` revalida antes de `markAsRead/dismiss/openNotification/openApp/reply`. Texto fijo en ajustes: no se puede desactivar.
- `media_player_provider.dart`: `MediaPlayerController` envuelve `MediaService`; `MediaPlayerState` con sentinel `_unset` para distinguir "no actualizado".
- `notification_providers.dart`: feed/acceso y controlador con guardia de seguridad; panel con respuestas rápidas predefinidas (sin teclado).
- `android_bluetooth_service.dart`: solo **estado real** (soporte, activado, permiso, dispositivos bondados, perfiles A2DP/HFP/LE Audio, `audioConnected`); no empareja ni conecta intercoms. `bluetoothStatusProvider` sondea cada 2 s mientras haya suscripción.

### 5.7 Mapas offline

- `offline_map_providers.dart`: `OfflineMapController` usa APIs offline de `maplibre_gl` (`setOfflineTileCountLimit`, `setOfflineMaxConcurrentRequests`, `getListOfRegions`, `downloadOfflineRegion`, `getOfflineRegionStatus`, pausa/reanuda/borra). Descarga **dos estilos** (liberty y dark) para la misma zona; límite 3000 teselas / 50 MB / 4 concurrentes; sondeo de progreso cada 2 s; solo Android.
- `offline_region_picker_screen.dart`: rectángulo arrastrable/redimensionable sobre MapLibre con centro inicial `LatLng(4.5709, -74.2973)` (Colombia), zoom máx. 12–14, estimación en tiempo real.
- No hay **reruteo offline**: sin teselas, la última ruta calculada sigue visible.

---

## 6. Modelos de dominio (`lib/domain/models/`)

| Modelo | Responsabilidad |
|---|---|
| `service_state.dart` | `ServiceStatus`, `ServiceState<T>` (estado de servicios nativos) |
| `gps_position.dart` | Posición GPS; `speedKmh` derivado y acotado 0–300 |
| `vehicle_speed.dart`, `engine_rpm.dart` | Value objects de velocidad y RPM |
| `ride_telemetry.dart` | velocidad, rpm, zona, distancia, promedio, máxima, elapsed |
| `tachometer_zone.dart` | zonas por velocidad y RPM virtual (`virtualRpmForSpeed`) |
| `gear_estimate.dart` | `GearEstimator.update()` con histéresis; marcha N/1..5+6 |
| `rpm_estimate.dart` | `RpmEstimator.estimate()` fórmula física (velocidad, relación de marcha, primaria/final, circunferencia) |
| `motorcycle_profile.dart` | `RpmConfiguration` (6 relaciones + primaria/final/rueda) y `MotorcycleProfile` (6 límites, maxRpm, redline, JSON) |
| `trip_session.dart` | `TripSessionStatus`, `TripSession`, `idle()`, `elapsedAt`, `averageKmhAt`, JSON |
| `navigation_route.dart` | `RouteStep`, `RouteWaypoint`, `ActiveNavigationRoute` |
| `navigation_guide.dart` | `ManeuverType`, `NavigationGuide` |
| `route_progress.dart` | recorrido/pendiente, próxima maniobra, distancias |
| `offline_map_region.dart` | región, progreso, teselas, estilo light/dark, estimador `OfflineDownloadEstimator` |
| `notification_item.dart` | item con flags unread/replyable/dismissable/openable |
| `media_track.dart` | pista multimedia |
| `compass_reading.dart` | `HeadingSource`, `CompassReading`, frescura/fiabilidad |

---

## 7. Grafo Riverpod (`lib/presentation/providers/`)

| Proveedor / controlador | Función |
|---|---|
| `service_providers.dart` | `platformProvider`, `gpsServiceProvider` (solo Android real), bluetooth/media/notification/compass (Android o unavailable), `orientationServiceProvider`, `bluetoothStatusProvider` |
| `liveGpsTrackerProvider`, `liveGpsSnapshotProvider`, `rideTelemetryProvider`, `clockProvider` | latido de telemetría y reloj (1 s) |
| `ActiveRouteController` / `activeRouteProvider`, `routeProgressProvider`, `navigationGuideProvider` | ruta, progreso, guía y recálculo |
| `activeMapPositionProvider`, `activeMapTrailProvider`, `kNeutralMapCenter = LatLng(20.0, 0.0)` | estado del mapa; centro neutral **no** es (0,0) |
| `gpsConnectedProvider`, `bluetoothConnectedProvider`, `batteryLevelProvider` | indicadores de la barra superior; batería se refresca cada minuto |
| `gearEstimatorProvider`, `gearEstimateProvider` | marcha estimada con histéresis |
| `NotificationSafetyController` / `notificationSafetyProvider` | guardia de seguridad de notificaciones |
| `AppSettingsController` / `activeMotorcycleProfileProvider` | ajustes y perfil activo (SharedPreferences) |
| `ManualTripController` / `manualTripProvider` | viaje persistente, escucha snapshots |
| `HeadingFilter` / `headingReadingProvider` | fusión brújula + GPS |
| `MediaPlayerController` / `mediaPlayerProvider` | reproducción externa |
| `NotificationController` / providers de feed | bandeja de notificaciones |
| `OfflineMapController` / `offlineMapProvider` | descargas y estado de regiones |
| `dash_v2_providers.dart` | `dashDataProvider`, `dashPaletteProvider`, `dashThemeModeProvider`, `dashIsNightProvider`, `dashSelectedStatsProvider`, `dashTachProfileProvider` (`labelStepRpm` 1000 si maxRpm ≤8000, si no 2000) |

Nota: `TelemetryMode` solo tiene `live`; el modo demo fue eliminado.

---

## 8. Integración nativa Android

Permisos en `android/app/src/main/AndroidManifest.xml:2-11`: `INTERNET`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `WAKE_LOCK`, `BLUETOOTH`/`BLUETOOTH_ADMIN` (`maxSdkVersion 30`), `BLUETOOTH_CONNECT`. Activity `MainActivity` exportada, `singleTop`, `screenOrientation="sensorLandscape"`, `flutterEmbedding=2`. Servicio `.MotoMediaNotificationListener` con `BIND_NOTIFICATION_LISTENER_SERVICE`. Queries: `PROCESS_TEXT`, `MediaBrowserService`, `com.waze`. **No hay permiso de ubicación en foreground ni foreground service declarado** (pendiente).

| Canal | Tipo | Lado Dart | Funciones |
|---|---|---|---|
| `moto_dash_adventure/device` | Method | `android_device_bridge.dart` | `setKeepScreenOn`, `getBatteryLevel`, `openLocationSettings`, `openExternalUrl` (allowlist HTTPS), `openWazeNavigation` |
| `moto_dash_adventure/tts` | Method | `voice_guidance_service.dart` | `isAvailable`, `speak`, `stop` |
| `moto_dash_adventure/media` | Method + Event `media_events` | `android_media_service.dart` | sesión activa, metadata/playback, play/pause/next/prev, ticker 1 s |
| `moto_dash_adventure/notifications` | Method + Event `notifications_events` | `android_notification_service.dart` | snapshot, acceso, markAsRead/dismiss/open/reply/openApp |
| `moto_dash_adventure/bluetooth` | Method + Event `bluetooth_events` | `android_bluetooth_service.dart` | estado, permiso, ajustes, sondeo 2 s |
| `moto_dash_adventure/compass_events` | Event | `android_compass_service.dart` | heading + accuracy (`CompassSensorStream.kt`, ~60 ms) |

`MainActivity.kt` (~900 líneas) es un activity monolítico con todos los canales, `MediaSessionManager`, `AudioManager`, `TextToSpeech`, `BatteryManager`, `BluetoothManager`, intents de ajustes, `FLAG_KEEP_SCREEN_ON`, validación de URLs (`isAllowedExternalUrl` solo `openstreetmap.org`/`openfreemap.org` y subdominios, HTTPS) y `openWazeNavigation` (paquete `com.waze`, fallback navegador). `CompassSensorStream.kt` usa vector de rotación con fallback acelerómetro+magnetómetro y remapeo por rotación de pantalla. `MotoMediaNotificationListener.kt` mantiene hasta 30 notificaciones en memoria y provee acciones best-effort (`RemoteInput` para responder).

Firma release actual: `signingConfigs.debug` con TODO en `android/app/build.gradle.kts`.

---

## 9. Servicios externos y límites

- **Nominatim**: búsqueda manual (sin autocompletado), 1 req/s, caché en memoria 1 h / 100 entradas, User-Agent propio. Antes de publicar, completar correo/URL de contacto y respetar política del servicio.
- **OSRM público**: perfil `driving`, no optimizado para moto; decisión pendiente sobre proveedor alternativo.
- **OpenFreeMap / MapLibre**: estilos `liberty` (día) y `dark` (noche), atribución visible; links solo HTTPS a dominios permitidos; offline sujeto a términos del proveedor.
- **Waze**: solo "abrir en Waze", no integración de navegación.

---

## 10. Tests (`test/`)

17 archivos de test + 7 mocks en `test/support/mocks/` (`mock_gps_service`, `mock_notification_service`, `mock_bluetooth_service`, `mock_media_service`, `mock_navigation_data`, `mock_ride_simulator`, `noop_orientation_service`). Ningún mock se usa en producción.

| Archivo | Qué verifica |
|---|---|
| `widget_test.dart` | smoke: conversiones de velocidad/RPM y render de `GaugeWidget` |
| `domain_test.dart` | zonas del tacómetro, marchas e histéresis, interpolación de ruta mock |
| `motorcycle_profile_test.dart` | default, JSON round-trip, rechazo de límites desordenados/redline fuera de escala |
| `offline_map_estimator_test.dart` | estimación dentro de límites, rechazo de exceso, bounds |
| `heading_filter_test.dart` | suavizado con wrap 360°, prioridad GPS/sensor, stale, pérdida de fiabilidad |
| `phase_a_gps_security_test.dart` | reloj monotónico, interrupted/resume, fail-closed de safety, UI de respuesta rápida |
| `phase_b_map_test.dart` | viewbox de búsqueda, omisión sin GPS, caché de consultas |
| `phase_c_dash_test.dart` | jerarquía visual y no-invención de datos en 700x360…1280x540, escalas .85/1.15 |
| `phase_d_production_test.dart` | allowlist de URLs, centro neutral, batería periódica, persistencia de ajustes, media delegate |
| `phase_e_navigation_test.dart` | distancia a polilínea, desvío confirmado, cooldown, conservar ruta |
| `phase2_functional_test.dart` | telemetría y reset, safety 4 s, sin-datos en tacómetro, User-Agent, guía |
| `phase22_screens_test.dart` | tacómetro en 960x400…540 y teléfonos grandes (1600x720, 2340x1080, 2388x1080) día/noche |
| `dash_v2_behavior_test.dart` | `RpmEstimator`, estimador offline con 2 estilos, `DashPalette`, JSON de `RpmConfiguration` |
| `responsive_dashboard_test.dart` | navegación DASH/MAPA/MEDIA con providers mockeados, sin texto DEMO |
| `layout_test.dart` | overflow en 1024px y 800x450 de widgets legacy |
| `audit_regression_test.dart` | no duplicar suscripciones, fix durante start, saltos GPS, batería aislada, concurrencia Nominatim |

---

## 11. Documentación y entregables

- `README.md`: estado funcional, límites de datos, comandos, pendientes y validación (86 tests el 2026-12-09).
- `docs/fase-2.2-integracion-nativa-android.md`: notificaciones, Bluetooth, marcha estimada, pendientes de validación en dispositivo.
- `docs/reporte-version-actual-2026-12-16.md`: análisis del estado tras restaurar backup; plan P0/P1/P2/P3 (ver §14).
- `docs/capturas/`: 6 PNG (DASH/MAPA/MEDIA en 1280x720 y 800x360).
- `dist/`: `moto-dash-adventure-debug.apk` (~209 MB), `moto-dash-adventure-release.apk` (~88 MB), `moto-dash-adventure-web-release.zip`, `SHA256SUMS.txt` y `dist/archive/2026-12-07-pre-dash-v2/`. Los APK datan del 2026-12-15; `build/app/outputs/flutter-apk/app-debug.apk` se reconstruyó el 2026-12-16 según el informe. **No dar por actuales los binarios de `dist/` respecto al working tree.**
- `web/`, `windows/`: configuración Flutter estándar; `flutter_map` todavía en `pubspec.yaml:14`.

---

## 12. Reglas para quien continúe (muy importante)

1. **No reintroducir DEMO/simulación** en rutas de producción; los mocks solo en `test/`.
2. **Mantener fail-closed**: si GPS no es fresco (<2 s) o precisión >25 m, no calcular ruta, no estimar marcha, no habilitar acciones de notificación; mostrar `—`/`GPS SIN SEÑAL`.
3. **No tocar la guardia de notificaciones** para "hacerla más cómoda": es requisito de seguridad y está documentada como no desactivable.
4. **RPM y marcha siempre etiquetados como estimados** (`RPM EST.` / `MARCHA EST.` / `RPM N/D`); nunca presentar como lectura real. Sin configuración completa de transmisión, RPM = N/D.
5. **No inventar datos** (clima, batería, posiciones, playlist). La batería viene del puente nativo real.
6. **Respetar el allowlist HTTPS** al abrir enlaces externos; no añadir dominios arbitrarios sin revisión.
7. **Android-only**: todas las integraciones nativas están gateadas con `!kIsWeb && isAndroidHost`; en web/windows deben degradar a "no disponible", no a datos falsos.
8. **Antes de dar cambios por buenos**: `flutter analyze` y `flutter test` con el SDK local; el estado del working tree aún no está verificado tras la migración MapLibre y DASH v2.
9. **No commitear** salvo petición explícita; hay cambios pendientes y no hay remoto configurado.

---

## 13. Deuda técnica / inconsistencias detectadas

1. **Ciclo de vida vs. split-screen (P0)**: `DashboardScreen.didChangeAppLifecycleState` pausa el TRIP y marca GPS interrumpido en `paused/hidden/detached`, y reinicia GPS en cada `resumed`. Al abrir Waze en pantalla dividida se corta la telemetría. `sensorLandscape` en el manifest tampoco ayuda. Plan del informe: máquina de estados de visibilidad, no cortar si sigue visible en multi-window, reiniciar solo si realmente interrumpido, canal nativo `isInMultiWindowMode`/foco con token anti-race, no tratar `detached` como cierre voluntario.
2. **Versiones inconsistentes**: `pubspec.yaml` `0.3.0+3`, `settings_sheet.dart` muestra `Versión 0.2.0 (build 2) · MapLibre + OpenFreeMap`, User-Agent del mapa `0.2.0`. Unificar.
3. **`flutter_map` sigue en `pubspec.yaml:14`** aunque no hay imports en `lib/`; README lo marca como pendiente de retirar tras validar en dispositivo.
4. **`Nuevo_dash/` vs `lib/features/dash_v2/`**: el prototipo usa regla de tema 06:00–18:00 y `isNightOverride`; la versión integrada usa 07:00–17:59 y no tiene override. `Nuevo_dash` también incluye `dash_demo_page.dart` (eliminar al integrar). Decidir cuál es la fuente de verdad.
5. **Estadísticas**: ajustes fuerzan exactamente 3; `DashScreen` admite 1–4.
6. **MAPA/MEDIA siempre usan `DashPalette.night`** aunque el DASH respete tema día/noche.
7. **Duplicidad de métricas**: distancia/promedio/máxima se calculan tanto en `LiveGpsTelemetryTracker` como en `ManualTripController`; el DASH usa los del viaje manual.
8. **just_audio declarado pero no usado** para controlar media (se usan canales nativos).
9. **`MainActivity.kt` monolítico** (~900 líneas) y firma release con clave debug; `local.properties` con rutas de la máquina.
10. **Sin servicio foreground de ubicación**: ejecución con pantalla bloqueada no garantizada.
11. **OSRM `driving`**: no apto para moto; pendiente decisión de proveedor.
12. **APK debug ~200 MB**: revisar tamaño/assets antes de producción.

---

## 14. Pendientes / hoja de ruta

Del README y el informe de diciembre:

- **P0**: máquina de visibilidad y arreglo de ciclo de vida para Waze/multi-window (sin perder TRIP/telemetría).
- **P1**: UX para pantalla dividida (quitar orientación fija del manifest, `LayoutBuilder`, botón explícito "VOLVER A DASH", acciones críticas visibles).
- **P2**: tests de matriz de ciclo de vida, tests de layout compacto, logs de depuración, scripts de build, estrategia de ramas/backup.
- **P3**: validación física en Samsung A15, A05s y Honor X7d (GPS, brújula, TTS, audio, batería, mapas online/offline, modo avión, reinicio, instalación); evaluar foreground service solo si hace falta; revisar tamaño y firma release.
- Identificador de aplicación propio y firma release; User-Agent de Nominatim con contacto; decidir proveedor de rutas para moto; retirar `flutter_map`.

---

## 15. Verificación rápida para la siguiente IA

```powershell
# SDK local (flutter no está en PATH)
$env:PATH = "C:\Users\USUARIO\flutter_sdk\bin;$env:PATH"
flutter pub get
dart format lib test
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --debug
```

Si los comandos fallan por entorno, revisar `android/local.properties` y que `C:\Users\USUARIO\flutter_sdk\bin\flutter.bat` exista. Antes de modificar, leer `git status --short` y `git diff --stat`: el working tree contiene el trabajo real no commiteado.
