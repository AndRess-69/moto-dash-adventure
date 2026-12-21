import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/adventure_theme.dart';
import 'data/device/flutter_orientation_service.dart';
import 'presentation/screens/dashboard_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(
    const FlutterOrientationService().lockLandscape().catchError((_) {}),
  );
  runApp(const ProviderScope(child: MotoDashAdventureApp()));
}

class MotoDashAdventureApp extends StatelessWidget {
  const MotoDashAdventureApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Moto Dash Adventure',
      debugShowCheckedModeBanner: false,
      theme: AdventureTheme.dark,
      home: DashboardScreen(initialPage: _initialPageFromUri()),
    );
  }
}

int _initialPageFromUri() {
  final page = Uri.base.queryParameters['page']?.toLowerCase();
  return switch (page) {
    'mapa' || 'map' => 1,
    'media' || 'notificaciones' => 2,
    _ => 0,
  };
}
