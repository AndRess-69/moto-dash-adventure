import 'package:flutter/material.dart';

import 'adventure_colors.dart';

abstract final class AdventureTheme {
  static ThemeData get dark {
    final colorScheme = ColorScheme.dark(
      primary: AdventureColors.cyan,
      secondary: AdventureColors.iceBlue,
      error: AdventureColors.orange,
      surface: AdventureColors.graphite,
      onPrimary: AdventureColors.graphite,
      onSecondary: AdventureColors.graphite,
      onError: AdventureColors.graphite,
      onSurface: AdventureColors.white,
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Barlow',
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AdventureColors.graphite,
      appBarTheme: const AppBarTheme(
        backgroundColor: AdventureColors.graphite,
        foregroundColor: AdventureColors.white,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        color: AdventureColors.graphiteLight,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      textTheme: const TextTheme(
        displayLarge: TextStyle(color: AdventureColors.white),
        displayMedium: TextStyle(color: AdventureColors.white),
        bodyLarge: TextStyle(color: AdventureColors.white),
        bodyMedium: TextStyle(color: AdventureColors.iceBlue),
      ),
    );
  }
}
