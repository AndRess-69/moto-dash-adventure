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

/// Tacómetro TFT inspirado en el diseño HTML de referencia.
///
/// Dibuja un arco de 270° con segmentos, aguja corta, escala 0..12 (x1000),
/// velocidad central grande y la barra de zonas de velocidad en la parte baja.
class TftTachometer extends StatelessWidget {
  const TftTachometer({
    super.key,
    required this.rpm,
    required this.speedKmh,
    required this.zone,
    this.showGear = false,
    this.gearLabel = '--',
    this.gearHasSignal = false,
    this.gpsValid = true,
  });

  final double rpm;
  final double speedKmh;
  final TachometerZone zone;
  final bool showGear;
  final String gearLabel;
  final bool gearHasSignal;
  final bool gpsValid;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = constraints.maxHeight;
        if (side <= 0 || constraints.maxWidth <= 0) return const SizedBox.shrink();

        return Semantics(
          label: 'Tacómetro: ${gpsValid ? _formatRpm(rpm) : 'sin dato'} RPM, ${gpsValid ? speedKmh.round() : 'sin dato'} km/h, ${gpsValid ? 'zona ${_zoneName(zone)}' : 'GPS sin señal'}${showGear ? ', marcha estimada ${gearHasSignal ? gearLabel : 'sin GPS'}' : ''}',
          child: Center(
            child: SizedBox(
              width: constraints.maxWidth,
              height: side,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _TftTachometerPainter(rpm: rpm, zone: zone),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: side * 0.365,
                    child: _CenterReadout(
                      side: side,
                      speedKmh: speedKmh,
                      rpm: rpm,
                      zone: zone,
                      showGear: showGear,
                      gearLabel: gearLabel,
                      gearHasSignal: gearHasSignal,
                      gpsValid: gpsValid,
                    ),
                  ),
                  if (gpsValid)
                    Positioned(left: 0, right: 0, top: side * 0.875, child: _SpeedZoneBar(side: side, speedKmh: speedKmh)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CenterReadout extends StatelessWidget {
  const _CenterReadout({
    required this.side,
    required this.speedKmh,
    required this.rpm,
    required this.zone,
    required this.showGear,
    required this.gearLabel,
    required this.gearHasSignal,
    required this.gpsValid,
  });

  final double side;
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
    final speedSize = (side * 0.304).clamp(38.0, 170.0);
    final chipSize = (side * 0.032).clamp(7.0, 18.0);
    final unitSize = (side * 0.043).clamp(8.0, 24.0);
    final rpmSize = (side * 0.061).clamp(11.0, 34.0);
    final rpmUnitSize = (side * 0.036).clamp(7.0, 20.0);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (gpsValid)
          Container(
            padding: EdgeInsets.symmetric(horizontal: side * 0.028, vertical: side * 0.007),
            decoration: BoxDecoration(color: zoneColor, borderRadius: BorderRadius.circular(999)),
            child: Text('ZONA ${_zoneName(zone)}', style: TextStyle(color: chipTextColor, fontFamily: 'BarlowCondensed', fontSize: chipSize, fontWeight: FontWeight.w600, letterSpacing: side * 0.0025)),
          )
        else
          Text('SIN GPS', style: TextStyle(color: AdventureColors.orange, fontFamily: 'BarlowCondensed', fontSize: chipSize, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
        SizedBox(height: side * 0.010),
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  gpsValid ? speedKmh.round().toString() : '—',
                  style: TextStyle(
                    color: AdventureColors.white,
                    fontFamily: 'BarlowCondensed',
                    fontSize: speedSize,
                    height: 0.86,
                    fontStyle: FontStyle.italic,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -speedSize * 0.012,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                SizedBox(height: side * 0.003),
                Text(
                  'KM/H',
                  style: TextStyle(
                    color: AdventureColors.muted,
                    fontFamily: 'BarlowCondensed',
                    fontSize: unitSize,
                    fontWeight: FontWeight.w500,
                    letterSpacing: unitSize * 0.20,
                  ),
                ),
              ],
            ),
            if (showGear) ...[
              SizedBox(width: side * 0.055),
              _GearReadout(side: side, label: gearLabel, hasSignal: gearHasSignal),
            ],
          ],
        ),
        SizedBox(height: side * 0.026),
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              gpsValid ? _formatRpm(rpm) : '—',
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
                fontWeight: FontWeight.w500,
                letterSpacing: rpmUnitSize * 0.16,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _GearReadout extends StatelessWidget {
  const _GearReadout({
    required this.side,
    required this.label,
    required this.hasSignal,
  });

  final double side;
  final String label;
  final bool hasSignal;

  @override
  Widget build(BuildContext context) {
    final labelSize = (side * 0.027).clamp(6.0, 15.0);
    final valueSize = (side * 0.095).clamp(16.0, 40.0);
    final color = hasSignal ? AdventureColors.cyan : AdventureColors.muted;
    return CustomPaint(
      painter: _DashedGearBorder(color: hasSignal ? AdventureColors.orange : AdventureColors.muted),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: side * .018, vertical: side * .006),
        child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Text(hasSignal ? '~' : '—', style: TextStyle(color: color, fontFamily: 'BarlowCondensed', fontSize: valueSize, fontWeight: FontWeight.w800)),
          SizedBox(width: side * .008),
          Text(hasSignal ? label : 'SIN GPS', style: TextStyle(color: color, fontFamily: 'BarlowCondensed', fontSize: hasSignal ? valueSize : labelSize, fontWeight: FontWeight.w800)),
          SizedBox(width: side * .012),
          Text('EST', style: TextStyle(color: AdventureColors.orange, fontFamily: 'BarlowCondensed', fontSize: labelSize, fontWeight: FontWeight.w800, letterSpacing: .7)),
        ]),
      ),
    );
  }
}

class _DashedGearBorder extends CustomPainter {
  const _DashedGearBorder({required this.color});
  final Color color;
  @override void paint(Canvas canvas, Size size) {
    final rect = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(7));
    final path = Path()..addRRect(rect);
    final paint = Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 1.2;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = (distance + 4).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance += 7;
      }
    }
  }
  @override bool shouldRepaint(covariant _DashedGearBorder oldDelegate) => oldDelegate.color != color;
}

class _SpeedZoneBar extends StatelessWidget {
  const _SpeedZoneBar({required this.side, required this.speedKmh});

  final double side;
  final double speedKmh;

  @override
  Widget build(BuildContext context) {
    final scale = (side / 560).clamp(0.35, 1.0);
    final barWidth = side * 0.554;
    final labelSize = (15 * scale).clamp(6.5, 15.0);
    final ratio = (speedKmh / TachometerZone.maxVisualKmh).clamp(0.0, 1.0);
    const cruiseRatio = TachometerZone.cruiseKmh / TachometerZone.maxVisualKmh;
    final segmentGap = (2 * scale).clamp(1.0, 2.0);
    final barRadius = Radius.circular(6 * scale);
    final cruiseLabel = barWidth < 195 ? '75' : '75 · CRUCERO';

    return Center(
      child: SizedBox(
        width: barWidth,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 14 * scale,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: (barWidth * ratio - 8 * scale).clamp(
                      0.0,
                      barWidth - 16 * scale,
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
                    left: barWidth * cruiseRatio - 1.5 * scale,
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
                    left: barWidth * cruiseRatio,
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

class _TftTachometerPainter extends CustomPainter {
  _TftTachometerPainter({required this.rpm, required this.zone});

  final double rpm;
  final TachometerZone zone;

  static const _startAngle = math.pi;
  static const _sweepAngle = math.pi;
  static const _maxRpm = TachometerZone.maxVirtualRpm;

  @override
  void paint(Canvas canvas, Size size) {
    final side = math.min(size.width, size.height);
    if (side <= 0) return;
    final radius = math.min(size.width * 0.46, size.height * 0.66);
    final center = Offset(size.width / 2, size.height * 0.68);
    final outerRadius = radius * 0.98;
    final innerRadius = radius * 0.88;
    final ringRadius = (outerRadius + innerRadius) / 2;
    final ringWidth = outerRadius - innerRadius;
    final ratio = (rpm / _maxRpm).clamp(0.0, 1.0);
    final labelSize = (side * 0.061).clamp(10.0, 34.0);

    _paintRing(canvas, center, ringRadius, ringWidth, ratio);
    _paintScale(canvas, center, size, labelSize);
    _paintTopCaption(canvas, side, center.dx);
    _paintNeedle(canvas, center, side, ratio);
  }

  void _paintRing(
    Canvas canvas,
    Offset center,
    double radius,
    double width,
    double ratio,
  ) {
    const segments = 72;
    final segmentSweep = _sweepAngle / segments;
    final gap = segmentSweep * 0.30;
    final rect = Rect.fromCircle(center: center, radius: radius);

    for (var i = 0; i < segments; i++) {
      final startRatio = i / segments;
      final endRatio = (i + 1) / segments;
      final midRatio = (startRatio + endRatio) / 2;
      final lit = midRatio <= ratio;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.butt
        ..color = lit ? _ringColor(midRatio) : AdventureColors.unlit;
      canvas.drawArc(
        rect,
        _startAngle + _sweepAngle * startRatio,
        segmentSweep - gap,
        false,
        paint,
      );
    }
  }

  Color _ringColor(double ratio) {
    if (ratio <= 0.40) {
      return Color.lerp(
        AdventureColors.cyan,
        AdventureColors.amberYellow,
        (ratio / 0.40).clamp(0.0, 1.0),
      )!;
    }
    if (ratio <= 0.70) {
      return Color.lerp(
        AdventureColors.amberYellow,
        AdventureColors.orangeHot,
        ((ratio - 0.40) / 0.30).clamp(0.0, 1.0),
      )!;
    }
    return Color.lerp(
      AdventureColors.orangeHot,
      AdventureColors.red,
      ((ratio - 0.70) / 0.30).clamp(0.0, 1.0),
    )!;
  }

  void _paintScale(
    Canvas canvas,
    Offset center,
    Size size,
    double labelSize,
  ) {
    final side = math.min(size.width, size.height);
    final tickPaint = Paint()
      ..color = AdventureColors.white
      ..strokeWidth = (side * 0.007).clamp(1.0, 4.0)
      ..strokeCap = StrokeCap.round;
    final radius = math.min(size.width * .46, size.height * .66);
    final labelRadius = radius * .75;
    final tickInner = radius * .88;
    final tickOuter = radius * .96;

    for (var i = 0; i <= 6; i++) {
      final angle = _startAngle + _sweepAngle * (i / 6);
      final tickStart = Offset(
        center.dx + tickInner * math.cos(angle),
        center.dy + tickInner * math.sin(angle),
      );
      final tickEnd = Offset(
        center.dx + tickOuter * math.cos(angle),
        center.dy + tickOuter * math.sin(angle),
      );
      canvas.drawLine(tickStart, tickEnd, tickPaint);

      _paintText(
        canvas,
        Offset(
          center.dx + labelRadius * math.cos(angle),
          center.dy + labelRadius * math.sin(angle),
        ),
        (i * 2).toString(),
        labelSize,
        AdventureColors.white,
        FontWeight.w700,
        italic: true,
      );
    }
  }

  void _paintTopCaption(Canvas canvas, double side, double centerX) {
    _paintText(
      canvas,
      Offset(centerX, side * 0.10),
      'x1000 r/min',
      (side * 0.027).clamp(7.0, 15.0),
      AdventureColors.soft,
      FontWeight.w600,
      letterSpacing: 2,
    );
  }

  void _paintNeedle(Canvas canvas, Offset center, double side, double ratio) {
    final angle = _startAngle + _sweepAngle * ratio;
    final radius = side * .66;
    final inner = radius * 0.62;
    final outer = radius * 0.92;
    final start = Offset(
      center.dx + inner * math.cos(angle),
      center.dy + inner * math.sin(angle),
    );
    final end = Offset(
      center.dx + outer * math.cos(angle),
      center.dy + outer * math.sin(angle),
    );
    final glow = Paint()
      ..color = AdventureColors.red.withValues(alpha: 0.35)
      ..strokeWidth = (side * 0.012).clamp(2.0, 7.0)
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    final needle = Paint()
      ..color = AdventureColors.red
      ..strokeWidth = (side * 0.0107).clamp(2.0, 6.0)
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
    return oldDelegate.rpm != rpm || oldDelegate.zone != zone;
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
