import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/adventure_colors.dart';
import '../../services/interfaces/bluetooth_service.dart';
import '../providers/dashboard_providers.dart';
import '../providers/service_providers.dart';
import 'bluetooth_status_sheet.dart';
import 'settings_sheet.dart';

class TopStatusBar extends ConsumerWidget {
  const TopStatusBar({super.key, this.compact = false, this.section = 'DASH'});

  final bool compact;
  final String section;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clock = ref.watch(clockProvider).asData?.value ?? DateTime.now();
    final telemetryMode = ref.watch(telemetryModeProvider);
    final liveSnapshot = ref.watch(liveGpsSnapshotProvider).asData?.value;
    final gpsConnected = ref.watch(gpsConnectedProvider);
    final bluetooth = ref.watch(bluetoothSnapshotProvider);
    final battery = ref.watch(batteryLevelProvider).asData?.value;

    final isLive = telemetryMode == TelemetryMode.live;
    final leftLabel = gpsConnected
        ? (liveSnapshot?.statusMessage ?? 'GPS activo')
        : 'SIN GPS';

    final hh = clock.hour.toString().padLeft(2, '0');
    final mm = clock.minute.toString().padLeft(2, '0');

    return LayoutBuilder(
      builder: (context, constraints) {
        final heightScale = (constraints.maxHeight / 56).clamp(0.72, 1.0);
        final clockSize = (46 * heightScale).clamp(26.0, 46.0);
        return Row(
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 10 * heightScale,
                        vertical: 4 * heightScale,
                      ),
                      decoration: BoxDecoration(
                        color: AdventureColors.cyan,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        section,
                        style: TextStyle(
                          color: const Color(0xFF04200E),
                          fontFamily: 'BarlowCondensed',
                          fontSize: (14 * heightScale).clamp(9.0, 14.0),
                          fontWeight: FontWeight.w600,
                          letterSpacing: 2.2,
                        ),
                      ),
                    ),
                    SizedBox(width: 14 * heightScale),
                    Text(
                      leftLabel,
                      style: TextStyle(
                        color: isLive
                            ? (gpsConnected
                                  ? AdventureColors.cyan
                                  : AdventureColors.orange)
                            : AdventureColors.white,
                        fontFamily: 'Barlow',
                        fontSize: (22 * heightScale).clamp(12.0, 22.0),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '$hh:$mm',
                style: TextStyle(
                  color: AdventureColors.white,
                  fontFamily: 'BarlowCondensed',
                  fontSize: clockSize,
                  height: 1,
                  fontWeight: FontWeight.w600,
                  letterSpacing: clockSize * 0.04,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _GpsModeButton(
                      isLive: true,
                      gpsConnected: gpsConnected,
                      scale: heightScale,
                      onTap: null,
                    ),
                    SizedBox(width: 16 * heightScale),
                    _BluetoothButton(
                      snapshot: bluetooth,
                      scale: heightScale,
                      onTap: () => showBluetoothStatusSheet(context),
                    ),
                    SizedBox(width: 16 * heightScale),
                    if (battery != null)
                      _BatteryItem(level: battery, scale: heightScale),
                    SizedBox(width: 8 * heightScale),
                    _SettingsButton(
                      scale: heightScale,
                      onTap: () => showSettingsSheet(context),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _GpsModeButton extends StatelessWidget {
  const _GpsModeButton({
    required this.isLive,
    required this.gpsConnected,
    required this.scale,
    required this.onTap,
  });

  final bool isLive;
  final bool gpsConnected;
  final double scale;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = isLive
        ? (gpsConnected ? AdventureColors.cyan : AdventureColors.orange)
        : AdventureColors.soft;

    return Semantics(
      button: onTap != null,
      label: gpsConnected ? 'GPS activo' : 'GPS sin señal',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: 10 * scale,
            vertical: 5 * scale,
          ),
          decoration: BoxDecoration(
            color: isLive
                ? color.withValues(alpha: 0.14)
                : AdventureColors.graphiteLight,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: isLive
                  ? color.withValues(alpha: 0.65)
                  : AdventureColors.muted.withValues(alpha: 0.25),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isLive ? Icons.gps_fixed : Icons.satellite_alt,
                size: (20 * scale).clamp(12.0, 20.0),
                color: isLive ? color : AdventureColors.cyan,
              ),
              SizedBox(width: 6 * scale),
              Text(
                gpsConnected ? 'GPS ACTIVO' : 'SIN GPS',
                style: TextStyle(
                  color: color,
                  fontFamily: 'Barlow',
                  fontSize: (16 * scale).clamp(10.0, 16.0),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BluetoothButton extends StatelessWidget {
  const _BluetoothButton({
    required this.snapshot,
    required this.scale,
    required this.onTap,
  });

  final BluetoothSnapshot? snapshot;
  final double scale;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final available = snapshot?.supported ?? false;
    final connected = snapshot?.audioConnected ?? false;
    final enabled = snapshot?.enabled ?? false;
    final color = connected
        ? AdventureColors.cyan
        : (available && enabled
              ? AdventureColors.orange
              : AdventureColors.muted);
    final label = !available
        ? 'BT N/D'
        : connected
        ? 'AUDIO BT'
        : enabled
        ? 'BT ACTIVO'
        : 'BT OFF';

    return Tooltip(
      message: !available
          ? 'Bluetooth no disponible'
          : connected
          ? 'Audio Bluetooth conectado'
          : enabled
          ? 'Bluetooth activado sin audio conectado'
          : 'Bluetooth desactivado',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 4 * scale,
            vertical: 2 * scale,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                connected ? Icons.bluetooth_audio : Icons.bluetooth,
                size: (22 * scale).clamp(13.0, 22.0),
                color: color,
              ),
              SizedBox(width: 6 * scale),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontFamily: 'Barlow',
                  fontSize: (18 * scale).clamp(10.0, 18.0),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsButton extends StatelessWidget {
  const _SettingsButton({required this.scale, required this.onTap});

  final double scale;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Ajustes',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: EdgeInsets.all(3 * scale),
          child: Icon(
            Icons.settings,
            size: (20 * scale).clamp(12.0, 20.0),
            color: AdventureColors.muted,
          ),
        ),
      ),
    );
  }
}

class _BatteryItem extends StatelessWidget {
  const _BatteryItem({required this.level, required this.scale});

  final int level;
  final double scale;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.battery_6_bar,
          size: (26 * scale).clamp(15.0, 26.0),
          color: AdventureColors.cyan,
        ),
        SizedBox(width: 5 * scale),
        Text(
          '$level%',
          style: TextStyle(
            color: AdventureColors.soft,
            fontFamily: 'Barlow',
            fontSize: (18 * scale).clamp(10.0, 18.0),
          ),
        ),
      ],
    );
  }
}
