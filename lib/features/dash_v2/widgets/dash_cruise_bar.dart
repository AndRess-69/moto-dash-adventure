import 'package:flutter/material.dart';
import '../theme/dash_palette.dart';
import 'dash_metrics.dart';

class DashCruiseBar extends StatelessWidget {
  const DashCruiseBar({
    super.key,
    required this.cruiseKmh,
    required this.palette,
    this.maxKmh = 120,
  });

  final double? cruiseKmh;
  final double maxKmh;
  final DashPalette palette;

  @override
  Widget build(BuildContext context) {
    final m = DashMetrics.of(context);
    final frac = cruiseKmh == null
        ? 0.0
        : (cruiseKmh! / maxKmh).clamp(0.0, 1.0).toDouble();
    final small = TextStyle(
      color: palette.textPrimary,
      fontSize: m.u(20),
      fontWeight: FontWeight.w700,
      fontStyle: FontStyle.italic,
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.panel,
        borderRadius: BorderRadius.circular(m.u(22)),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: m.u(16), vertical: m.u(8)),
        child: Row(
          children: [
            Icon(Icons.speed, color: palette.accent, size: m.u(40)),
            SizedBox(width: m.u(8)),
            Text('CRUCERO', style: small.copyWith(fontSize: m.u(22))),
            SizedBox(width: m.u(14)),
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: m.u(16),
                vertical: m.u(6),
              ),
              decoration: BoxDecoration(
                border: Border.all(color: palette.accent, width: m.u(2)),
                borderRadius: BorderRadius.circular(m.u(24)),
              ),
              child: Text.rich(
                TextSpan(
                  text: cruiseKmh == null ? '--' : '${cruiseKmh!.round()}',
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: m.u(32),
                    fontWeight: FontWeight.w900,
                    fontStyle: FontStyle.italic,
                  ),
                  children: [
                    TextSpan(
                      text: ' km/h',
                      style: TextStyle(
                        fontSize: m.u(22),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(width: m.u(18)),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  LayoutBuilder(
                    builder: (ctx, c) {
                      final h = m.u(14);
                      return SizedBox(
                        height: m.u(22),
                        width: c.maxWidth,
                        child: Stack(
                          alignment: Alignment.centerLeft,
                          children: [
                            Container(
                              height: h,
                              decoration: BoxDecoration(
                                color: palette.background,
                                borderRadius: BorderRadius.circular(h),
                                border: Border.all(color: palette.panelBorder),
                              ),
                            ),
                            Container(
                              height: h,
                              width: c.maxWidth * frac,
                              decoration: BoxDecoration(
                                color: palette.accent,
                                borderRadius: BorderRadius.circular(h),
                                boxShadow: palette.isNight
                                    ? [
                                        BoxShadow(
                                          color: palette.accent.withAlpha(140),
                                          blurRadius: m.u(8),
                                        ),
                                      ]
                                    : null,
                              ),
                            ),
                            if (cruiseKmh != null)
                              Positioned(
                                left: (c.maxWidth * frac - m.u(2))
                                    .clamp(0.0, c.maxWidth - m.u(4))
                                    .toDouble(),
                                child: Container(
                                  width: m.u(4),
                                  height: m.u(22),
                                  decoration: BoxDecoration(
                                    color: palette.isNight
                                        ? Colors.white
                                        : palette.panelBorder,
                                    borderRadius: BorderRadius.circular(m.u(2)),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('0', style: small),
                      Text('${maxKmh.round()}', style: small),
                    ],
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
