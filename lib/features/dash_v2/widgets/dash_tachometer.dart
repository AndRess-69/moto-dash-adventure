import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/dash_data.dart';
import '../theme/dash_palette.dart';

class DashTachometer extends StatelessWidget {
  const DashTachometer({
    super.key,
    required this.rpm,
    required this.profile,
    required this.palette,
    this.available = true,
    this.estimated = false,
  });

  final double rpm;
  final DashTachProfile profile;
  final DashPalette palette;
  final bool available;
  final bool estimated;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: DashTachometerPainter(
          rpm: rpm,
          profile: profile,
          palette: palette,
          available: available,
          estimated: estimated,
        ),
        size: Size.infinite,
      ),
    );
  }
}

class _Geo {
  _Geo(Size s)
    : cx = s.width * 0.97,
      cy = s.height * 0.93,
      rx = s.width * 0.95,
      ry = s.height * 0.91;

  final double cx, cy, rx, ry;

  /// Punto del cuarto de elipse. t: 0 (izquierda) → 1 (arriba).
  /// k: factor de escala hacia el centro (1 = borde exterior).
  Offset at(double t, double k) {
    final th = math.pi - t * math.pi / 2;
    return Offset(cx + k * rx * math.cos(th), cy - k * ry * math.sin(th));
  }

  /// Grosor relativo del segmento, creciente hacia la derecha.
  static double w(double t) => 0.085 + 0.075 * t;
}

class DashTachometerPainter extends CustomPainter {
  DashTachometerPainter({
    required this.rpm,
    required this.profile,
    required this.palette,
    required this.available,
    required this.estimated,
  });

  final double rpm;
  final DashTachProfile profile;
  final DashPalette palette;
  final bool available;
  final bool estimated;

  @override
  void paint(Canvas canvas, Size size) {
    final g = _Geo(size);
    final sc = size.width / 920;
    final maxRpm = profile.maxRpm.toDouble();
    final n = math.max(
      1,
      (maxRpm / 1000 * profile.segmentsPerThousand).round(),
    );
    const gap = 0.010;

    for (var i = 0; i < n; i++) {
      final t0 = i / n + gap / 2;
      final t1 = (i + 1) / n - gap / 2;
      final midRpm = (i + 0.5) / n * maxRpm;
      final lit = available && rpm > i / n * maxRpm;
      final base = midRpm >= profile.redlineRpm
          ? palette.warning
          : palette.accent;

      final path = Path()
        ..moveTo(g.at(t0, 1).dx, g.at(t0, 1).dy)
        ..lineTo(g.at(t1, 1).dx, g.at(t1, 1).dy)
        ..lineTo(g.at(t1, 1 - _Geo.w(t1)).dx, g.at(t1, 1 - _Geo.w(t1)).dy)
        ..lineTo(g.at(t0, 1 - _Geo.w(t0)).dx, g.at(t0, 1 - _Geo.w(t0)).dy)
        ..close();

      if (lit && palette.isNight) {
        canvas.drawPath(
          path,
          Paint()
            ..color = base.withAlpha(140)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 7 * sc),
        );
      }
      canvas.drawPath(
        path,
        Paint()
          ..isAntiAlias = true
          ..style = PaintingStyle.fill
          ..color = lit ? base : palette.inactive.withAlpha(90),
      );
    }

    void rail(double t0, double t1, Color c) {
      if (t1 <= t0) return;
      final p = Path();
      const steps = 40;
      for (var s = 0; s <= steps; s++) {
        final t = t0 + (t1 - t0) * s / steps;
        final pt = g.at(t, 1 - _Geo.w(t) - 0.018);
        s == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
      }
      canvas.drawPath(
        p,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3 * sc
          ..strokeCap = StrokeCap.round
          ..color = c,
      );
    }

    final tr = profile.redlineRpm / maxRpm;
    rail(0, tr, palette.accent);
    rail(tr, 1, palette.warning);

    for (var v = 0; v <= profile.maxRpm; v += profile.labelStepRpm) {
      final t = v / maxRpm;
      final c = g.at(t, 1 - _Geo.w(t) - 0.07);
      final tp = TextPainter(
        text: TextSpan(
          text: '${v ~/ 1000}',
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 34 * sc,
            fontWeight: FontWeight.w800,
            fontStyle: FontStyle.italic,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
    }

    final suffix = !available
        ? '  ·  RPM N/D'
        : estimated
        ? '  ·  RPM EST.'
        : '';
    final unit = TextPainter(
      text: TextSpan(
        text: 'x1000 rpm$suffix',
        style: TextStyle(
          color: palette.textSecondary,
          fontSize: 22 * sc,
          fontStyle: FontStyle.italic,
          fontWeight: FontWeight.w500,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    unit.paint(canvas, Offset(size.width * 0.14, size.height * 0.06));
  }

  @override
  bool shouldRepaint(DashTachometerPainter old) =>
      old.rpm != rpm ||
      old.profile != profile ||
      old.palette != palette ||
      old.available != available ||
      old.estimated != estimated;
}
