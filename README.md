# Moto Dash Adventure

Tablero digital horizontal para motocicleta, construido con Flutter/Dart.

## Estado funcional

- **DASH:** tacómetro semicircular segmentado hasta 12.000 RPM virtuales, velocidad GPS, marcha estimada con histéresis de 3 km/h y barra de zonas de velocidad. RPM y marcha se identifican como estimaciones; no existe lectura de ECU.
- **MAPA:** Flutter Map con teselas CARTO Voyager y fallback de OpenStreetMap, atribución OSM, posición y rastro únicamente con GPS válido, búsqueda manual de destinos y panel lateral para destino/paradas/indicaciones. Sin GPS la cámara usa una vista mundial neutra y no dibuja una posición ficticia. Con ruta activa detecta desvíos sostenidos (>55 m durante 8 s), recalcula por OSRM conservando la ruta anterior y limita los recálculos automáticos a uno cada 20 s; también permite recálculo manual.
- **MEDIA:** controla sesiones multimedia Android cuando el sistema las expone. En web/escritorio muestra estado no disponible, sin playlist simulada. GPS, Bluetooth y notificaciones también quedan en estados no disponibles fuera de Android.
- **NOTIFICACIONES:** lee notificaciones reales en Android con permiso concedido. Las acciones quedan bloqueadas por defecto y solo se habilitan tras confirmar GPS reciente (<2 s), precisión ≤15 m y velocidad <1,5 km/h durante 4 s. Al detectar movimiento o dato dudoso se bloquean. Respuestas rápidas usan frases predefinidas, sin teclado.
- **Bluetooth:** integración Android nativa; en plataformas no compatibles se muestra no disponible.
- **Ajustes:** mostrar/ocultar marcha estimada, escala de interfaz, zoom inicial y seguimiento GPS; se persisten en el dispositivo.

## Datos y límites

La app inicia en GPS real. No existe modo DEMO de producción. Si no hay señal, la velocidad/marcha quedan sin dato, no se generan posiciones de usuario y no se muestran datos de clima ni batería simulados. El nivel real de batería se refresca cada minuto mientras la app está activa. Los mocks permanecen exclusivamente en `test/`.

El cálculo de RPM es una aproximación visual derivada de la velocidad GPS; no mide las RPM reales del motor. La marcha se estima por rangos de velocidad; no detecta neutral ni la marcha mecánica real.

Nominatim se consulta solo al enviar manualmente una búsqueda (sin autocompletado), con espera mínima de 1 segundo entre peticiones y caché en memoria. La búsqueda se limita a un `viewbox` de ±0,8° alrededor de la posición GPS actual con `bounded=1`. Antes de publicar, completar el User-Agent con un correo o URL de contacto mantenido por el proyecto. Se debe usar un identificador de aplicación/contacto mantenido por el proyecto y respetar la política de Nominatim.

OSRM público se consulta con perfil `driving`, orientado a coche. Por tanto, sus rutas e instrucciones no están optimizadas ni garantizadas para motocicletas. No se cambia el proveedor/perfil hasta una decisión posterior.

Teselas CARTO Voyager aportan más contraste que `dark_all`; la atribución de OpenStreetMap y CARTO abre sus páginas oficiales en Android solo mediante HTTPS y dominios permitidos (`openstreetmap.org`/`carto.com` y subdominios). Cada capa usa su propio `NetworkTileProvider` para evitar cerrar el cliente HTTP compartido al reconstruir el mapa; el aviso de error se oculta y el contador se reinicia cuando vuelven a cargar teselas. El uso de servicios públicos está sujeto a sus políticas y disponibilidad; no se implementa descarga masiva/offline de teselas.

## Ejecutar

```powershell
flutter pub get
flutter run -d chrome
flutter test
flutter analyze
flutter build apk --debug
flutter build web --release
```

Para Android, revisa permisos de ubicación, Bluetooth y acceso a notificaciones en el teléfono. La ejecución con pantalla bloqueada aún no se garantiza: falta implementar y validar un servicio Android de ubicación en primer plano.

## Instalar el APK

Usa únicamente `dist\moto-dash-adventure-debug.apk`, generado desde este proyecto con versión `0.2.0+2`. Antes de instalarlo, desinstala cualquier versión anterior de Moto Dash Adventure del teléfono para evitar que Android conserve la app vieja. No instales APK de otras carpetas o copias del proyecto.

## Pendiente de producción

- Identificador de aplicación propio y firma release.
- Servicio foreground de ubicación con permisos Android modernos y pruebas de consumo.
- Estrategia de mapas offline con proveedor/licencia compatible.
- Selección futura de proveedor de rutas compatible con motocicletas.
- Pruebas físicas en Samsung A15, Samsung A05s y Honor X7d.

## Validación de esta entrega

Validado en Windows con Flutter SDK local (2026-12-06): proyecto consolidado en una sola carpeta, versión `0.2.0+2`, `dart format lib test` sin cambios pendientes, `flutter analyze --no-pub` sin incidencias, `flutter test --no-pub` con 59 pruebas aprobadas, APK debug compilado y build web release generado en `dist/`. La comprobación en dispositivo Android real sigue pendiente y no se declara rendimiento o comportamiento GPS verificado en campo.

Google Maps, Routes API y Navigation SDK no están integrados y no se añadieron claves de Google. La aplicación mantiene CARTO/OSM y OSRM hasta que se apruebe una migración.
