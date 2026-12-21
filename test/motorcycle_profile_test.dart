import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:moto_dash_adventure/domain/models/motorcycle_profile.dart';

void main() {
  group('MotorcycleProfile', () {
    test('el perfil por defecto define seis marchas y línea roja válida', () {
      const profile = MotorcycleProfile.defaultProfile;
      expect(profile.gearBoundariesKmh, hasLength(6));
      expect(profile.tachometerMaxRpm, greaterThan(0));
      expect(profile.redlineRpm, greaterThan(0));
      expect(profile.redlineRpm, lessThanOrEqualTo(profile.tachometerMaxRpm));
    });

    test('serializa y recupera todos los campos', () {
      const profile = MotorcycleProfile(
        id: 'custom',
        name: 'Mi moto',
        gearBoundariesKmh: [2, 12, 22, 32, 45, 60],
        tachometerMaxRpm: 10000,
        redlineRpm: 9000,
      );
      final decoded = MotorcycleProfile.tryFromJson(
        jsonDecode(jsonEncode(profile.toJson())),
      );
      expect(decoded, isNotNull);
      expect(decoded!.id, 'custom');
      expect(decoded.name, 'Mi moto');
      expect(decoded.gearBoundariesKmh, [2, 12, 22, 32, 45, 60]);
      expect(decoded.tachometerMaxRpm, 10000);
      expect(decoded.redlineRpm, 9000);
    });

    test('rechaza límites desordenados o línea roja fuera de escala', () {
      expect(
        MotorcycleProfile.tryFromJson({
          'id': 'bad-order',
          'name': 'Mala',
          'gearBoundariesKmh': [3, 20, 10, 50, 70, 95],
          'tachometerMaxRpm': 12000,
          'redlineRpm': 10200,
        }),
        isNull,
      );
      expect(
        MotorcycleProfile.tryFromJson({
          'id': 'bad-redline',
          'name': 'Mala',
          'gearBoundariesKmh': [3, 20, 35, 50, 70, 95],
          'tachometerMaxRpm': 10000,
          'redlineRpm': 11000,
        }),
        isNull,
      );
      expect(MotorcycleProfile.tryFromJson('no es un mapa'), isNull);
    });
  });
}
