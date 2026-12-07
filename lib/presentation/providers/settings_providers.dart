import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppSettings {
  const AppSettings({
    this.showGearEstimate = true,
    this.uiScale = 1.0,
    this.initialZoom = 15.0,
    this.followGps = true,
  });
  final bool showGearEstimate;
  final double uiScale;
  final double initialZoom;
  final bool followGps;
  AppSettings copyWith({
    bool? showGearEstimate,
    double? uiScale,
    double? initialZoom,
    bool? followGps,
  }) => AppSettings(
    showGearEstimate: showGearEstimate ?? this.showGearEstimate,
    uiScale: uiScale ?? this.uiScale,
    initialZoom: initialZoom ?? this.initialZoom,
    followGps: followGps ?? this.followGps,
  );
}

class AppSettingsController extends StateNotifier<AppSettings> {
  AppSettingsController() : super(const AppSettings()) {
    _load();
  }
  SharedPreferences? _preferences;
  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    _preferences = prefs;
    if (!mounted) return;
    state = state.copyWith(
      showGearEstimate: prefs.getBool('show_gear_estimate'),
      uiScale: prefs.getDouble('ui_scale'),
      initialZoom: prefs.getDouble('initial_zoom'),
      followGps: prefs.getBool('follow_gps'),
    );
  }

  Future<void> _saveBool(String key, bool value) async {
    final prefs = _preferences ?? await SharedPreferences.getInstance();
    _preferences = prefs;
    await prefs.setBool(key, value);
  }

  Future<void> _saveDouble(String key, double value) async {
    final prefs = _preferences ?? await SharedPreferences.getInstance();
    _preferences = prefs;
    await prefs.setDouble(key, value);
  }

  Future<void> setShowGearEstimate(bool value) async {
    state = state.copyWith(showGearEstimate: value);
    await _saveBool('show_gear_estimate', value);
  }

  Future<void> setUiScale(double value) async {
    final next = value.clamp(.85, 1.15).toDouble();
    state = state.copyWith(uiScale: next);
    await _saveDouble('ui_scale', next);
  }

  Future<void> setInitialZoom(double value) async {
    final next = value.clamp(8.0, 18.0).toDouble();
    state = state.copyWith(initialZoom: next);
    await _saveDouble('initial_zoom', next);
  }

  Future<void> setFollowGps(bool value) async {
    state = state.copyWith(followGps: value);
    await _saveBool('follow_gps', value);
  }
}

final appSettingsProvider =
    StateNotifierProvider<AppSettingsController, AppSettings>(
      (ref) => AppSettingsController(),
    );
