import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../core/policies/gps_policies.dart';
import '../../core/theme/adventure_colors.dart';
import '../../data/device/android_device_bridge.dart';
import '../../domain/models/motorcycle_profile.dart';
import '../../domain/models/offline_map_region.dart';
import '../../domain/models/service_state.dart';
import '../../features/ai_assistant/assistant_core/nova_activation.dart';
import '../../features/ai_assistant/assistant_core/nova_diagnostics.dart';
import '../../features/ai_assistant/assistant_messages/whatsapp_message_providers.dart';
import '../../features/ai_assistant/assistant_voice/speech_recognition_provider.dart';
import '../../features/ai_assistant/assistant_ui/nova_diagnostics_sheet.dart';
import '../../features/app_updater/app_updater.dart';
import '../../features/dash_v2/models/dash_data.dart';
import '../../features/dash_v2/theme/dash_palette.dart';
import '../providers/dashboard_providers.dart';
import '../providers/notification_providers.dart';
import '../providers/offline_map_providers.dart';
import '../providers/service_providers.dart';
import '../providers/settings_providers.dart';
import '../screens/offline_region_picker_screen.dart';

Future<void> showSettingsSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const SettingsSheet(),
    );

String _novaPhaseLabel(NovaConversationPhase phase) {
  return switch (phase) {
    NovaConversationPhase.ready => 'LISTO',
    NovaConversationPhase.listening => 'ESCUCHANDO',
    NovaConversationPhase.processing => 'PROCESANDO',
    NovaConversationPhase.speaking => 'NOVA RESPONDIENDO',
    NovaConversationPhase.followup => 'CONVERSACIÓN ACTIVA',
    NovaConversationPhase.error => 'ERROR',
    NovaConversationPhase.permissionRequired => 'PERMISO REQUERIDO',
    NovaConversationPhase.closed => 'LISTO',
  };
}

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
    final microphonePermission = ref
        .watch(speechPermissionProvider)
        .asData
        ?.value;
    final conversation = ref.watch(novaActivationRouterProvider);
    final whatsappReader = ref.read(whatsappMessageReaderProvider);
    final conversationLabel = _novaPhaseLabel(conversation.phase);
    final diagnosticCount = ref.watch(novaDiagnosticStoreProvider).length;
    ref.listen(notificationAccessProvider, (_, next) {
      if (next.asData?.value == true &&
          ref.read(appSettingsProvider).novaWhatsappReadingEnabled) {
        unawaited(ref.read(whatsappMessageReaderProvider).setEnabled(true));
      }
    });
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
                    _section('DASH'),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Tema automático', style: _title),
                      subtitle: const Text(
                        'Diurno de 07:00 a 17:59; nocturno de 18:00 a 06:59.',
                        style: _subtitle,
                      ),
                    ),
                    SegmentedButton<DashThemeMode>(
                      segments: const [
                        ButtonSegment(
                          value: DashThemeMode.auto,
                          label: Text('AUTO'),
                        ),
                        ButtonSegment(
                          value: DashThemeMode.day,
                          label: Text('DÍA'),
                        ),
                        ButtonSegment(
                          value: DashThemeMode.night,
                          label: Text('NOCHE'),
                        ),
                      ],
                      selected: {settings.dashThemeMode},
                      onSelectionChanged: (selection) =>
                          controller.setDashThemeMode(selection.first),
                    ),
                    const SizedBox(height: 8),
                    const ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('Estadísticas visibles', style: _title),
                      subtitle: Text(
                        'Elige exactamente 3 de las 4 métricas del viaje.',
                        style: _subtitle,
                      ),
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final stat in DashStat.values)
                          FilterChip(
                            label: Text(stat.label),
                            selected: settings.dashStats.contains(stat),
                            onSelected: (selected) {
                              final next = [...settings.dashStats];
                              if (selected) {
                                if (next.length >= 3) return;
                                next.add(stat);
                              } else {
                                if (next.length <= 1) return;
                                next.remove(stat);
                              }
                              controller.setDashStats(next);
                            },
                          ),
                      ],
                    ),
                    _section('MOTOR Y MARCHAS'),
                    const _MotorcycleProfileSection(),
                    _section('NAVEGACIÓN'),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Avisos de voz', style: _title),
                      subtitle: const Text(
                        'Anuncia la próxima maniobra por el altavoz o intercom.',
                        style: _subtitle,
                      ),
                      value: settings.voiceGuidanceEnabled,
                      onChanged: controller.setVoiceGuidanceEnabled,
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
                        'Follow Camera al navegar',
                        style: _title,
                      ),
                      subtitle: const Text(
                        'En modo libre el mapa no se recentra solo; usa MI UBICACIÓN.',
                        style: _subtitle,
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
                    _section('MAPAS OFFLINE'),
                    _OfflineMapSection(
                      center: gps?.currentLatLng,
                      gpsReady: gpsReady,
                    ),
                    _section('NOVA – ASISTENTE DE VOZ'),
                    _section('ACTIVACIÓN'),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Asistente NOVA', style: _title),
                      subtitle: const Text(
                        'Consultas y acciones locales; sin Gemini ni nube.',
                        style: _subtitle,
                      ),
                      value: settings.novaEnabled,
                      onChanged: (value) async {
                        await controller.setNovaEnabled(value);
                        if (!value) {
                          ref
                              .read(novaActivationRouterProvider.notifier)
                              .closeConversation();
                        }
                      },
                      activeThumbColor: AdventureColors.cyan,
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Estado de conversación',
                        style: _title,
                      ),
                      subtitle: Text(conversationLabel, style: _subtitle),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Diagnóstico de NOVA', style: _title),
                      subtitle: Text(
                        '$diagnosticCount interacción(es) registradas. '
                        'Sin audio ni contenido de WhatsApp.',
                        style: _subtitle,
                      ),
                      trailing: TextButton(
                        onPressed: () => showNovaDiagnosticsSheet(context),
                        child: const Text('VER'),
                      ),
                    ),
                    const ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('Botón NOVA en pantalla', style: _title),
                      subtitle: Text(
                        'Abre la conversación y el micrófono inicia la escucha bajo demanda.',
                        style: _subtitle,
                      ),
                    ),
                    const ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('Hey NOVA', style: _title),
                      subtitle: Text(
                        'No implementado. Arquitectura preparada para un detector local posterior.',
                        style: _subtitle,
                      ),
                    ),
                    const ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('Q58 Max', style: _title),
                      subtitle: Text(
                        'No interceptado. Google Assistant sigue activo; '
                        'el botón NOVA en pantalla continúa disponible.',
                        style: _subtitle,
                      ),
                    ),
                    _section('AUDIO'),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Micrófono bajo demanda',
                        style: _title,
                      ),
                      subtitle: const Text(
                        'El micrófono solo se activa al pulsar el botón de escucha.',
                        style: _subtitle,
                      ),
                      value: settings.novaMicEnabled,
                      onChanged: (value) async {
                        await controller.setNovaMicEnabled(value);
                        if (!value) {
                          ref
                              .read(novaActivationRouterProvider.notifier)
                              .closeConversation();
                        }
                      },
                      activeThumbColor: AdventureColors.cyan,
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Estado de escucha', style: _title),
                      subtitle: Text(conversationLabel, style: _subtitle),
                      trailing: IconButton(
                        onPressed: () => ref
                            .read(novaActivationRouterProvider.notifier)
                            .closeConversation(),
                        icon: const Icon(
                          Icons.stop,
                          color: AdventureColors.orange,
                        ),
                        tooltip: 'Cancelar escucha',
                      ),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Multimedia por voz', style: _title),
                      subtitle: const Text(
                        'Permite reproducir, pausar, cambiar y detener la música.',
                        style: _subtitle,
                      ),
                      value: settings.novaMediaVoiceEnabled,
                      onChanged: controller.setNovaMediaVoiceEnabled,
                      activeThumbColor: AdventureColors.cyan,
                    ),
                    _section('WHATSAPP'),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Leer WhatsApp', style: _title),
                      subtitle: Text(
                        notificationAccess == true
                            ? 'Solo cuando pides: «NOVA, lee el último mensaje». '
                                  'Pendientes en memoria: ${whatsappReader.pendingCount}.'
                            : 'Requiere acceso a notificaciones. Nunca se lee de forma automática.',
                        style: _subtitle,
                      ),
                      value:
                          settings.novaWhatsappReadingEnabled &&
                          whatsappReader.enabled,
                      onChanged: (value) async {
                        if (value && notificationAccess != true) return;
                        await controller.setNovaWhatsappReadingEnabled(value);
                        await whatsappReader.setEnabled(value);
                      },
                      activeThumbColor: AdventureColors.cyan,
                    ),
                    _section('PERMISOS'),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Micrófono', style: _title),
                      subtitle: Text(
                        microphonePermission == null
                            ? 'Comprobando…'
                            : microphonePermission
                            ? 'Concedido'
                            : 'Pendiente o denegado',
                        style: _subtitle,
                      ),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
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
                        onPressed: () async {
                          await ref
                              .read(notificationControllerProvider)
                              .openAccessSettings();
                          ref.invalidate(notificationAccessProvider);
                          await ref
                              .read(whatsappMessageReaderProvider)
                              .syncWithSetting(
                                ref
                                    .read(appSettingsProvider)
                                    .novaWhatsappReadingEnabled,
                              );
                        },
                        child: const Text('ABRIR'),
                      ),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Integración de WhatsApp',
                        style: _title,
                      ),
                      subtitle: Text(
                        whatsappReader.enabled
                            ? 'Activa solo bajo demanda'
                            : 'Desactivada',
                        style: _subtitle,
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
                    _section('ACTUALIZACIONES'),
                    const UpdateSettingsSection(),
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
                        'MapLibre + OpenFreeMap',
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

class _MotorcycleProfileSection extends ConsumerWidget {
  const _MotorcycleProfileSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final controller = ref.read(appSettingsProvider.notifier);
    final active = settings.activeProfile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.two_wheeler, color: AdventureColors.cyan),
          title: const Text('Perfil activo', style: SettingsSheet._title),
          subtitle: Text(_summary(active), style: SettingsSheet._subtitle),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (settings.profiles.length > 1)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Eliminar perfil',
                  onPressed: () =>
                      unawaited(_confirmDelete(context, controller, active)),
                  icon: const Icon(
                    Icons.delete_outline,
                    size: 18,
                    color: AdventureColors.muted,
                  ),
                ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Editar perfil',
                onPressed: () =>
                    unawaited(_editProfile(context, controller, active)),
                icon: const Icon(
                  Icons.edit_outlined,
                  size: 18,
                  color: AdventureColors.cyan,
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: AdventureColors.graphite.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: AdventureColors.cyan.withValues(alpha: 0.18),
            ),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              isExpanded: true,
              value: active.id,
              dropdownColor: AdventureColors.graphiteLight,
              iconEnabledColor: AdventureColors.cyan,
              style: const TextStyle(
                color: AdventureColors.white,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
              items: [
                for (final profile in settings.profiles)
                  DropdownMenuItem(
                    value: profile.id,
                    child: Text(
                      profile.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (id) {
                if (id != null) unawaited(controller.setActiveProfile(id));
              },
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: Wrap(
            spacing: 4,
            children: [
              TextButton.icon(
                onPressed: () => unawaited(_createProfile(context, controller)),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('NUEVO'),
              ),
              TextButton.icon(
                onPressed: () =>
                    unawaited(_editProfile(context, controller, active)),
                icon: const Icon(Icons.tune, size: 16),
                label: const Text('EDITAR'),
              ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.only(bottom: 2),
          child: Text(
            'Valores genéricos de referencia: ajústalos a tu moto. La marcha se estima por velocidad GPS y no se detecta mecánicamente.',
            style: SettingsSheet._subtitle,
          ),
        ),
      ],
    );
  }

  static String _summary(MotorcycleProfile profile) {
    final scale = (profile.tachometerMaxRpm / 1000).toStringAsFixed(
      profile.tachometerMaxRpm % 1000 == 0 ? 0 : 1,
    );
    final redline = (profile.redlineRpm / 1000).toStringAsFixed(1);
    return '6 marchas · escala ${scale}k rpm · línea roja ${redline}k rpm';
  }

  Future<void> _createProfile(
    BuildContext context,
    AppSettingsController controller,
  ) async {
    final created = await controller.createProfile();
    if (!context.mounted) return;
    await _editProfile(context, controller, created);
  }

  Future<void> _editProfile(
    BuildContext context,
    AppSettingsController controller,
    MotorcycleProfile profile,
  ) async {
    final updated = await showDialog<MotorcycleProfile>(
      context: context,
      builder: (_) => _ProfileEditDialog(profile: profile),
    );
    if (updated == null) return;
    await controller.saveProfile(updated);
  }

  Future<void> _confirmDelete(
    BuildContext context,
    AppSettingsController controller,
    MotorcycleProfile active,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AdventureColors.graphiteLight,
        title: const Text(
          'Eliminar perfil',
          style: TextStyle(color: AdventureColors.white, fontSize: 16),
        ),
        content: Text(
          'Se eliminará "${active.name}". Los demás perfiles no cambian.',
          style: SettingsSheet._subtitle,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('CANCELAR'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AdventureColors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('ELIMINAR'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.deleteProfile(active.id);
    }
  }
}

class _ProfileEditDialog extends StatefulWidget {
  const _ProfileEditDialog({required this.profile});

  final MotorcycleProfile profile;

  @override
  State<_ProfileEditDialog> createState() => _ProfileEditDialogState();
}

class _ProfileEditDialogState extends State<_ProfileEditDialog> {
  static const _gearLabels = ['Neutro', '1ª', '2ª', '3ª', '4ª', '5ª'];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _maxRpm;
  late final TextEditingController _redlineRpm;
  late final TextEditingController _gearRatios;
  late final TextEditingController _primaryRatio;
  late final TextEditingController _finalRatio;
  late final TextEditingController _wheelCircumference;
  late final List<TextEditingController> _boundaries;
  String? _error;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.profile.name);
    _maxRpm = TextEditingController(
      text: widget.profile.tachometerMaxRpm.round().toString(),
    );
    _redlineRpm = TextEditingController(
      text: widget.profile.redlineRpm.round().toString(),
    );
    final rpm = widget.profile.rpmConfiguration;
    _gearRatios = TextEditingController(
      text:
          rpm?.gearRatios.map((value) => value.toStringAsFixed(3)).join(', ') ??
          '',
    );
    _primaryRatio = TextEditingController(
      text: rpm?.primaryDriveRatio.toStringAsFixed(3) ?? '',
    );
    _finalRatio = TextEditingController(
      text: rpm?.finalDriveRatio.toStringAsFixed(3) ?? '',
    );
    _wheelCircumference = TextEditingController(
      text: rpm?.wheelCircumferenceM.toStringAsFixed(3) ?? '',
    );
    _boundaries = [
      for (final value in widget.profile.gearBoundariesKmh)
        TextEditingController(text: _formatSpeed(value)),
    ];
  }

  @override
  void dispose() {
    _name.dispose();
    _maxRpm.dispose();
    _redlineRpm.dispose();
    _gearRatios.dispose();
    _primaryRatio.dispose();
    _finalRatio.dispose();
    _wheelCircumference.dispose();
    for (final controller in _boundaries) {
      controller.dispose();
    }
    super.dispose();
  }

  static String _formatSpeed(double value) =>
      value % 1 == 0 ? value.toStringAsFixed(0) : value.toStringAsFixed(1);

  double? _parsePositive(TextEditingController controller) {
    final value = double.tryParse(controller.text.trim().replaceAll(',', '.'));
    if (value == null || !value.isFinite || value <= 0) return null;
    return value;
  }

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final boundaries = [
      for (final controller in _boundaries) _parsePositive(controller),
    ];
    if (boundaries.any((value) => value == null)) {
      setState(() => _error = 'Todos los límites deben ser números positivos.');
      return;
    }
    final values = boundaries.cast<double>();
    for (var i = 1; i < values.length; i++) {
      if (values[i] <= values[i - 1]) {
        setState(
          () => _error = 'Los límites deben ser estrictamente crecientes.',
        );
        return;
      }
    }
    final maxRpm = _parsePositive(_maxRpm);
    final redlineRpm = _parsePositive(_redlineRpm);
    if (maxRpm == null || maxRpm > 20000) {
      setState(() => _error = 'La escala debe estar entre 1 y 20000 rpm.');
      return;
    }
    if (redlineRpm == null || redlineRpm > maxRpm) {
      setState(
        () =>
            _error = 'La línea roja debe ser positiva y no superar la escala.',
      );
      return;
    }
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'El perfil necesita un nombre.');
      return;
    }
    RpmConfiguration? rpmConfiguration;
    final ratioText = _gearRatios.text.trim();
    final primaryText = _primaryRatio.text.trim();
    final finalText = _finalRatio.text.trim();
    final wheelText = _wheelCircumference.text.trim();
    if ([
      ratioText,
      primaryText,
      finalText,
      wheelText,
    ].any((value) => value.isNotEmpty)) {
      final ratios = ratioText
          .split(RegExp(r'[\s,;]+'))
          .where((value) => value.isNotEmpty)
          .map((value) => double.tryParse(value.replaceAll(',', '.')))
          .toList(growable: false);
      final primary = _parsePositive(_primaryRatio);
      final finalDrive = _parsePositive(_finalRatio);
      final wheel = _parsePositive(_wheelCircumference);
      if (ratios.length != 6 ||
          ratios.any(
            (value) => value == null || !value.isFinite || value <= 0,
          ) ||
          primary == null ||
          finalDrive == null ||
          wheel == null) {
        setState(
          () => _error =
              'RPM: completa 6 relaciones y los tres valores mecánicos.',
        );
        return;
      }
      rpmConfiguration = RpmConfiguration(
        gearRatios: List<double>.unmodifiable(ratios.cast<double>()),
        primaryDriveRatio: primary,
        finalDriveRatio: finalDrive,
        wheelCircumferenceM: wheel,
      );
      if (!rpmConfiguration.isValid) {
        setState(() => _error = 'Los datos mecánicos de RPM no son válidos.');
        return;
      }
    }
    Navigator.pop(
      context,
      widget.profile.copyWith(
        name: name,
        gearBoundariesKmh: List<double>.unmodifiable(values),
        tachometerMaxRpm: maxRpm,
        redlineRpm: redlineRpm,
        rpmConfiguration: rpmConfiguration,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AdventureColors.graphiteLight,
      title: const Text(
        'Editar perfil',
        style: TextStyle(color: AdventureColors.white, fontSize: 16),
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _name,
                  style: const TextStyle(color: AdventureColors.white),
                  decoration: const InputDecoration(
                    labelText: 'Nombre del perfil',
                    labelStyle: SettingsSheet._subtitle,
                  ),
                  validator: (value) => (value == null || value.trim().isEmpty)
                      ? 'Escribe un nombre'
                      : null,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Límite superior de cada marcha (km/h)',
                  style: SettingsSheet._title,
                ),
                const SizedBox(height: 4),
                for (var i = 0; i < _boundaries.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 64,
                          child: Text(
                            _gearLabels[i],
                            style: SettingsSheet._subtitle,
                          ),
                        ),
                        Expanded(
                          child: TextFormField(
                            controller: _boundaries[i],
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            style: const TextStyle(
                              color: AdventureColors.white,
                            ),
                            decoration: const InputDecoration(
                              isDense: true,
                              hintText: 'km/h',
                              hintStyle: SettingsSheet._subtitle,
                            ),
                            validator: (value) =>
                                double.tryParse(
                                      (value ?? '').trim().replaceAll(',', '.'),
                                    ) ==
                                    null
                                ? 'Número'
                                : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 6),
                const Text('Tacómetro', style: SettingsSheet._title),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _maxRpm,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(color: AdventureColors.white),
                        decoration: const InputDecoration(
                          labelText: 'Escala máx. (rpm)',
                          labelStyle: SettingsSheet._subtitle,
                        ),
                        validator: (value) =>
                            double.tryParse((value ?? '').trim()) == null
                            ? 'Número'
                            : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _redlineRpm,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(color: AdventureColors.white),
                        decoration: const InputDecoration(
                          labelText: 'Línea roja (rpm)',
                          labelStyle: SettingsSheet._subtitle,
                        ),
                        validator: (value) =>
                            double.tryParse((value ?? '').trim()) == null
                            ? 'Número'
                            : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text(
                  'RPM estimado (opcional)',
                  style: SettingsSheet._title,
                ),
                const SizedBox(height: 4),
                const Text(
                  'Sin relaciones de transmisión y circunferencia de rueda, el DASH mostrará RPM no disponible. Nunca se inventa una lectura real.',
                  style: SettingsSheet._subtitle,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _gearRatios,
                  style: const TextStyle(color: AdventureColors.white),
                  decoration: const InputDecoration(
                    labelText: 'Relaciones 1ª–6ª separadas por coma',
                    hintText: '2.750, 1.850, 1.440, 1.200, 1.050, 0.920',
                    labelStyle: SettingsSheet._subtitle,
                    hintStyle: SettingsSheet._subtitle,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _primaryRatio,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        style: const TextStyle(color: AdventureColors.white),
                        decoration: const InputDecoration(
                          labelText: 'Relación primaria',
                          labelStyle: SettingsSheet._subtitle,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: _finalRatio,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        style: const TextStyle(color: AdventureColors.white),
                        decoration: const InputDecoration(
                          labelText: 'Relación final',
                          labelStyle: SettingsSheet._subtitle,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _wheelCircumference,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: const TextStyle(color: AdventureColors.white),
                  decoration: const InputDecoration(
                    labelText: 'Circunferencia de rueda (m)',
                    labelStyle: SettingsSheet._subtitle,
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: const TextStyle(
                      color: AdventureColors.red,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('CANCELAR'),
        ),
        FilledButton(onPressed: _save, child: const Text('GUARDAR')),
      ],
    );
  }
}

class _OfflineMapSection extends ConsumerWidget {
  const _OfflineMapSection({required this.center, required this.gpsReady});

  final LatLng? center;
  final bool gpsReady;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(offlineMapControllerProvider);
    final controller = ref.read(offlineMapControllerProvider.notifier);
    if (!state.supported) {
      return const ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(
          Icons.offline_bolt_outlined,
          color: AdventureColors.muted,
        ),
        title: Text('Mapas offline', style: SettingsSheet._title),
        subtitle: Text(
          'Las descargas offline solo están disponibles en Android.',
          style: SettingsSheet._subtitle,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(
            Icons.offline_pin_outlined,
            color: AdventureColors.cyan,
          ),
          title: const Text('Mapas offline', style: SettingsSheet._title),
          subtitle: Text(
            state.isLoading
                ? 'Leyendo almacenamiento…'
                : '${state.regions.length} zonas descargadas',
            style: SettingsSheet._subtitle,
          ),
          trailing: IconButton(
            onPressed: state.isLoading
                ? null
                : () => unawaited(controller.refresh()),
            tooltip: 'Actualizar estado offline',
            icon: const Icon(
              Icons.refresh,
              size: 18,
              color: AdventureColors.soft,
            ),
          ),
        ),
        if (state.error != null)
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.fromLTRB(8, 6, 4, 6),
            decoration: BoxDecoration(
              color: AdventureColors.red.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: AdventureColors.red.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  size: 16,
                  color: AdventureColors.red,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    state.error!,
                    style: const TextStyle(
                      color: AdventureColors.soft,
                      fontSize: 9,
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: controller.clearError,
                  icon: const Icon(
                    Icons.close,
                    size: 14,
                    color: AdventureColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(
            Icons.download_for_offline_outlined,
            color: AdventureColors.cyan,
          ),
          title: const Text(
            'Elegir zona rectangular',
            style: SettingsSheet._title,
          ),
          subtitle: const Text(
            'Selecciona cualquier región de Colombia en el mapa. '
            'Descarga claro + oscuro; no requiere GPS. Límite: '
            '3000 teselas / 50 MB.',
            style: SettingsSheet._subtitle,
          ),
          trailing: TextButton(
            onPressed: state.isBusy
                ? null
                : () => unawaited(
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        fullscreenDialog: true,
                        builder: (_) =>
                            OfflineRegionPickerScreen(initialCenter: center),
                      ),
                    ),
                  ),
            child: const Text('ELEGIR'),
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.my_location, color: AdventureColors.cyan),
          title: const Text(
            'Descargar alrededor del GPS',
            style: SettingsSheet._title,
          ),
          subtitle: Text(
            gpsReady
                ? 'Atajo manual centrado en tu posición actual.'
                : 'Se necesita una posición GPS reciente.',
            style: SettingsSheet._subtitle,
          ),
          trailing: TextButton(
            onPressed: gpsReady && !state.isBusy
                ? () => unawaited(_showDownloadDialog(context, ref, center!))
                : null,
            child: const Text('RÁPIDO'),
          ),
        ),
        if (!state.hasRegions && !state.isLoading)
          const Padding(
            padding: EdgeInsets.only(bottom: 4),
            child: Text(
              'No hay mapas descargados. La última ruta calculada seguirá visible aunque el mapa base no tenga teselas.',
              style: SettingsSheet._subtitle,
            ),
          ),
        for (final region in state.regions) _OfflineRegionTile(region: region),
      ],
    );
  }

  Future<void> _showDownloadDialog(
    BuildContext context,
    WidgetRef ref,
    LatLng center,
  ) async {
    final controller = ref.read(offlineMapControllerProvider.notifier);
    var radiusKm = 20.0;
    var maxZoom = 14.0;
    final selection = await showDialog<({double radiusKm, double maxZoom})>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final estimate = OfflineDownloadEstimator.estimate(
              center: center,
              radiusKm: radiusKm,
              minZoom: 8,
              maxZoom: maxZoom,
              styleCount: 2,
            );
            return AlertDialog(
              backgroundColor: AdventureColors.graphiteLight,
              title: const Text(
                'Descargar mapa offline',
                style: TextStyle(color: AdventureColors.white, fontSize: 16),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${center.latitude.toStringAsFixed(3)}, ${center.longitude.toStringAsFixed(3)}',
                    style: SettingsSheet._subtitle,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Radio: ${radiusKm.round()} km',
                    style: SettingsSheet._title,
                  ),
                  Slider(
                    value: radiusKm,
                    min: 5,
                    max: 50,
                    divisions: 9,
                    label: '${radiusKm.round()} km',
                    activeColor: AdventureColors.cyan,
                    onChanged: (value) =>
                        setDialogState(() => radiusKm = value),
                  ),
                  Text(
                    'Zoom máximo: ${maxZoom.round()}',
                    style: SettingsSheet._title,
                  ),
                  Slider(
                    value: maxZoom,
                    min: 12,
                    max: 14,
                    divisions: 2,
                    label: maxZoom.round().toString(),
                    activeColor: AdventureColors.cyan,
                    onChanged: (value) => setDialogState(() => maxZoom = value),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${estimate.tileLabel} · ${estimate.sizeLabel}',
                    style: TextStyle(
                      color: estimate.canDownload
                          ? AdventureColors.cyan
                          : AdventureColors.red,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (!estimate.canDownload)
                    const Text(
                      'Reduce el radio o el zoom para respetar el límite de 3000 teselas / 50 MB.',
                      style: TextStyle(
                        color: AdventureColors.orange,
                        fontSize: 9,
                      ),
                    ),
                  const SizedBox(height: 8),
                  const Text(
                    'La descarga es manual y no se actualiza automáticamente. Requiere conexión.',
                    style: SettingsSheet._subtitle,
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('CANCELAR'),
                ),
                FilledButton(
                  onPressed: estimate.canDownload
                      ? () => Navigator.pop(dialogContext, (
                          radiusKm: radiusKm,
                          maxZoom: maxZoom,
                        ))
                      : null,
                  child: const Text('DESCARGAR'),
                ),
              ],
            );
          },
        );
      },
    );
    if (selection == null || !context.mounted) return;
    final name =
        'Zona ${selection.radiusKm.round()} km · ${center.latitude.toStringAsFixed(2)}, ${center.longitude.toStringAsFixed(2)}';
    final error = await controller.downloadAround(
      center: center,
      radiusKm: selection.radiusKm,
      minZoom: 8,
      maxZoom: selection.maxZoom,
      name: name,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error ?? 'Descarga iniciada. El progreso aparece en Ajustes.',
        ),
      ),
    );
  }
}

class _OfflineRegionTile extends ConsumerWidget {
  const _OfflineRegionTile({required this.region});

  final OfflineMapRegion region;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(offlineMapControllerProvider.notifier);
    final statusColor = region.isComplete
        ? AdventureColors.cyan
        : region.isDownloading
        ? AdventureColors.orange
        : AdventureColors.muted;
    final statusText = region.isComplete
        ? 'COMPLETO'
        : region.isDownloading
        ? 'DESCARGANDO ${(region.progress * 100).round()}%'
        : 'PAUSADO';
    final resources = region.requiredResources > 0
        ? '${region.completedResources}/${region.requiredResources} teselas'
        : 'Teselas sin datos';
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(10, 7, 4, 7),
      decoration: BoxDecoration(
        color: AdventureColors.graphite.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: statusColor.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  region.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SettingsSheet._title,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                statusText,
                style: TextStyle(
                  color: statusColor,
                  fontSize: 8,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
              if (region.isDownloading)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Pausar descarga',
                  onPressed: () => unawaited(controller.pause(region.id)),
                  icon: const Icon(
                    Icons.pause_circle_outline,
                    size: 17,
                    color: AdventureColors.soft,
                  ),
                )
              else if (!region.isComplete)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Reanudar descarga',
                  onPressed: () => unawaited(controller.resume(region.id)),
                  icon: const Icon(
                    Icons.play_circle_outline,
                    size: 17,
                    color: AdventureColors.cyan,
                  ),
                ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Redescargar esta zona en claro + oscuro',
                onPressed: () => unawaited(_openRedownload(context)),
                icon: const Icon(
                  Icons.refresh,
                  size: 17,
                  color: AdventureColors.cyan,
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Borrar mapa offline',
                onPressed: () => unawaited(_confirmDelete(context, controller)),
                icon: const Icon(
                  Icons.delete_outline,
                  size: 17,
                  color: AdventureColors.muted,
                ),
              ),
            ],
          ),
          Text(
            'Zoom ${region.minZoom.round()}–${region.maxZoom.round()} · '
            '${region.styleLabel} · $resources · ${region.sizeLabel}',
            style: SettingsSheet._subtitle,
          ),
          if (region.requiredResources > 0) ...[
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: region.progress.clamp(0.0, 1.0),
                minHeight: 4,
                backgroundColor: AdventureColors.graphiteSoft,
                color: statusColor,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _openRedownload(BuildContext context) {
    final center = LatLng(
      (region.southwest.latitude + region.northeast.latitude) / 2,
      (region.southwest.longitude + region.northeast.longitude) / 2,
    );
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => OfflineRegionPickerScreen(initialCenter: center),
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    OfflineMapController controller,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AdventureColors.graphiteLight,
        title: const Text(
          'Borrar mapa offline',
          style: TextStyle(color: AdventureColors.white, fontSize: 16),
        ),
        content: Text(
          'Se eliminarán las teselas descargadas de "${region.name}". La última ruta visible no se borra.',
          style: SettingsSheet._subtitle,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('CANCELAR'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AdventureColors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('BORRAR'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.delete(region.id);
    }
  }
}
