# Fase 2.2 – Integración nativa Android

Este documento describe la integración nativa implementada para notificaciones y
Bluetooth. También recoge la estimación de marcha por GPS, sus límites y la
validación que todavía requiere un dispositivo Android físico.

## Notificaciones

### Servicio nativo

- `MotoMediaNotificationListener.kt` implementa
  `NotificationListenerService` y conserva la lectura multimedia existente.
- `AndroidManifest.xml` declara el servicio con
  `android.permission.BIND_NOTIFICATION_LISTENER_SERVICE` y el
  `intent-filter` de `android.service.notification.NotificationListenerService`.
- El usuario concede el acceso desde
  `Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS`.
- El listener mantiene las notificaciones solo en memoria y filtra la propia app,
  grupos y resúmenes sin contenido útil.
- Se leen `packageName`, `postTime`, título, texto, texto largo, categoría,
  capacidades de respuesta y acciones disponibles. El nombre visible de la app se
  obtiene con `PackageManager`.

### Puente Flutter

- `EventChannel` `moto_dash_adventure/notifications_events`: emite el snapshot
  `{hasAccess, notifications}` cuando cambia el estado.
- `MethodChannel` `moto_dash_adventure/notifications`:
  - `getNotifications`
  - `isNotificationAccessGranted`
  - `openNotificationListenerSettings`
  - `markAsRead`
  - `dismiss`
  - `openNotification`
  - `reply`
  - `openApp`
- En Dart, `AndroidNotificationService` implementa `NotificationService` y la UI
  no depende de Kotlin.
- En Web y escritorio se muestra el estado no disponible, sin notificaciones
  simuladas. La UI muestra un estado honesto y un acceso directo para conceder el
  permiso en Android.

### Acciones y límites

- **Marcar como leída** solo se habilita si la notificación expone una acción
  compatible. No se presenta como una función universal.
- **Descartar** usa la cancelación de la notificación; es distinto de marcarla
  como leída.
- **Abrir** lanza la app externa con `PackageManager.getLaunchIntentForPackage`.
  No se incrustan Activities de terceros.
- **Responder** es best-effort: solo funciona si la notificación expone un
  `RemoteInput`. Si no está disponible, devuelve `false` y la UI informa del
  error.
- No se persiste el contenido de los mensajes en disco.

## Bluetooth

- Estado real del adaptador: soportado, activado, permiso concedido y posibilidad
  de solicitar el permiso.
- Permiso `BLUETOOTH_CONNECT` en Android 12+; permisos heredados
  `BLUETOOTH`/`BLUETOOTH_ADMIN` limitados a `maxSdkVersion="30"`.
- `MethodChannel` `moto_dash_adventure/bluetooth`:
  - `getBluetoothStatus`
  - `requestBluetoothPermission`
  - `openBluetoothSettings`
  - `openAppSettings`
- `EventChannel` `moto_dash_adventure/bluetooth_events`: publica el snapshot y lo
  refresca cada 2 segundos mientras la UI está suscrita.
- El snapshot incluye dispositivos vinculados y perfiles conectados: A2DP, HFP y
  LE Audio. También indica si el audio está conectado.
- La UI usa la etiqueta general `AUDIO BT`. Bluetooth activo no se muestra como
  dispositivo conectado.
- No se ofrece una conexión genérica al intercomunicador: requiere marca, modelo
  y protocolo específicos, por lo que queda fuera de alcance.

## Marcha estimada

- `GearEstimator` calcula la marcha con la velocidad de GPS vivo:
  `N` 0–3 km/h, `1ª` >3–20, `2ª` >20–35, `3ª` >35–50, `4ª` >50–70 y `5ª` >70.
- Aplica histéresis para evitar cambios por ruido en los umbrales.
- Solo se muestra con modo GPS vivo, snapshot listo y coordenadas válidas.
- Sin señal se muestra `SIN GPS`; en modo DEMO no se presenta `N` como neutro real.
- El icono de ajustes permite ocultar `MARCHA EST.`. La preferencia se conserva
  con `shared_preferences`.

## Validación pendiente

Requiere un teléfono Android físico con `adb`/logcat:

- Probar notificaciones de varias apps, permisos, marcar como leída, descartar,
  abrir y respuesta rápida real.
- Verificar títulos/artistas de Spotify/YouTube Music y el comportamiento al
  cambiar o pausar canciones.
- Comprobar permisos, dispositivos vinculados y perfiles Bluetooth reales.
- Validar el mapa en GPS vivo, la pantalla sin señal y la estimación de marcha con
  velocidad real.

## Fuera de alcance

- Conexión directa al intercomunicador por marca/modelo/protocolo.
- Incrustar Activities de terceros dentro de Flutter.
- Garantizar respuesta rápida en apps que no exponen `RemoteInput`.
- Persistir contenido de notificaciones o mensajes.
