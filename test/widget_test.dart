import 'package:flutter_test/flutter_test.dart';

import 'package:moto_dash_adventure/core/theme/adventure_theme.dart';
import 'package:moto_dash_adventure/domain/models/engine_rpm.dart';
import 'package:moto_dash_adventure/domain/models/vehicle_speed.dart';
import 'package:moto_dash_adventure/presentation/widgets/gauge_widget.dart';
import 'package:flutter/material.dart';

void main() {
  test('VehicleSpeed convierte mph a kmh', () {
    const speed = VehicleSpeed(value: 100, unit: SpeedUnit.mph);
    expect(speed.kmh, closeTo(160.9344, 0.001));
  });

  test('EngineRpm calcula zona crítica', () {
    const normal = EngineRpm(value: 4000, max: 12000);
    const critical = EngineRpm(value: 11500, max: 12000);
    expect(normal.isCritical, isFalse);
    expect(critical.isCritical, isTrue);
  });

  testWidgets('GaugeWidget renderiza sin errores', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AdventureTheme.dark,
        home: const Center(
          child: SizedBox(
            width: 240,
            height: 240,
            child: GaugeWidget(
              value: 80,
              max: 160,
              label: 'VELOCIDAD',
              unit: 'km/h',
            ),
          ),
        ),
      ),
    );

    expect(find.byType(GaugeWidget), findsOneWidget);
  });
}
