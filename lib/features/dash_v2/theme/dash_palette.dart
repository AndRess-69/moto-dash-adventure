import 'package:flutter/material.dart';

enum DashThemeMode { auto, day, night }

@immutable
class DashPalette {
  const DashPalette({
    required this.isNight,
    required this.background,
    required this.panel,
    required this.panelBorder,
    required this.textPrimary,
    required this.textSecondary,
    required this.accent,
    required this.warning,
    required this.inactive,
    required this.onAccent,
  });

  final bool isNight;
  final Color background, panel, panelBorder;
  final Color textPrimary, textSecondary;
  final Color accent, warning, inactive, onAccent;

  static const DashPalette day = DashPalette(
    isNight: false,
    background: Color(0xFFF3F6F9),
    panel: Color(0xFFE8ECF1),
    panelBorder: Color(0xFFC9D0D8),
    textPrimary: Color(0xFF0B0B0B),
    textSecondary: Color(0xFF3A4048),
    accent: Color(0xFF1B9E4B),
    warning: Color(0xFFFF5A14),
    inactive: Color(0xFFB8BEC6),
    onAccent: Colors.black,
  );

  static const DashPalette night = DashPalette(
    isNight: true,
    background: Color(0xFF000000),
    panel: Color(0xFF15181B),
    panelBorder: Color(0xFF2E343A),
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xFFC7CDD3),
    accent: Color(0xFF3CF04B),
    warning: Color(0xFFFF5A14),
    inactive: Color(0xFF5A5F64),
    onAccent: Colors.black,
  );

  /// [isNightOverride] permite conectar un sensor de luz o cálculo de
  /// atardecer ya existente. Sin él, se usa la hora (07:00–17:59 = día).
  static DashPalette resolve({
    DashThemeMode mode = DashThemeMode.auto,
    DateTime? now,
    bool? isNightOverride,
  }) {
    switch (mode) {
      case DashThemeMode.day:
        return day;
      case DashThemeMode.night:
        return night;
      case DashThemeMode.auto:
        final h = (now ?? DateTime.now()).hour;
        final byClock = h < 7 || h >= 18;
        return (isNightOverride ?? byClock) ? night : day;
    }
  }
}
