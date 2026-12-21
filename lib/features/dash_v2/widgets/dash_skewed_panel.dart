import 'package:flutter/material.dart';

/// Panel paralelogramo (fondo inclinado, contenido sin inclinar).
class DashSkewedPanel extends StatelessWidget {
  const DashSkewedPanel({
    super.key,
    required this.fill,
    this.border,
    this.borderWidth = 1.5,
    this.skew = -0.2,
    this.radius = 14,
    this.shadows,
    this.padding = EdgeInsets.zero,
    this.child,
  });

  final Color fill;
  final Color? border;
  final double borderWidth;
  final double skew;
  final double radius;
  final List<BoxShadow>? shadows;
  final EdgeInsetsGeometry padding;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.skewX(skew),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: fill,
                borderRadius: BorderRadius.circular(radius),
                border: border == null
                    ? null
                    : Border.all(color: border!, width: borderWidth),
                boxShadow: shadows,
              ),
            ),
          ),
        ),
        Padding(padding: padding, child: child),
      ],
    );
  }
}
