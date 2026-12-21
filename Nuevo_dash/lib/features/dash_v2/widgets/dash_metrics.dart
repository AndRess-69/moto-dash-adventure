import 'package:flutter/widgets.dart';

/// Escala respecto al lienzo de referencia 1440x720.
class DashMetrics extends InheritedWidget {
  const DashMetrics({super.key, required this.s, required super.child});

  final double s;
  double u(double v) => v * s;

  static DashMetrics of(BuildContext context) {
    final m = context.dependOnInheritedWidgetOfExactType<DashMetrics>();
    assert(m != null, 'DashMetrics no encontrado: usa DashScreen.');
    return m!;
  }

  @override
  bool updateShouldNotify(DashMetrics old) => old.s != s;
}
