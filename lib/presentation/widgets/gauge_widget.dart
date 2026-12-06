import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/adventure_colors.dart';

class GaugeZone {
  const GaugeZone({
    required this.start,
    required this.end,
    required this.color,
  });

  final double start;
  final double end;
  final Color color;
}

class GaugeWidget extends StatelessWidget {
  const GaugeWidget({
    super.key,
    required this.value,
    required this.max,
    required this.label,
    required this.unit,
    this.min = 0,
    this.arcColor = AdventureColors.cyan,
    this.zones = const [],
    this.redlineValue,
    this.majorTickCount = 6,
    this.minorTicksPerMajor = 4,
    this.tickLabelDivisor = 1,
    this.showNeedle = true,
  });

  final double value;
  final double max;
  final double min;
  final String label;
  final String unit;
  final Color arcColor;
  final List<GaugeZone> zones;
  final double? redlineValue;
  final int majorTickCount;
  final int minorTicksPerMajor;
  final double tickLabelDivisor;
  final bool showNeedle;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: CustomPaint(
        painter: _GaugePainter(
          value: value,
          min: min,
          max: max,
          label: label,
          unit: unit,
          arcColor: arcColor,
          zones: zones,
          redlineValue: redlineValue,
          majorTickCount: majorTickCount,
          minorTicksPerMajor: minorTicksPerMajor,
          tickLabelDivisor: tickLabelDivisor,
          showNeedle: showNeedle,
        ),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter({
    required this.value,
    required this.min,
    required this.max,
    required this.label,
    required this.unit,
    required this.arcColor,
    required this.zones,
    required this.redlineValue,
    required this.majorTickCount,
    required this.minorTicksPerMajor,
    required this.tickLabelDivisor,
    required this.showNeedle,
  });

  final double value;
  final double min;
  final double max;
  final String label;
  final String unit;
  final Color arcColor;
  final List<GaugeZone> zones;
  final double? redlineValue;
  final int majorTickCount;
  final int minorTicksPerMajor;
  final double tickLabelDivisor;
  final bool showNeedle;

  static const _startAngle = math.pi * 0.75;
  static const _sweepAngle = math.pi * 1.5;
  static const _arcRadius = 0.90;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final arcRect = Rect.fromCircle(
      center: center,
      radius: radius * _arcRadius,
    );
    final range = max - min;
    final ratio = range <= 0 ? 0.0 : ((value - min) / range).clamp(0.0, 1.0);

    _paintBackdrop(canvas, center, radius);

    final arcWidth = radius * 0.065;

    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = arcWidth
      ..strokeCap = StrokeCap.round
      ..color = AdventureColors.graphite;
    canvas.drawArc(arcRect, _startAngle, _sweepAngle, false, track);

    for (final zone in zones) {
      final startRatio = range <= 0
          ? 0.0
          : ((zone.start - min) / range).clamp(0.0, 1.0);
      final endRatio = range <= 0
          ? 0.0
          : ((zone.end - min) / range).clamp(0.0, 1.0);
      final zonePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = arcWidth
        ..strokeCap = StrokeCap.butt
        ..color = zone.color.withValues(alpha: 0.55);
      canvas.drawArc(
        arcRect,
        _startAngle + _sweepAngle * startRatio,
        _sweepAngle * (endRatio - startRatio),
        false,
        zonePaint,
      );
    }

    final valuePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = arcWidth
      ..strokeCap = StrokeCap.round
      ..color = arcColor;
    canvas.drawArc(
      arcRect,
      _startAngle,
      _sweepAngle * ratio,
      false,
      valuePaint,
    );

    _paintTicks(canvas, center, radius);
    _paintRedline(canvas, center, radius, range);

    if (showNeedle) {
      _paintNeedle(canvas, center, radius, ratio);
    }

    _paintText(
      canvas,
      center + Offset(0, radius * 0.27),
      value.toStringAsFixed(0),
      radius * 0.23,
      AdventureColors.white,
      FontWeight.w700,
    );
    _paintText(
      canvas,
      center + Offset(0, radius * 0.44),
      unit,
      radius * 0.07,
      AdventureColors.iceBlue,
      FontWeight.w500,
    );
    _paintText(
      canvas,
      center + Offset(0, -radius * 0.27),
      label,
      radius * 0.06,
      AdventureColors.muted,
      FontWeight.w600,
    );
  }

  void _paintBackdrop(Canvas canvas, Offset center, double radius) {
    final shader = RadialGradient(
      colors: [
        AdventureColors.graphiteLight.withValues(alpha: 0.9),
        AdventureColors.graphite,
      ],
      stops: const [0.0, 1.0],
    ).createShader(Rect.fromCircle(center: center, radius: radius * 0.9));
    canvas.drawCircle(center, radius * 0.88, Paint()..shader = shader);
  }

  void _paintTicks(Canvas canvas, Offset center, double radius) {
    final majorPaint = Paint()
      ..color = AdventureColors.iceBlue.withValues(alpha: 0.7)
      ..strokeWidth = radius * 0.008
      ..strokeCap = StrokeCap.round;
    final minorPaint = Paint()
      ..color = AdventureColors.muted.withValues(alpha: 0.35)
      ..strokeWidth = radius * 0.004;

    final totalMinor = majorTickCount * minorTicksPerMajor;
    for (var i = 0; i <= totalMinor; i++) {
      final isMajor = i % minorTicksPerMajor == 0;
      final angle = _startAngle + _sweepAngle * (i / totalMinor);
      final direction = Offset(math.cos(angle), math.sin(angle));
      final outer = center + direction * radius * 0.86;
      final inner = center + direction * radius * (isMajor ? 0.79 : 0.825);
      canvas.drawLine(inner, outer, isMajor ? majorPaint : minorPaint);

      if (isMajor) {
        final tickValue = min + (max - min) * (i / totalMinor);
        final labelValue = tickValue / tickLabelDivisor;
        _paintText(
          canvas,
          center + direction * radius * 0.70,
          labelValue.toStringAsFixed(labelValue % 1 == 0 ? 0 : 1),
          radius * 0.045,
          AdventureColors.muted,
          FontWeight.w600,
        );
      }
    }
  }

  void _paintRedline(
    Canvas canvas,
    Offset center,
    double radius,
    double range,
  ) {
    final redline = redlineValue;
    if (redline == null || range <= 0) return;
    final redRatio = ((redline - min) / range).clamp(0.0, 1.0);
    final angle = _startAngle + _sweepAngle * redRatio;
    final direction = Offset(math.cos(angle), math.sin(angle));
    final paint = Paint()
      ..color = AdventureColors.red
      ..strokeWidth = radius * 0.012
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      center + direction * radius * 0.78,
      center + direction * radius * 0.90,
      paint,
    );
  }

  void _paintNeedle(Canvas canvas, Offset center, double radius, double ratio) {
    final angle = _startAngle + _sweepAngle * ratio;
    final direction = Offset(math.cos(angle), math.sin(angle));

    final glow = Paint()
      ..color = arcColor.withValues(alpha: 0.35)
      ..strokeWidth = radius * 0.035
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    final needle = Paint()
      ..color = AdventureColors.white
      ..strokeWidth = radius * 0.016
      ..strokeCap = StrokeCap.round;

    final tail = center - direction * radius * 0.10;
    final tip = center + direction * radius * 0.60;
    canvas.drawLine(tail, tip, glow);
    canvas.drawLine(tail, tip, needle);

    canvas.drawCircle(
      center,
      radius * 0.055,
      Paint()..color = AdventureColors.graphite,
    );
    canvas.drawCircle(
      center,
      radius * 0.055,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = radius * 0.012
        ..color = arcColor,
    );
  }

  void _paintText(
    Canvas canvas,
    Offset center,
    String text,
    double fontSize,
    Color color,
    FontWeight weight,
  ) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: weight,
          letterSpacing: 0.6,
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
  bool shouldRepaint(_GaugePainter oldDelegate) {
    return oldDelegate.value != value ||
        oldDelegate.max != max ||
        oldDelegate.min != min ||
        oldDelegate.arcColor != arcColor ||
        oldDelegate.zones != zones ||
        oldDelegate.redlineValue != redlineValue;
  }
}
