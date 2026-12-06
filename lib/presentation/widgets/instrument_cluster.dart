import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/adventure_colors.dart';
import '../../domain/models/gear_estimate.dart';
import '../../domain/models/ride_telemetry.dart';
import '../../domain/models/tachometer_zone.dart';
import '../providers/dashboard_providers.dart';
import '../providers/settings_providers.dart';
import 'tft_tachometer.dart';

class InstrumentCluster extends ConsumerWidget {
  const InstrumentCluster({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final telemetry = ref.watch(rideTelemetryProvider);
    final gpsValid = ref.watch(gpsConnectedProvider);

    final gear = ref.watch(gearEstimateProvider);
    final showGear = ref.watch(appSettingsProvider.select((settings) => settings.showGearEstimate));
    if (!gpsValid) return TftTachometer(rpm: 0, speedKmh: 0, zone: TachometerZone.normal, showGear: showGear, gearLabel: '—', gearHasSignal: false, gpsValid: false);
    return telemetry.when(
      data: (data) {
        return _LiveTachometer(telemetry: data, gear: gear, showGear: showGear);
      },
      loading: () => TftTachometer(rpm: 0, speedKmh: 0, zone: TachometerZone.normal, showGear: showGear, gearLabel: '—', gearHasSignal: false, gpsValid: false),
      error: (error, _) => TftTachometer(rpm: 0, speedKmh: 0, zone: TachometerZone.normal, showGear: showGear, gearLabel: '—', gearHasSignal: false, gpsValid: false),
    );
  }
}

class _LiveTachometer extends StatefulWidget {
  const _LiveTachometer({
    required this.telemetry,
    required this.gear,
    required this.showGear,
  });

  final RideTelemetry telemetry;
  final GearEstimate gear;
  final bool showGear;

  @override
  State<_LiveTachometer> createState() => _LiveTachometerState();
}

class _LiveTachometerState extends State<_LiveTachometer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late double _fromRpm;
  late double _toRpm;
  late double _fromSpeed;
  late double _toSpeed;

  @override
  void initState() {
    super.initState();
    _fromRpm = widget.telemetry.rpm.value;
    _toRpm = widget.telemetry.rpm.value;
    _fromSpeed = widget.telemetry.speed.kmh;
    _toSpeed = widget.telemetry.speed.kmh;
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
  }

  @override
  void didUpdateWidget(covariant _LiveTachometer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextRpm = widget.telemetry.rpm.value;
    final nextSpeed = widget.telemetry.speed.kmh;
    if (nextRpm != _toRpm || nextSpeed != _toSpeed) {
      final t = Curves.easeOutCubic.transform(_controller.value);
      _fromRpm = _lerp(_fromRpm, _toRpm, t);
      _fromSpeed = _lerp(_fromSpeed, _toSpeed, t);
      _toRpm = nextRpm;
      _toSpeed = nextSpeed;
      _controller
        ..value = 0
        ..forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double _lerp(double a, double b, double t) => a + (b - a) * t;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _controller.isAnimating
            ? Curves.easeOutCubic.transform(_controller.value)
            : 1.0;
        final rpm = _lerp(_fromRpm, _toRpm, t);
        final speed = _lerp(_fromSpeed, _toSpeed, t);
        return TftTachometer(
          rpm: rpm,
          speedKmh: speed,
          zone: TachometerZone.forSpeed(speed),
          showGear: widget.showGear,
          gearLabel: widget.gear.label,
          gearHasSignal: widget.gear.hasSignal,
        );
      },
    );
  }
}

/// Lectura compacta de velocidad y RPM para la pantalla MAPA.
class CompactTelemetryReadout extends ConsumerWidget {
  const CompactTelemetryReadout({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final telemetry = ref.watch(rideTelemetryProvider).asData?.value;
    if (!ref.watch(gpsConnectedProvider) || telemetry == null) {
      return const Center(
        child: Text(
          'SIN GPS',
          style: TextStyle(
            color: AdventureColors.muted,
            fontSize: 8,
            letterSpacing: 1,
          ),
        ),
      );
    }

    final color = tftZoneColor(telemetry.zone);
    return LayoutBuilder(
      builder: (context, constraints) {
        final tight = constraints.maxHeight < 100;
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    telemetry.speed.kmh.toStringAsFixed(0),
                    style: TextStyle(
                      color: AdventureColors.white,
                      fontSize: tight ? 30 : 40,
                      height: 0.9,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'km/h',
                    style: TextStyle(
                      color: AdventureColors.iceBlue,
                      fontSize: tight ? 8 : 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Icon(Icons.speed, size: tight ? 14 : 18, color: color),
                  const SizedBox(width: 3),
                  Text(
                    '${(telemetry.rpm.value / 1000).toStringAsFixed(1)}k',
                    style: TextStyle(
                      color: color,
                      fontSize: tight ? 15 : 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Text(
                    'RPM EST.',
                    style: TextStyle(
                      color: AdventureColors.muted,
                      fontSize: tight ? 6 : 7,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: tight ? 4 : 7),
            _ZoneBar(active: telemetry.zone, tight: tight),
          ],
        );
      },
    );
  }
}

class _ZoneBar extends StatelessWidget {
  const _ZoneBar({required this.active, required this.tight});

  final TachometerZone active;
  final bool tight;

  @override
  Widget build(BuildContext context) {
    final activeColor = switch (active) {
      TachometerZone.normal => AdventureColors.cyan,
      TachometerZone.high => AdventureColors.orange,
      TachometerZone.red || TachometerZone.limit => AdventureColors.red,
    };
    return Row(
      children: [
        Expanded(
          child: _ZoneSegment(
            color: AdventureColors.cyan,
            active: active == TachometerZone.normal,
          ),
        ),
        const SizedBox(width: 3),
        Expanded(
          child: _ZoneSegment(
            color: AdventureColors.orange,
            active: active == TachometerZone.high,
          ),
        ),
        const SizedBox(width: 3),
        Expanded(
          child: _ZoneSegment(
            color: AdventureColors.red,
            active:
                active == TachometerZone.red || active == TachometerZone.limit,
          ),
        ),
        SizedBox(width: tight ? 5 : 7),
        Text(
          active.label,
          style: TextStyle(
            color: activeColor,
            fontSize: tight ? 7 : 8,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.6,
          ),
        ),
      ],
    );
  }
}

class _ZoneSegment extends StatelessWidget {
  const _ZoneSegment({required this.color, required this.active});

  final Color color;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 3,
      decoration: BoxDecoration(
        color: color.withValues(alpha: active ? 1 : 0.20),
        borderRadius: BorderRadius.circular(2),
        boxShadow: active
            ? [BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 5)]
            : null,
      ),
    );
  }
}
