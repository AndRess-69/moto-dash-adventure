import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/adventure_colors.dart';
import '../../services/interfaces/bluetooth_service.dart';
import '../providers/service_providers.dart';

Future<void> showBluetoothStatusSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => const BluetoothStatusSheet(),
  );
}

class BluetoothStatusSheet extends ConsumerStatefulWidget {
  const BluetoothStatusSheet({super.key});

  @override
  ConsumerState<BluetoothStatusSheet> createState() =>
      _BluetoothStatusSheetState();
}

class _BluetoothStatusSheetState extends ConsumerState<BluetoothStatusSheet>
    with WidgetsBindingObserver {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(ref.read(bluetoothServiceProvider).refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(bluetoothServiceProvider).refresh());
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(bluetoothStatusProvider);
    final snapshot = async.asData?.value.data;
    final service = ref.read(bluetoothServiceProvider);
    final error = async.error;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.82;

    return SafeArea(
      child: Container(
        constraints: BoxConstraints(maxHeight: maxHeight),
        margin: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [AdventureColors.graphiteLight, AdventureColors.graphite],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: AdventureColors.cyan.withValues(alpha: 0.32),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Header(
              snapshot: snapshot,
              onClose: () => Navigator.of(context).pop(),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (snapshot != null) ...[
                      _StatusRow(snapshot: snapshot),
                      if (snapshot.message != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          snapshot.message!,
                          style: const TextStyle(
                            color: AdventureColors.orange,
                            fontSize: 10,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      _Actions(
                        snapshot: snapshot,
                        busy: _busy,
                        error: error,
                        onRequestPermission: () => _run(() async {
                          await service.requestPermission();
                          await service.refresh();
                          return null;
                        }),
                        onOpenBluetoothSettings: () =>
                            _run(service.openBluetoothSettings),
                        onOpenAppSettings: () => _run(service.openAppSettings),
                        onRefresh: () => _run(service.refresh),
                      ),
                      const SizedBox(height: 10),
                      _Devices(snapshot: snapshot),
                      const SizedBox(height: 8),
                      const Text(
                        'La conexión se gestiona en Ajustes Bluetooth del '
                        'sistema. Esta app solo muestra el estado real.',
                        style: TextStyle(
                          color: AdventureColors.muted,
                          fontSize: 8,
                          height: 1.35,
                        ),
                      ),
                    ] else if (async.isLoading)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(
                          child: CircularProgressIndicator(
                            color: AdventureColors.cyan,
                          ),
                        ),
                      )
                    else
                      _Unavailable(
                        message:
                            error?.toString() ??
                            'No se pudo leer el estado Bluetooth.',
                        onRetry: () => _run(service.refresh),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _run(Future<Object?> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    await action();
    if (mounted) {
      setState(() => _busy = false);
    }
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.snapshot, required this.onClose});

  final BluetoothSnapshot? snapshot;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final connected = snapshot?.audioConnected ?? false;
    final color = connected
        ? AdventureColors.cyan
        : (snapshot?.enabled ?? false)
        ? AdventureColors.orange
        : AdventureColors.muted;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 6),
      child: Row(
        children: [
          Icon(Icons.bluetooth_audio, color: color, size: 24),
          const SizedBox(width: 8),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'AUDIO BT',
                  style: TextStyle(
                    color: AdventureColors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
                Text(
                  'Estado y dispositivos vinculados',
                  style: TextStyle(color: AdventureColors.muted, fontSize: 9),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onClose,
            icon: const Icon(Icons.close, color: AdventureColors.soft),
            tooltip: 'Cerrar',
          ),
        ],
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({required this.snapshot});

  final BluetoothSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final adapter = !snapshot.supported
        ? 'NO DISPONIBLE'
        : snapshot.enabled
        ? 'ENCENDIDO'
        : 'APAGADO';
    final permission = snapshot.permissionGranted ? 'CONCEDIDO' : 'PENDIENTE';
    final audio = snapshot.audioConnected ? 'CONECTADO' : 'SIN CONEXIÓN';
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        _StatusPill(label: 'ADAPTADOR', value: adapter),
        _StatusPill(label: 'PERMISO', value: permission),
        _StatusPill(
          label: 'AUDIO',
          value: audio,
          active: snapshot.audioConnected,
        ),
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.label,
    required this.value,
    this.active = false,
  });

  final String label;
  final String value;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = active ? AdventureColors.cyan : AdventureColors.soft;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: AdventureColors.graphite.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label ',
            style: const TextStyle(
              color: AdventureColors.muted,
              fontSize: 7,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 8,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({
    required this.snapshot,
    required this.busy,
    required this.error,
    required this.onRequestPermission,
    required this.onOpenBluetoothSettings,
    required this.onOpenAppSettings,
    required this.onRefresh,
  });

  final BluetoothSnapshot snapshot;
  final bool busy;
  final Object? error;
  final VoidCallback onRequestPermission;
  final VoidCallback onOpenBluetoothSettings;
  final VoidCallback onOpenAppSettings;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final needsPermission =
        snapshot.supported &&
        !snapshot.permissionGranted &&
        snapshot.canRequestPermission;
    final deniedPermission =
        snapshot.supported && !snapshot.permissionGranted && !needsPermission;
    return Wrap(
      spacing: 7,
      runSpacing: 7,
      children: [
        if (needsPermission)
          _ActionButton(
            label: 'SOLICITAR PERMISO',
            icon: Icons.security,
            color: AdventureColors.orange,
            onTap: busy ? null : onRequestPermission,
          ),
        if (deniedPermission)
          _ActionButton(
            label: 'AJUSTES DE LA APP',
            icon: Icons.settings_applications,
            color: AdventureColors.orange,
            onTap: busy ? null : onOpenAppSettings,
          ),
        if (snapshot.supported &&
            snapshot.permissionGranted &&
            !snapshot.enabled)
          _ActionButton(
            label: 'ABRIR AJUSTES BLUETOOTH',
            icon: Icons.bluetooth,
            color: AdventureColors.cyan,
            onTap: busy ? null : onOpenBluetoothSettings,
          ),
        if (snapshot.supported)
          _ActionButton(
            label: 'ACTUALIZAR',
            icon: Icons.refresh,
            onTap: busy ? null : onRefresh,
          ),
        if (snapshot.supported && snapshot.enabled)
          _ActionButton(
            label: 'AJUSTES BLUETOOTH',
            icon: Icons.open_in_new,
            onTap: busy ? null : onOpenBluetoothSettings,
          ),
        if (busy)
          const Padding(
            padding: EdgeInsets.all(6),
            child: SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AdventureColors.cyan,
              ),
            ),
          ),
        if (error != null)
          const Text(
            'No se pudo actualizar el estado Bluetooth.',
            style: TextStyle(color: AdventureColors.orange, fontSize: 9),
          ),
      ],
    );
  }
}

class _Devices extends StatelessWidget {
  const _Devices({required this.snapshot});

  final BluetoothSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    if (!snapshot.supported ||
        !snapshot.enabled ||
        !snapshot.permissionGranted) {
      return const SizedBox.shrink();
    }
    final devices = snapshot.bondedDevices;
    if (devices.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Text(
          'SIN DISPOSITIVOS VINCULADOS',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AdventureColors.muted,
            fontSize: 9,
            letterSpacing: 0.8,
          ),
        ),
      );
    }
    final sorted = [...devices]
      ..sort((a, b) {
        if (a.audioConnected != b.audioConnected) {
          return a.audioConnected ? -1 : 1;
        }
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'DISPOSITIVOS VINCULADOS · ${sorted.length}',
          style: const TextStyle(
            color: AdventureColors.muted,
            fontSize: 7,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 5),
        ...sorted.map((device) => _DeviceTile(device: device)),
      ],
    );
  }
}

class _DeviceTile extends StatelessWidget {
  const _DeviceTile({required this.device});

  final BluetoothDevice device;

  @override
  Widget build(BuildContext context) {
    final connected = device.audioConnected;
    final color = connected ? AdventureColors.cyan : AdventureColors.muted;
    final profiles = device.connectedProfiles;
    return Container(
      margin: const EdgeInsets.only(bottom: 5),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      decoration: BoxDecoration(
        color: connected
            ? AdventureColors.cyan.withValues(alpha: 0.07)
            : AdventureColors.graphite.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: connected
              ? AdventureColors.cyan.withValues(alpha: 0.3)
              : AdventureColors.graphiteLight,
        ),
      ),
      child: Row(
        children: [
          Icon(
            connected ? Icons.headphones : Icons.bluetooth,
            color: color,
            size: 18,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  device.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: connected
                        ? AdventureColors.white
                        : AdventureColors.soft,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  device.id,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AdventureColors.muted,
                    fontSize: 7,
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ),
          ),
          if (profiles.isNotEmpty)
            Wrap(
              spacing: 4,
              children: profiles
                  .map(
                    (profile) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AdventureColors.cyan.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        profile.name,
                        style: const TextStyle(
                          color: AdventureColors.cyan,
                          fontSize: 6,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  )
                  .toList(growable: false),
            )
          else
            Text(
              connected ? 'CONECTADO' : 'VINCULADO',
              style: TextStyle(
                color: color,
                fontSize: 7,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
        ],
      ),
    );
  }
}

class _Unavailable extends StatelessWidget {
  const _Unavailable({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        children: [
          const Icon(
            Icons.bluetooth_disabled,
            color: AdventureColors.muted,
            size: 28,
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AdventureColors.orange, fontSize: 10),
          ),
          const SizedBox(height: 8),
          _ActionButton(
            label: 'REINTENTAR',
            icon: Icons.refresh,
            onTap: onRetry,
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.icon,
    required this.onTap,
    this.color = AdventureColors.iceBlue,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color.withValues(alpha: 0.45)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: color),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 8,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
