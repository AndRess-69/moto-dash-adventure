import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/policies/gps_policies.dart';
import '../../core/theme/adventure_colors.dart';
import '../../domain/models/service_state.dart';
import '../providers/dashboard_providers.dart';
import '../providers/settings_providers.dart';
import '../providers/notification_providers.dart';
import '../providers/service_providers.dart';
import '../../data/device/android_device_bridge.dart';

Future<void> showSettingsSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const SettingsSheet(),
    );

class SettingsSheet extends ConsumerWidget {
  const SettingsSheet({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final controller = ref.read(appSettingsProvider.notifier);
    final gps = ref.watch(liveGpsSnapshotProvider).asData?.value;
    final battery = ref.watch(batteryLevelProvider).asData?.value;
    final bt = ref.watch(bluetoothSnapshotProvider);
    final notificationAccess = ref
        .watch(notificationAccessProvider)
        .asData
        ?.value;
    final gpsReady =
        gps?.status == ServiceStatus.ready &&
        gps?.currentLatLng != null &&
        GpsPolicies.isFresh(gps?.lastPositionAge);
    final gpsText = gpsReady
        ? 'GPS activo · ±${gps?.accuracyMeters?.round() ?? '—'} m'
        : 'Sin GPS';
    return SafeArea(
      child: FractionallySizedBox(
        heightFactor: .88,
        child: Container(
          margin: const EdgeInsets.all(8),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AdventureColors.graphiteLight, AdventureColors.graphite],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: AdventureColors.cyan.withValues(alpha: .3),
            ),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  const Icon(Icons.tune, color: AdventureColors.cyan),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'AJUSTES',
                      style: TextStyle(
                        color: AdventureColors.white,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, color: AdventureColors.soft),
                  ),
                ],
              ),
              Expanded(
                child: ListView(
                  children: [
                    _section('TACÓMETRO'),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Mostrar marcha estimada',
                        style: _title,
                      ),
                      subtitle: const Text(
                        'Calculada por velocidad GPS; no detecta la marcha mecánica real.',
                        style: _subtitle,
                      ),
                      value: settings.showGearEstimate,
                      onChanged: controller.setShowGearEstimate,
                      activeThumbColor: AdventureColors.cyan,
                    ),
                    _section('PANTALLA'),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Tamaño de texto', style: _title),
                      subtitle: Text(
                        '${(settings.uiScale * 100).round()}%',
                        style: _subtitle,
                      ),
                      trailing: SizedBox(
                        width: 150,
                        child: Slider(
                          value: settings.uiScale,
                          min: .85,
                          max: 1.15,
                          divisions: 6,
                          onChanged: controller.setUiScale,
                          activeColor: AdventureColors.cyan,
                        ),
                      ),
                    ),
                    _section('GPS Y VIAJE'),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(
                        Icons.gps_fixed,
                        color: AdventureColors.cyan,
                      ),
                      title: const Text('Estado GPS', style: _title),
                      subtitle: Text(gpsText, style: _subtitle),
                      trailing: TextButton(
                        onPressed: AndroidDeviceBridge.openLocationSettings,
                        child: const Text('PERMISOS'),
                      ),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Seguir mi ubicación en el mapa',
                        style: _title,
                      ),
                      value: settings.followGps,
                      onChanged: controller.setFollowGps,
                      activeThumbColor: AdventureColors.cyan,
                    ),
                    const ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('Registro del viaje', style: _title),
                      subtitle: Text(
                        'Activo mientras la aplicación está abierta. El seguimiento con pantalla bloqueada aún no está implementado.',
                        style: _subtitle,
                      ),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Zoom inicial del mapa', style: _title),
                      subtitle: Text(
                        settings.initialZoom.toStringAsFixed(0),
                        style: _subtitle,
                      ),
                      trailing: SizedBox(
                        width: 150,
                        child: Slider(
                          value: settings.initialZoom,
                          min: 8,
                          max: 18,
                          divisions: 10,
                          onChanged: controller.setInitialZoom,
                          activeColor: AdventureColors.cyan,
                        ),
                      ),
                    ),
                    _section('SEGURIDAD'),
                    const ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.lock_outline,
                        color: AdventureColors.orange,
                      ),
                      title: Text(
                        'Acciones de notificaciones bloqueadas en movimiento',
                        style: _title,
                      ),
                      subtitle: Text(
                        'Regla de seguridad fija. No se puede desactivar.',
                        style: _subtitle,
                      ),
                    ),
                    _section('SISTEMA'),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(
                        Icons.bluetooth,
                        color: AdventureColors.cyan,
                      ),
                      title: const Text('Bluetooth', style: _title),
                      subtitle: Text(
                        bt == null
                            ? 'Estado no disponible'
                            : (bt.audioConnected
                                  ? 'Audio conectado'
                                  : bt.enabled
                                  ? 'Activado · sin audio conectado'
                                  : 'Desactivado'),
                        style: _subtitle,
                      ),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(
                        Icons.notifications_active_outlined,
                        color: AdventureColors.cyan,
                      ),
                      title: const Text(
                        'Acceso a notificaciones',
                        style: _title,
                      ),
                      subtitle: Text(
                        notificationAccess == null
                            ? 'Comprobando…'
                            : notificationAccess
                            ? 'Concedido'
                            : 'No concedido',
                        style: _subtitle,
                      ),
                      trailing: TextButton(
                        onPressed: () => ref
                            .read(notificationControllerProvider)
                            .openAccessSettings(),
                        child: const Text('ABRIR'),
                      ),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(
                        Icons.battery_std,
                        color: AdventureColors.cyan,
                      ),
                      title: const Text('Batería del teléfono', style: _title),
                      subtitle: Text(
                        battery == null ? 'Datos no disponibles' : '$battery%',
                        style: _subtitle,
                      ),
                    ),
                    const ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.info_outline,
                        color: AdventureColors.cyan,
                      ),
                      title: Text('Moto Dash Adventure', style: _title),
                      subtitle: Text(
                        'Versión 0.1.0 · Diagnóstico básico',
                        style: _subtitle,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static const _title = TextStyle(
    color: AdventureColors.white,
    fontSize: 12,
    fontWeight: FontWeight.w600,
  );
  static const _subtitle = TextStyle(
    color: AdventureColors.muted,
    fontSize: 10,
  );
  Widget _section(String text) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 5),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Text(
        text,
        style: const TextStyle(
          color: AdventureColors.cyan,
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.3,
        ),
      ),
    ),
  );
}
