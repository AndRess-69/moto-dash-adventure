import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/adventure_colors.dart';
import '../../domain/models/tachometer_zone.dart';

Color tftZoneColor(TachometerZone zone) {
  return switch (zone) {
    TachometerZone.normal => AdventureColors.cyan,
    TachometerZone.high => AdventureColors.orange,
    TachometerZone.red || TachometerZone.limit => AdventureColors.red,
  };
}

class TftTachometer extends StatelessWidget {
  const TftTachometer({
    super.key,
    required this.rpm,
    required this.speedKmh,
    required this.zone,
    this.maxRpm = TachometerZone.maxVirtualRpm,
    this.redlineRpm = TachometerZone.defaultRedlineRpm,
    this.showGear = false,
    this.gearLabel = '--',
    this.gearHasSignal = false,
    this.gpsValid = true,
  });

  final double rpm;
  final double speedKmh;
  final TachometerZone zone;
  final double maxRpm;
  final double redlineRpm;
  final bool showGear;
  final String gearLabel;
  final bool gearHasSignal;
  final bool gpsValid;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth <= 0 || constraints.maxHeight <= 0) {
          return const SizedBox.shrink();
        }
        final size = constraints.biggest;
        final geometry = _TachometerGeometry.from(size);

        return Semantics(
          label:
              'Tacómetro: ${gpsValid ? _formatRpm(rpm) : 'sin dato'} RPM, '
              '${gpsValid ? speedKmh.round() : 'sin dato'} km/h, '
              '${gpsValid ? 'zona ${_zoneName(zone)}' : 'GPS sin señal'}'
              '${showGear ? ', marcha estimada ${gearHasSignal ? gearLabel : 'sin GPS'}' : ''}',
          child: Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _TftTachometerPainter(
                    geometry: geometry,
                    rpm: rpm,
                    zone: zone,
                    maxRpm: maxRpm,
                    redlineRpm: redlineRpm,
                  ),
                ),
              ),
              Positioned(
                left: size.width * 0.04,
                right: size.width * 0.04,
                top: size.height * 0.26,
                bottom: size.height * 0.16,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.center,
                  child: _CenterReadout(
                    size: size,
                    speedKmh: speedKmh,
                    rpm: rpm,
                    zone: zone,
                    showGear: showGear,
                    gearLabel: gearLabel,
                    gearHasSignal: gearHasSignal,
                    gpsValid: gpsValid,
                  ),
                ),
              ),
              if (gpsValid)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: _SpeedZoneBar(
                    width: geometry.barWidth,
                    scale: geometry.barScale,
                    speedKmh: speedKmh,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _CenterReadout extends StatelessWidget {
  const _CenterReadout({
    required this.size,
    required this.speedKmh,
    required this.rpm,
    required this.zone,
    required this.showGear,
    required this.gearLabel,
    required this.gearHasSignal,
    required this.gpsValid,
  });

  final Size size;
  final double speedKmh;
  final double rpm;
  final TachometerZone zone;
  final bool showGear;
  final String gearLabel;
  final bool gearHasSignal;
  final bool gpsValid;

  @override
  Widget build(BuildContext context) {
    final zoneColor = tftZoneColor(zone);
    final chipTextColor = _zoneChipTextColor(zone);
    final side = math.min(size.width, size.height);
    final speedSize = math
        .min(size.height * 0.40, size.width * 0.34)
        .clamp(36.0, 190.0);
    final unitSize = (speedSize * 0.15).clamp(8.0, 28.0);
    final chipSize = (side * 0.033).clamp(7.0, 14.0);
    final rpmSize = (speedSize * 0.24).clamp(10.0, 42.0);
    final rpmUnitSize = (rpmSize * 0.62).clamp(7.0, 20.0);
    final gearSize = (speedSize * 0.52).clamp(26.0, 100.0);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: side * 0.030,
            vertical: side * 0.007,
          ),
          decoration: BoxDecoration(
            color: gpsValid ? zoneColor : AdventureColors.orange,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            gpsValid ? 'ZONA ${_zoneName(zone)}' : 'SIN GPS',
            key: const Key('dash-gps-status'),
            style: TextStyle(
              color: gpsValid ? chipTextColor : const Color(0xFF201500),
              fontFamily: 'BarlowCondensed',
              fontSize: chipSize,
              fontWeight: FontWeight.w700,
              letterSpacing: side * 0.0025,
            ),
          ),
        ),
        SizedBox(height: side * 0.012),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    gpsValid ? speedKmh.round().toString() : '—',
                    key: const Key('dash-speed-value'),
                    style: TextStyle(
                      color: AdventureColors.white,
                      fontFamily: 'BarlowCondensed',
                      fontSize: speedSize,
                      height: 0.84,
                      fontStyle: FontStyle.italic,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -speedSize * 0.012,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      shadows: [
                        Shadow(
                          color: AdventureColors.iceBlue.withValues(
                            alpha: 0.18,
                          ),
                          blurRadius: speedSize * 0.12,
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: side * 0.002),
                  Text(
                    'KM/H',
                    style: TextStyle(
                      color: AdventureColors.iceBlue,
                      fontFamily: 'BarlowCondensed',
                      fontSize: unitSize,
                      height: 1,
                      fontWeight: FontWeight.w600,
                      letterSpacing: unitSize * 0.18,
                    ),
                  ),
                ],
              ),
              if (showGear) ...[
                SizedBox(width: speedSize * 0.14),
                _GearReadout(
                  size: gearSize,
                  label: gearLabel,
                  hasSignal: gearHasSignal && gpsValid,
                ),
              ],
            ],
          ),
        ),
        SizedBox(height: side * 0.018),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                gpsValid ? _formatRpm(rpm) : '—',
                key: const Key('dash-rpm-value'),
                style: TextStyle(
                  color: AdventureColors.white,
                  fontFamily: 'BarlowCondensed',
                  fontSize: rpmSize,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5,
                ),
              ),
              SizedBox(width: side * 0.010),
              Text(
                'RPM EST.',
                style: TextStyle(
                  color: AdventureColors.muted,
                  fontFamily: 'BarlowCondensed',
                  fontSize: rpmUnitSize,
                  fontWeight: FontWeight.w600,
                  letterSpacing: rpmUnitSize * 0.16,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GearReadout extends StatelessWidget {
  const _GearReadout({
    required this.size,
    required this.label,
    required this.hasSignal,
  });

  final double size;
  final String label;
  final bool hasSignal;

  @override
  Widget build(BuildContext context) {
    final labelSize = (size * 0.22).clamp(7.0, 18.0);
    final color = hasSignal ? AdventureColors.cyan : AdventureColors.muted;
    return CustomPaint(
      painter: _DashedGearBorder(
        color: hasSignal ? AdventureColors.orange : AdventureColors.muted,
        strokeWidth: (size * 0.025).clamp(1.0, 2.4),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: size * 0.18,
          vertical: size * 0.10,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              hasSignal ? '~$label' : '—',
              key: const Key('dash-gear-value'),
              style: TextStyle(
                color: color,
                fontFamily: 'BarlowCondensed',
                fontSize: size,
                height: 0.86,
                fontStyle: FontStyle.italic,
                fontWeight: FontWeight.w800,
              ),
            ),
            SizedBox(height: size * 0.055),
            Text(
              hasSignal ? 'EST' : 'SIN GPS',
              style: TextStyle(
                color: hasSignal
                    ? AdventureColors.orange
                    : AdventureColors.muted,
                fontFamily: 'BarlowCondensed',
                fontSize: hasSignal ? labelSize : labelSize * 0.78,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashedGearBorder extends CustomPainter {
  const _DashedGearBorder({required this.color, required this.strokeWidth});

  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = math.min(size.shortestSide * 0.16, 10.0);
    final rect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rect);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = (distance + 5).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance += 8;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedGearBorder oldDelegate) {
    return oldDelegate.color != color || oldDelegate.strokeWidth != strokeWidth;
  }
}

class _SpeedZoneBar extends StatelessWidget {
  const _SpeedZoneBar({
    required this.width,
    required this.scale,
    required this.speedKmh,
  });

  final double width;
  final double scale;
  final double speedKmh;

  @override
  Widget build(BuildContext context) {
    final labelSize = (15 * scale).clamp(6.5, 15.0);
    final ratio = (speedKmh / TachometerZone.maxVisualKmh).clamp(0.0, 1.0);
    const cruiseRatio = TachometerZone.cruiseKmh / TachometerZone.maxVisualKmh;
    final segmentGap = (2 * scale).clamp(1.0, 2.0);
    final barRadius = Radius.circular(6 * scale);
    final cruiseLabel = width < 195 ? '75' : '75 · CRUCERO';

    return Center(
      child: SizedBox(
        width: width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 14 * scale,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: (width * ratio - 8 * scale).clamp(
                      0.0,
                      width - 16 * scale,
                    ),
                    top: 0,
                    child: CustomPaint(
                      size: Size(16 * scale, 12 * scale),
                      painter: _MarkerPainter(),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 12 * scale,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: Row(
                      children: [
                        Expanded(
                          flex: 747,
                          child: Container(
                            decoration: BoxDecoration(
                              color: AdventureColors.cyan,
                              borderRadius: BorderRadius.only(
                                topLeft: barRadius,
                                bottomLeft: barRadius,
                              ),
                            ),
                          ),
                        ),
                        SizedBox(width: segmentGap),
                        const Expanded(
                          flex: 101,
                          child: ColoredBox(color: AdventureColors.orange),
                        ),
                        SizedBox(width: segmentGap),
                        const Expanded(
                          flex: 141,
                          child: ColoredBox(color: AdventureColors.red),
                        ),
                        SizedBox(width: segmentGap),
                        Expanded(
                          flex: 11,
                          child: Container(
                            decoration: BoxDecoration(
                              color: AdventureColors.white,
                              borderRadius: BorderRadius.only(
                                topRight: barRadius,
                                bottomRight: barRadius,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: width * cruiseRatio - 1.5 * scale,
                    top: -5 * scale,
                    bottom: -5 * scale,
                    child: Container(
                      width: (3 * scale).clamp(1.5, 3.0),
                      decoration: BoxDecoration(
                        color: AdventureColors.white,
                        borderRadius: BorderRadius.circular(2 * scale),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 6 * scale),
            SizedBox(
              height: 20 * scale,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: 0,
                    top: 0,
                    child: _BarLabel(text: '0', size: labelSize),
                  ),
                  Positioned(
                    left: width * cruiseRatio,
                    top: 0,
                    child: FractionalTranslation(
                      translation: const Offset(-0.5, 0),
                      child: _BarLabel(
                        text: cruiseLabel,
                        size: labelSize,
                        color: AdventureColors.soft,
                      ),
                    ),
                  ),
                  Positioned(
                    right: 0,
                    top: 0,
                    child: _BarLabel(text: '99', size: labelSize),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BarLabel extends StatelessWidget {
  const _BarLabel({
    required this.text,
    required this.size,
    this.color = AdventureColors.soft,
  });

  final String text;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: 1,
      softWrap: false,
      style: TextStyle(
        color: color,
        fontFamily: 'BarlowCondensed',
        fontSize: size,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.3,
      ),
    );
  }
}

class _MarkerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = AdventureColors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _TachometerGeometry {
  const _TachometerGeometry({
    required this.size,
    required this.center,
    required this.radiusX,
    required this.radiusY,
    required this.barWidth,
    required this.barScale,
  });

  factory _TachometerGeometry.from(Size size) {
    final width = size.width;
    final height = size.height;
    final radiusY = math.min(height * 0.78, width * 0.62);
    final radiusX = math.min(width * 0.47, radiusY * 1.15);
    final centerY = math.min(
      height * 0.88,
      math.max(radiusY + height * 0.04, height * 0.74),
    );

    return _TachometerGeometry(
      size: size,
      center: Offset(width / 2, centerY),
      radiusX: radiusX,
      radiusY: radiusY,
      barWidth: math.min(width * 0.74, math.max(190.0, radiusX * 1.78)),
      barScale: (height / 430).clamp(0.55, 1.0),
    );
  }

  final Size size;
  final Offset center;
  final double radiusX;
  final double radiusY;
  final double barWidth;
  final double barScale;
}

class _TftTachometerPainter extends CustomPainter {
  _TftTachometerPainter({
    required this.geometry,
    required this.rpm,
    required this.zone,
    required this.maxRpm,
    required this.redlineRpm,
  });

  final _TachometerGeometry geometry;
  final double rpm;
  final TachometerZone zone;
  final double maxRpm;
  final double redlineRpm;

  static const _startAngle = math.pi;
  static const _sweepAngle = math.pi;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = math.min(geometry.radiusX, geometry.radiusY);
    if (radius <= 0 || maxRpm <= 0) return;
    final ratio = (rpm / maxRpm).clamp(0.0, 1.0);
    final labelSize = (radius * 0.105).clamp(9.0, 25.0);
    final redlineRatio = (redlineRpm / maxRpm).clamp(0.0, 1.0);

    _paintRing(canvas, ratio, redlineRatio);
    _paintScale(canvas, labelSize);
    _paintTopCaption(canvas);
    _paintNeedle(canvas, ratio);
  }

  void _paintRing(Canvas canvas, double ratio, double redlineRatio) {
    const segments = 64;
    final segmentSweep = _sweepAngle / segments;
    final gap = segmentSweep * 0.30;
    final rect = Rect.fromCenter(
      center: geometry.center,
      width: geometry.radiusX * 1.88,
      height: geometry.radiusY * 1.88,
    );
    final strokeWidth = (math.min(geometry.radiusX, geometry.radiusY) * 0.082)
        .clamp(2.0, 26.0);

    for (var i = 0; i < segments; i++) {
      final startRatio = i / segments;
      final endRatio = (i + 1) / segments;
      final midRatio = (startRatio + endRatio) / 2;
      final lit = midRatio <= ratio;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.butt
        ..color = lit
            ? _ringColor(midRatio, redlineRatio)
            : const Color(0xFF1A2026);
      canvas.drawArc(
        rect,
        _startAngle + _sweepAngle * startRatio,
        segmentSweep - gap,
        false,
        paint,
      );
    }
  }

  Color _ringColor(double ratio, double redlineRatio) {
    final warmStart = redlineRatio * 0.70;
    final hotStart = redlineRatio;
    if (ratio <= warmStart) {
      return Color.lerp(
        AdventureColors.cyan,
        AdventureColors.amberYellow,
        (ratio / warmStart).clamp(0.0, 1.0),
      )!;
    }
    if (ratio <= hotStart) {
      return Color.lerp(
        AdventureColors.amberYellow,
        AdventureColors.orangeHot,
        ((ratio - warmStart) / (hotStart - warmStart)).clamp(0.0, 1.0),
      )!;
    }
    return Color.lerp(
      AdventureColors.orangeHot,
      AdventureColors.red,
      ((ratio - hotStart) / (1 - hotStart)).clamp(0.0, 1.0),
    )!;
  }

  void _paintScale(Canvas canvas, double labelSize) {
    final center = geometry.center;
    final radiusX = geometry.radiusX;
    final radiusY = geometry.radiusY;
    final tickPaint = Paint()..strokeCap = StrokeCap.round;
    final divisions = (maxRpm / 1000).round().clamp(4, 20);

    for (var i = 0; i <= divisions; i++) {
      final angle = _startAngle + _sweepAngle * (i / divisions);
      final major = i.isEven;
      final outer = major ? 0.985 : 0.955;
      final inner = major ? 0.915 : 0.935;
      final cos = math.cos(angle);
      final sin = math.sin(angle);
      tickPaint
        ..color = major
            ? AdventureColors.white.withValues(alpha: 0.88)
            : AdventureColors.muted.withValues(alpha: 0.55)
        ..strokeWidth = major
            ? (radiusX * 0.010).clamp(1.2, 4.0)
            : (radiusX * 0.006).clamp(0.8, 2.2);
      canvas.drawLine(
        Offset(
          center.dx + radiusX * inner * cos,
          center.dy + radiusY * inner * sin,
        ),
        Offset(
          center.dx + radiusX * outer * cos,
          center.dy + radiusY * outer * sin,
        ),
        tickPaint,
      );

      if (major) {
        _paintText(
          canvas,
          Offset(
            center.dx + radiusX * 0.815 * cos,
            center.dy + radiusY * 0.795 * sin,
          ),
          i.toString(),
          labelSize,
          AdventureColors.white,
          FontWeight.w700,
          italic: true,
        );
      }
    }
  }

  void _paintTopCaption(Canvas canvas) {
    _paintText(
      canvas,
      Offset(geometry.center.dx, geometry.size.height * 0.025),
      'x1000 rpm · EST.',
      (geometry.size.height * 0.030).clamp(7.0, 14.0),
      AdventureColors.soft,
      FontWeight.w600,
      letterSpacing: 1.6,
    );
  }

  void _paintNeedle(Canvas canvas, double ratio) {
    final angle = _startAngle + _sweepAngle * ratio;
    final center = geometry.center;
    final cos = math.cos(angle);
    final sin = math.sin(angle);
    final inner = 0.82;
    final outer = 0.965;
    final start = Offset(
      center.dx + geometry.radiusX * inner * cos,
      center.dy + geometry.radiusY * inner * sin,
    );
    final end = Offset(
      center.dx + geometry.radiusX * outer * cos,
      center.dy + geometry.radiusY * outer * sin,
    );
    final strokeWidth = (math.min(geometry.radiusX, geometry.radiusY) * 0.012)
        .clamp(2.0, 7.0);
    final glow = Paint()
      ..color = AdventureColors.red.withValues(alpha: 0.36)
      ..strokeWidth = strokeWidth * 1.8
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    final needle = Paint()
      ..color = AdventureColors.red
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(start, end, glow);
    canvas.drawLine(start, end, needle);
  }

  void _paintText(
    Canvas canvas,
    Offset center,
    String text,
    double fontSize,
    Color color,
    FontWeight weight, {
    bool italic = false,
    double letterSpacing = 0,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontFamily: 'BarlowCondensed',
          fontSize: fontSize,
          fontWeight: weight,
          fontStyle: italic ? FontStyle.italic : FontStyle.normal,
          letterSpacing: letterSpacing,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      center - Offset(painter.width / 2, painter.height / 2),
    );
  }

  @override
  bool shouldRepaint(_TftTachometerPainter oldDelegate) {
    return oldDelegate.rpm != rpm ||
        oldDelegate.zone != zone ||
        oldDelegate.maxRpm != maxRpm ||
        oldDelegate.redlineRpm != redlineRpm ||
        oldDelegate.geometry.size != geometry.size;
  }
}

Color _zoneChipTextColor(TachometerZone zone) {
  return switch (zone) {
    TachometerZone.normal => const Color(0xFF04200E),
    TachometerZone.high => const Color(0xFF201500),
    TachometerZone.red || TachometerZone.limit => AdventureColors.white,
  };
}

String _zoneName(TachometerZone zone) {
  return switch (zone) {
    TachometerZone.normal => 'NORMAL',
    TachometerZone.high => 'ALTA',
    TachometerZone.red => 'CRÍTICA',
    TachometerZone.limit => 'LÍMITE',
  };
}

String _formatRpm(double rpm) {
  final rounded = rpm.round();
  final digits = rounded.toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    final remaining = digits.length - i;
    buffer.write(digits[i]);
    if (remaining > 1 && remaining % 3 == 1) {
      buffer.write('.');
    }
  }
  return buffer.toString();
}
