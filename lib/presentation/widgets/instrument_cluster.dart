import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/adventure_colors.dart';
import '../../domain/models/gear_estimate.dart';
import '../../domain/models/motorcycle_profile.dart';
import '../../domain/models/navigation_guide.dart';
import '../../domain/models/ride_telemetry.dart';
import '../../domain/models/tachometer_zone.dart';
import '../providers/dashboard_providers.dart';
import '../providers/media_player_provider.dart';
import '../providers/settings_providers.dart';
import 'tft_tachometer.dart';

class InstrumentCluster extends ConsumerWidget {
  const InstrumentCluster({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final telemetry = ref.watch(rideTelemetryProvider);
    final gpsValid = ref.watch(gpsConnectedProvider);

    final gear = ref.watch(gearEstimateProvider);
    final profile = ref.watch(activeMotorcycleProfileProvider);
    final showGear = ref.watch(
      appSettingsProvider.select((settings) => settings.showGearEstimate),
    );
    final noSignal = _ClusterFrame(
      telemetry: null,
      dial: TftTachometer(
        rpm: 0,
        speedKmh: 0,
        zone: TachometerZone.normal,
        maxRpm: profile.tachometerMaxRpm,
        redlineRpm: profile.redlineRpm,
        showGear: showGear,
        gearLabel: '--',
        gearHasSignal: false,
        gpsValid: false,
      ),
    );
    if (!gpsValid) return noSignal;
    return telemetry.when(
      data: (data) {
        return _LiveTachometer(
          telemetry: data,
          gear: gear,
          showGear: showGear,
          profile: profile,
        );
      },
      loading: () => noSignal,
      error: (error, _) => noSignal,
    );
  }
}

class _LiveTachometer extends StatefulWidget {
  const _LiveTachometer({
    required this.telemetry,
    required this.gear,
    required this.showGear,
    required this.profile,
  });

  final RideTelemetry telemetry;
  final GearEstimate gear;
  final bool showGear;
  final MotorcycleProfile profile;

  @override
  State<_LiveTachometer> createState() => _LiveTachometerState();
}

class _LiveTachometerState extends State<_LiveTachometer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late double _fromSpeed;
  late double _toSpeed;

  @override
  void initState() {
    super.initState();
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
    final nextSpeed = widget.telemetry.speed.kmh;
    if (nextSpeed != _toSpeed) {
      final t = Curves.easeOutCubic.transform(_controller.value);
      _fromSpeed = _lerp(_fromSpeed, _toSpeed, t);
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
    return _ClusterFrame(
      telemetry: widget.telemetry,
      dial: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.isAnimating
              ? Curves.easeOutCubic.transform(_controller.value)
              : 1.0;
          final speed = _lerp(_fromSpeed, _toSpeed, t);
          final rpm = TachometerZone.virtualRpmForSpeed(
            speed,
            maxRpm: widget.profile.tachometerMaxRpm,
          );
          final zone = TachometerZone.forRpm(
            rpm,
            maxRpm: widget.profile.tachometerMaxRpm,
            redlineRpm: widget.profile.redlineRpm,
          );
          return TftTachometer(
            rpm: rpm,
            speedKmh: speed,
            zone: zone,
            maxRpm: widget.profile.tachometerMaxRpm,
            redlineRpm: widget.profile.redlineRpm,
            showGear: widget.showGear,
            gearLabel: widget.gear.label,
            gearHasSignal: widget.gear.hasSignal,
          );
        },
      ),
    );
  }
}

class _ClusterFrame extends ConsumerWidget {
  const _ClusterFrame({required this.dial, required this.telemetry});

  final Widget dial;
  final RideTelemetry? telemetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final routeState = ref.watch(activeRouteProvider);
    final guide = ref.watch(navigationGuideProvider);
    final gpsValid = ref.watch(gpsConnectedProvider);
    final player = ref.watch(mediaPlayerProvider);
    final mediaController = ref.read(mediaPlayerProvider.notifier);
    final destinationLabel = routeState.route?.destinationLabel ?? '';

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        if (!width.isFinite || !height.isFinite || width <= 0 || height <= 0) {
          return dial;
        }

        if (width >= 700 && height >= 240) {
          final railWidth = (width * 0.28).clamp(210.0, 340.0).toDouble();
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: dial),
              const SizedBox(width: 8),
              SizedBox(
                width: railWidth,
                child: _DashRail(
                  hasRoute: routeState.route != null,
                  destinationLabel: destinationLabel,
                  guide: guide,
                  gpsValid: gpsValid,
                  player: player,
                  controller: mediaController,
                  telemetry: telemetry,
                ),
              ),
            ],
          );
        }

        if (telemetry != null && height >= 300) {
          final stripHeight = (height * 0.115).clamp(38.0, 52.0).toDouble();
          return Column(
            children: [
              Expanded(child: dial),
              const SizedBox(height: 4),
              SizedBox(
                height: stripHeight,
                child: _DashStatsStrip(telemetry: telemetry!),
              ),
            ],
          );
        }

        return dial;
      },
    );
  }
}

class _DashRail extends StatelessWidget {
  const _DashRail({
    required this.hasRoute,
    required this.destinationLabel,
    required this.guide,
    required this.gpsValid,
    required this.player,
    required this.controller,
    required this.telemetry,
  });

  final bool hasRoute;
  final String destinationLabel;
  final NavigationGuide guide;
  final bool gpsValid;
  final MediaPlayerState player;
  final MediaPlayerController controller;
  final RideTelemetry? telemetry;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 300;
        final showMusic = player.connected && player.playing;
        final showStats =
            telemetry != null && (!compact || (!hasRoute && !showMusic));
        final children = <Widget>[];

        void add(Widget child) {
          if (children.isNotEmpty) {
            children.add(const SizedBox(height: 6));
          }
          children.add(child);
        }

        if (hasRoute) {
          add(
            Expanded(
              flex: compact ? 3 : 4,
              child: _RouteRailCard(
                guide: guide,
                gpsValid: gpsValid,
                destinationLabel: destinationLabel,
              ),
            ),
          );
        }
        if (showMusic) {
          add(
            Expanded(
              flex: 2,
              child: _MusicRailCard(player: player, controller: controller),
            ),
          );
        }
        if (showStats) {
          add(
            Expanded(
              flex: compact ? 1 : 3,
              child: _StatsRailCard(telemetry: telemetry!),
            ),
          );
        }

        if (children.isEmpty) return const SizedBox.shrink();
        return Column(children: children);
      },
    );
  }
}

class _RouteRailCard extends StatelessWidget {
  const _RouteRailCard({
    required this.guide,
    required this.gpsValid,
    required this.destinationLabel,
  });

  final NavigationGuide guide;
  final bool gpsValid;
  final String destinationLabel;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final tiny = constraints.maxHeight < 96;
        final color = gpsValid
            ? AdventureColors.iceBlue
            : AdventureColors.orange;
        return _RailSurface(
          accent: color,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              Row(
                children: [
                  Icon(
                    _maneuverIcon(guide.maneuver),
                    size: tiny ? 15 : 19,
                    color: color,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      gpsValid ? 'NAVEGACIÓN' : 'RUTA ACTIVA',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: color,
                        fontFamily: 'BarlowCondensed',
                        fontSize: tiny ? 8 : 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  gpsValid
                      ? _formatMeters(guide.distanceToManeuverM)
                      : 'SIN GPS',
                  maxLines: 1,
                  style: TextStyle(
                    color: color,
                    fontFamily: 'BarlowCondensed',
                    fontSize: tiny ? 21 : 30,
                    height: 0.95,
                    fontStyle: FontStyle.italic,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                gpsValid ? guide.instruction : 'Sin posición GPS reciente',
                maxLines: tiny ? 1 : 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AdventureColors.white,
                  fontFamily: 'Barlow',
                  fontSize: tiny ? 9 : 11,
                  height: 1.1,
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (!tiny)
                Text(
                  'RESTAN ${_formatKm(guide.remainingKm)} · $destinationLabel',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AdventureColors.muted,
                    fontFamily: 'Barlow',
                    fontSize: 8,
                    letterSpacing: 0.3,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _MusicRailCard extends StatelessWidget {
  const _MusicRailCard({required this.player, required this.controller});

  final MediaPlayerState player;
  final MediaPlayerController controller;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 118;
        return _RailSurface(
          accent: AdventureColors.cyan,
          child: Row(
            children: [
              Container(
                width: compact ? 32 : 40,
                height: compact ? 32 : 40,
                decoration: BoxDecoration(
                  color: AdventureColors.graphite,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AdventureColors.cyan.withValues(alpha: 0.25),
                  ),
                ),
                child: Icon(
                  Icons.music_note,
                  size: compact ? 18 : 23,
                  color: AdventureColors.cyan,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.graphic_eq,
                          size: 10,
                          color: AdventureColors.cyan,
                        ),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Text(
                            player.sourceApp?.toUpperCase() ?? 'REPRODUCIENDO',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AdventureColors.cyan,
                              fontFamily: 'BarlowCondensed',
                              fontSize: 8,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      player.track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AdventureColors.white,
                        fontFamily: 'BarlowCondensed',
                        fontSize: compact ? 11 : 14,
                        height: 1,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      player.track.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AdventureColors.soft,
                        fontFamily: 'Barlow',
                        fontSize: compact ? 8 : 9,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => unawaited(controller.togglePlay()),
                tooltip: 'Pausar',
                padding: EdgeInsets.zero,
                constraints: BoxConstraints.tightFor(
                  width: compact ? 30 : 36,
                  height: compact ? 30 : 36,
                ),
                icon: Icon(
                  Icons.pause,
                  size: compact ? 18 : 22,
                  color: AdventureColors.iceBlue,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _StatsRailCard extends StatelessWidget {
  const _StatsRailCard({required this.telemetry});

  final RideTelemetry telemetry;

  @override
  Widget build(BuildContext context) {
    return _RailSurface(
      accent: AdventureColors.iceBlue,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          Row(
            children: [
              Expanded(
                child: _RailStat(
                  label: 'DISTANCIA',
                  value: telemetry.distanceKm.toStringAsFixed(2),
                  unit: 'km',
                ),
              ),
              Expanded(
                child: _RailStat(
                  label: 'PROMEDIO',
                  value: telemetry.averageKmh.toStringAsFixed(0),
                  unit: 'km/h',
                ),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: _RailStat(
                  label: 'MÁXIMA',
                  value: telemetry.maxKmh.toStringAsFixed(0),
                  unit: 'km/h',
                  color: AdventureColors.orange,
                ),
              ),
              Expanded(
                child: _RailStat(
                  label: 'TIEMPO',
                  value: _formatDuration(telemetry.elapsed),
                  unit: 'hh:mm:ss',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DashStatsStrip extends StatelessWidget {
  const _DashStatsStrip({required this.telemetry});

  final RideTelemetry telemetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AdventureColors.graphiteLight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AdventureColors.cyan.withValues(alpha: 0.14)),
      ),
      child: Row(
        children: [
          Expanded(
            child: _StripStat(
              label: 'DISTANCIA',
              value: telemetry.distanceKm.toStringAsFixed(2),
              unit: 'km',
            ),
          ),
          const _StripDivider(),
          Expanded(
            child: _StripStat(
              label: 'PROMEDIO',
              value: telemetry.averageKmh.toStringAsFixed(0),
              unit: 'km/h',
            ),
          ),
          const _StripDivider(),
          Expanded(
            child: _StripStat(
              label: 'MÁXIMA',
              value: telemetry.maxKmh.toStringAsFixed(0),
              unit: 'km/h',
              color: AdventureColors.orange,
            ),
          ),
          const _StripDivider(),
          Expanded(
            child: _StripStat(
              label: 'TIEMPO',
              value: _formatDuration(telemetry.elapsed),
              unit: 'hh:mm:ss',
            ),
          ),
        ],
      ),
    );
  }
}

class _RailSurface extends StatelessWidget {
  const _RailSurface({required this.child, required this.accent});

  final Widget child;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AdventureColors.graphiteLight,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.18)),
      ),
      child: child,
    );
  }
}

class _RailStat extends StatelessWidget {
  const _RailStat({
    required this.label,
    required this.value,
    required this.unit,
    this.color = AdventureColors.white,
  });

  final String label;
  final String value;
  final String unit;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: AdventureColors.muted,
            fontSize: 7,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                maxLines: 1,
                style: TextStyle(
                  color: color,
                  fontFamily: 'BarlowCondensed',
                  fontSize: 16,
                  height: 0.9,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 3),
              Text(
                unit,
                maxLines: 1,
                style: const TextStyle(
                  color: AdventureColors.muted,
                  fontSize: 7,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StripStat extends StatelessWidget {
  const _StripStat({
    required this.label,
    required this.value,
    required this.unit,
    this.color = AdventureColors.white,
  });

  final String label;
  final String value;
  final String unit;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: AdventureColors.muted,
            fontSize: 7,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 1),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                maxLines: 1,
                style: TextStyle(
                  color: color,
                  fontFamily: 'BarlowCondensed',
                  fontSize: 15,
                  height: 0.9,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 3),
              Text(
                unit,
                maxLines: 1,
                style: const TextStyle(
                  color: AdventureColors.muted,
                  fontSize: 7,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StripDivider extends StatelessWidget {
  const _StripDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 24,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      color: AdventureColors.graphiteSoft,
    );
  }
}

IconData _maneuverIcon(ManeuverType maneuver) {
  return switch (maneuver) {
    ManeuverType.left => Icons.turn_left,
    ManeuverType.right => Icons.turn_right,
    ManeuverType.straight => Icons.straight,
    ManeuverType.roundabout => Icons.roundabout_left,
    ManeuverType.uTurn => Icons.u_turn_left,
    ManeuverType.depart => Icons.navigation,
    ManeuverType.arrive => Icons.flag,
  };
}

String _formatMeters(double meters) {
  if (meters < 1000) return '${meters.round()} m';
  return '${(meters / 1000).toStringAsFixed(1)} km';
}

String _formatKm(double km) => '${km.toStringAsFixed(1)} km';

String _formatDuration(Duration duration) {
  final hours = duration.inHours.toString().padLeft(2, '0');
  final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$hours:$minutes:$seconds';
}

/// Lectura compacta de velocidad y RPM para la pantalla MAPA.
class CompactTelemetryReadout extends ConsumerWidget {
  const CompactTelemetryReadout({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final telemetry = ref.watch(rideTelemetryProvider).asData?.value;
    final profile = ref.watch(activeMotorcycleProfileProvider);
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

    final displayRpm = TachometerZone.virtualRpmForSpeed(
      telemetry.speed.kmh,
      maxRpm: profile.tachometerMaxRpm,
    );
    final zone = TachometerZone.forRpm(
      displayRpm,
      maxRpm: profile.tachometerMaxRpm,
      redlineRpm: profile.redlineRpm,
    );
    final color = tftZoneColor(zone);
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
                    '${(displayRpm / 1000).toStringAsFixed(1)}k',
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
            _ZoneBar(active: zone, tight: tight),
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
