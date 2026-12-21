# Moto Dash Adventure

Tablero digital horizontal para motocicleta, construido con Flutter/Dart.

## Estado funcional

- **DASH:** tacómetro semicircular virtual con escala y línea roja configurables por perfil, velocidad GPS, seis marchas estimadas con histéresis de 3 km/h y barra de zonas de velocidad. El tema automático usa día 07:00–17:59 y noche 18:00–06:59, con modos manuales y 3 estadísticas visibles configurables de 4. La brújula usa el sensor de rotación de Android y cae a rumbo GPS cuando el sensor no es fiable. RPM, marcha y rumbo se identifican como estimaciones; no existe lectura de ECU ni de sensores mecánicos.
- **MAPA:** MapLibre GL con estilo claro `liberty` de día y oscuro de noche, atribución OSM/OpenFreeMap y sin claves de API. Muestra posición y rastro únicamente con GPS válido. El buscador permite texto, categorías, favoritos y recientes; sin GPS se puede buscar, pero no calcular ruta. El panel lateral conserva destino/paradas/indicaciones. Con ruta activa detecta desvíos sostenidos (>55 m durante 8 s), recalcula por OSRM conservando la ruta anterior y limita los recálculos automáticos a uno cada 20 s; también permite recálculo manual.
- **MAPAS OFFLINE:** descarga manual de cualquier región rectangular de Colombia desde Ajustes, sin depender del GPS. Se descargan los estilos claro y oscuro para la misma zona, con límite total de 3000 teselas, 50 MB y 4 solicitudes concurrentes. El progreso se puede pausar, reanudar y borrar; las zonas antiguas se conservan y pueden redescargarse. Sin teselas descargadas, la última ruta calculada sigue visible. No hay recálculo offline.
- **Navegación v0.3.0:** panel lateral LIMPIO/TRIP/MAPA, viaje manual persistente con distancia/tiempo/promedio/máxima, seguimiento tipo Waze con cámara, ruta recorrida/pendiente, buscador con tarjeta y paradas, avisos TTS opcionales y apertura secundaria en Waze.
- **Mapas offline v0.3.0:** recuadro arrastrable y redimensionable con estimación de teselas y tamaño en tiempo real.
- **MEDIA:** controla sesiones multimedia Android cuando el sistema las expone. En web/escritorio muestra estado no disponible, sin playlist simulada. GPS, Bluetooth y notificaciones también quedan en estados no disponibles fuera de Android.
- **NOTIFICACIONES:** lee notificaciones reales en Android con permiso concedido. Las acciones quedan bloqueadas por defecto y solo se habilitan tras confirmar GPS reciente (<2 s), precisión ≤15 m y velocidad <1,5 km/h durante 4 s. Al detectar movimiento o dato dudoso se bloquean. Respuestas rápidas usan frases predefinidas, sin teclado.
- **Bluetooth:** integración Android nativa; en plataformas no compatibles se muestra no disponible.
- **Ajustes:** tema del DASH, estadísticas visibles, mostrar/ocultar marcha estimada, perfiles de moto editables con configuración opcional de transmisión para RPM, escala de interfaz, zoom inicial, seguimiento GPS y mapas offline; se persisten en el dispositivo.

## Perfiles de moto

Los perfiles son genéricos y editables. Cada uno define un nombre, los seis límites superiores de marcha (N, 1ª a 5ª; la 6ª queda por encima del último límite), la escala máxima del tacómetro y la línea roja. Opcionalmente admite relaciones de transmisión, relación primaria, relación final y circunferencia de rueda para estimar RPM de forma física. Se pueden crear, duplicar mediante edición de una copia, seleccionar y eliminar. Los valores iniciales son solo referencias: no se han inventado datos mecánicos ni se detecta la marcha real. Ajusta los valores a tu moto.

## Datos y límites

La app inicia en GPS real. No existe modo DEMO de producción. Si no hay señal, velocidad/marcha/rumbo quedan sin dato, no se generan posiciones de usuario y no se muestran datos de clima ni batería simulados. El nivel real de batería se refresca cada minuto mientras la app está activa. Los mocks permanecen exclusivamente en `test/`.

La RPM solo se calcula si el perfil incluye relaciones de transmisión, relación primaria, relación final y circunferencia de rueda, usando velocidad GPS y marcha estimada. Sin esos datos el DASH muestra `RPM N/D`; nunca se deriva RPM de la escala visual del tacómetro ni se presenta como lectura real del motor. La marcha se estima por los límites de velocidad del perfil; no detecta la marcha mecánica real.

El rumbo se toma del sensor de rotación de Android, con acelerómetro y magnetómetro como respaldo. Si la lectura es antigua o poco fiable, se usa el rumbo GPS solo con velocidad suficiente (≥5 km/h). El rumbo mostrado se suaviza para evitar saltos.

Nominatim se consulta solo al enviar manualmente una búsqueda o elegir una categoría (sin autocompletado), con espera mínima de 1 segundo entre peticiones y caché en memoria. Con GPS válido, la búsqueda se sesga a un `viewbox` de ±0,8°; sin GPS se permite buscar sin sesgo, pero se bloquea el cálculo de ruta hasta tener una posición válida. Favoritos y recientes se guardan localmente. Antes de publicar, completar el User-Agent con un correo o URL de contacto mantenido por el proyecto. Se debe usar un identificador de aplicación/contacto mantenido por el proyecto y respetar la política de Nominatim.

OSRM público se consulta con perfil `driving`, orientado a coche. Por tanto, sus rutas e instrucciones no están optimizadas ni garantizadas para motocicletas. No se cambia el proveedor/perfil hasta una decisión posterior.

MapLibre y OpenFreeMap se usan con atribución visible. La atribución de OpenStreetMap y OpenFreeMap abre sus páginas oficiales en Android solo mediante HTTPS y dominios permitidos (`openstreetmap.org`/`openfreemap.org` y subdominios). Los mapas offline se seleccionan manualmente con un rectángulo sobre el mapa y están sujetos a los términos y disponibilidad de OpenFreeMap; no se implementa descarga masiva automática. Cada selección descarga los estilos claro y oscuro. El límite total de 3000 teselas/50 MB es una salvaguarda de la app, no una garantía de servicio.

## Ejecutar

```powershell
flutter pub get
flutter run -d chrome
flutter test
flutter analyze
flutter build apk --debug
flutter build apk --release
flutter build web --release
```

Para Android, revisa permisos de ubicación, Bluetooth y acceso a notificaciones en el teléfono. La ejecución con pantalla bloqueada aún no se garantiza: falta implementar y validar un servicio Android de ubicación en primer plano.

## Instalar el APK

Usa `dist\moto-dash-adventure-debug.apk` para pruebas o `dist\moto-dash-adventure-release.apk` para la build release, generados desde este proyecto con versión `0.3.0+3`. El APK release usa la clave debug hasta configurar una firma propia. Antes de instalar, desinstala cualquier versión anterior de Moto Dash Adventure del teléfono para evitar que Android conserve la app vieja. No instales APK de otras carpetas o copias del proyecto.

## Pendiente de producción

- Identificador de aplicación propio y firma release.
- Servicio foreground de ubicación con permisos Android modernos y pruebas de consumo.
- Selección futura de proveedor de rutas compatible con motocicletas.
- Validación física de brújula, mapas online/offline, modo avión, reinicio e instalación del APK en Samsung A15, Samsung A05s y Honor X7d.
- Retirar la dependencia `flutter_map` cuando la migración a MapLibre quede validada en dispositivo.

## Validación de esta entrega

Validado en Windows con Flutter SDK local (2026-12-09): versión `0.3.0+3`, `dart format lib test` sin cambios pendientes, `flutter analyze --no-pub` sin incidencias, `flutter test --no-pub` con 86 pruebas aprobadas, APK debug, APK release y build web release compilados. Los entregables anteriores quedaron archivados en `dist/archive/2026-12-07-pre-dash-v2/`. La comprobación en dispositivo Android real sigue pendiente y no se declara rendimiento, brújula, mapas offline, cambio de estilo en mapa ni comportamiento GPS verificado en campo.

Google Maps, Routes API y Navigation SDK no están integrados y no se añadieron claves de Google. La aplicación usa MapLibre/OpenFreeMap y OSRM.
