# Reporte general — versión actual (restaurada)

Fecha: 2026-12-16
Proyecto inspeccionado: `C:\Users\USUARIO\Documents\MOTO_CARPLAY\Moto_Dash_Adventure_Proyecto_Final`
Base: estado restaurado al backup previo al intento de split-screen (los 6 archivos modificados en ese intento fueron revertidos).

## APK funcional para validar
- APK recomendado (limpio, recompilado desde el código restaurado):
  - `C:\Users\USUARIO\Documents\MOTO_CARPLAY\Moto_Dash_Adventure_Proyecto_Final\build\app\outputs\flutter-apk\app-debug.apk`
  - Fecha/Hora build: 2026-12-16 18:09:40 (local)
  - Tipo: debug
- APK release existente (más antiguo, no recompilado en esta sesión):
  - `build\app\outputs\flutter-apk\app-release.apk` (2026-12-15 10:41)

Nota: para validar el comportamiento “como estaba antes”, usar el debug recompilado de 2026-12-16 18:09:40.

## Qué se observó en la versión anterior (estado actual del código)

### Positivo / ya implementado
- GPS real con `Geolocator` y tracker en Dart (`LiveGpsTelemetryTracker`): filtra ruido en parado, saltos irreales, precisión baja y calcula distancia/velocidad máxima/promedio/rastro.
- TRIP manual en Dart (`ManualTripController`): inicia/pausa/reanuda/finaliza/reset, persiste estado en `SharedPreferences` y restaura con protección básica.
- UI DASH v2 con tacómetro/velocidad/marcha, panel lateral (limpio/TRIP/mapa), navegación por páginas (DASH/MAPA/MEDIA).
- Integración Android nativa existente: keep-screen, batería, abrir ajustes de ubicación, abrir URL externa (whitelist), abrir Waze, media/notifications/bluetooth/TTS.
- Orientación/immersive se aplican al iniciar (`FlutterOrientationService`).
- Pruebas unitarias/widget presentes en `test/` (no ejecutadas en esta sesión por falta de `flutter/dart` en PATH; se usó SDK local en `C:\Users\USUARIO\flutter_sdk` para compilar).

### Problemas/riesgos notados
1. **Ciclo de vida rompe uso con Waze/split-screen**
   - `DashboardScreen.didChangeAppLifecycleState` pausa TRIP e interrumpe GPS en `paused/hidden/detached`, y en `resumed` siempre reinicia GPS.
   - Efecto: al perder foco o entrar a escenarios multi-ventana (dependiendo del OEM), la telemetría/TRIP puede cortarse aunque la app siga visible.
2. **Manifest fuerza horizontal fija**
   - `android:screenOrientation="sensorLandscape"` en `MainActivity` limita adaptación a multi-window/redimensionamiento.
3. **Sin señal nativa de multi-window**
   - No hay canal para `isInMultiWindowMode`/foco de ventana; Flutter decide solo por `AppLifecycleState`.
4. **Reinicio GPS no condicionado**
   - Al `resumed` se llama `restartAfterResume()` siempre; puede causar reconexiones innecesarias.
5. **Dependencia de comportamiento OEM/Android**
   - La entrega de `paused/hidden` y el comportamiento real de visibilidad en split-screen varían por dispositivo (Samsung/Honor/Android Go, etc.).
6. **Estado del repositorio/worktree**
   - No hay remoto Git configurado; hay muchos cambios y archivos untracked previos. Esto aumenta riesgo de mezclar fixes y dificulta rollback fino.
7. **Operación de build**
   - Flutter no estaba en PATH (sí en `C:\Users\USUARIO\flutter_sdk`); conviene estandarizar entorno de build.
8. **Tamaño APK debug**
   - APK debug ~200 MB (normal en debug, pero pesado para compartir/pruebas rápidas).

## Cómo se puede mejorar (priorizado)

### P0 — Estabilidad de uso real (moto + Waze)
- Implementar máquina de estados de visibilidad: distinguir **pérdida de foco** vs **pérdida real de visibilidad**.
- No pausar TRIP ni cortar GPS en `paused` cuando la app sigue visible en multi-window.
- Pausar TRIP/cortar GPS solo en `hidden` (o señal equivalente confirmada) y reiniciar GPS solo si fue interrumpido por visibilidad.
- Agregar canal nativo Android para `isInMultiWindowMode` y cambios de foco/ventana; usar token anti-race para ignorar respuestas async tardías.
- No tratar `detached` como cierre voluntario del usuario.

### P1 — UX para split-screen
- Quitar lock fijo de orientación del manifest y manejar orientación por modo ventana (landscape en fullscreen; liberar en multi-window).
- Crear layout compacto por tamaño real (`LayoutBuilder`), no por orientación nominal.
- Botón explícito “VOLVER A DASH” que traiga la app al frente sin reiniciar GPS ni tocar TRIP.
- Mantener acciones críticas visibles: velocidad/GPS/marcha/estado TRIP.

### P2 — Robustez y mantenibilidad
- Añadir pruebas de lifecycle (matriz de transiciones) y de layout compacto con tamaños de ventana split-screen.
- Registrar logs de diagnóstico de lifecycle/modo ventana (solo debug) para validar en dispositivos reales.
- Estandarizar scripts de build (debug/release) apuntando al SDK local.
- Definir estrategia de respaldo/ramas antes de cambios de riesgo (aunque no haya remoto).

### P3 — Producto
- Validar en dispositivos objetivo (Samsung/Honor/Android Go): GPS en segundo plano parcial, audio/TTS vs Waze, consumo de batería.
- Evaluar si se requiere servicio foreground (solo si el producto lo exige) para continuidad fuera de pantalla; implica implicaciones de permisos/UX/Play policy.
- Revisar peso/assets y configuración release para distribución.

## Recomendación de validación inmediata
1. Instalar `app-debug.apk` (2026-12-16 18:09:40).
2. Confirmar flujo normal: GPS, TRIP iniciar/pausar/reanudar/finalizar, mapa, Waze.
3. Probar split-screen como diagnóstico (se espera limitación en versión actual): observar si se corta GPS/TRIP al cambiar foco.
4. Con ese resultado, definir el siguiente ajuste con criterio de aceptación por dispositivo.