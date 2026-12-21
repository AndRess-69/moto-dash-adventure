import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/motorcycle_profile.dart';
import '../../features/dash_v2/models/dash_data.dart';
import '../../features/dash_v2/theme/dash_palette.dart';

const defaultDashboardStats = <DashStat>[
  DashStat.distance,
  DashStat.average,
  DashStat.time,
];

enum DashSidePanelMode { clean, trip, map }

class AppSettings {
  const AppSettings({
    this.showGearEstimate = true,
    this.uiScale = 1.0,
    this.initialZoom = 15.0,
    this.followGps = true,
    this.profiles = const [MotorcycleProfile.defaultProfile],
    this.activeProfileId = MotorcycleProfile.defaultId,
    this.dashThemeMode = DashThemeMode.auto,
    this.dashStats = defaultDashboardStats,
    this.dashSidePanelMode = DashSidePanelMode.clean,
    this.voiceGuidanceEnabled = false,
    this.novaEnabled = true,
    this.novaMicEnabled = true,
    this.novaMediaVoiceEnabled = true,
    this.novaWhatsappReadingEnabled = false,
  });
  final bool showGearEstimate;
  final double uiScale;
  final double initialZoom;
  final bool followGps;
  final List<MotorcycleProfile> profiles;
  final String activeProfileId;
  final DashThemeMode dashThemeMode;
  final List<DashStat> dashStats;
  final DashSidePanelMode dashSidePanelMode;
  final bool voiceGuidanceEnabled;
  final bool novaEnabled;
  final bool novaMicEnabled;
  final bool novaMediaVoiceEnabled;
  final bool novaWhatsappReadingEnabled;

  MotorcycleProfile get activeProfile => profiles.firstWhere(
    (profile) => profile.id == activeProfileId,
    orElse: () => profiles.first,
  );

  AppSettings copyWith({
    bool? showGearEstimate,
    double? uiScale,
    double? initialZoom,
    bool? followGps,
    List<MotorcycleProfile>? profiles,
    String? activeProfileId,
    DashThemeMode? dashThemeMode,
    List<DashStat>? dashStats,
    DashSidePanelMode? dashSidePanelMode,
    bool? voiceGuidanceEnabled,
    bool? novaEnabled,
    bool? novaMicEnabled,
    bool? novaMediaVoiceEnabled,
    bool? novaWhatsappReadingEnabled,
  }) => AppSettings(
    showGearEstimate: showGearEstimate ?? this.showGearEstimate,
    uiScale: uiScale ?? this.uiScale,
    initialZoom: initialZoom ?? this.initialZoom,
    followGps: followGps ?? this.followGps,
    profiles: profiles ?? this.profiles,
    activeProfileId: activeProfileId ?? this.activeProfileId,
    dashThemeMode: dashThemeMode ?? this.dashThemeMode,
    dashStats: dashStats ?? this.dashStats,
    dashSidePanelMode: dashSidePanelMode ?? this.dashSidePanelMode,
    voiceGuidanceEnabled: voiceGuidanceEnabled ?? this.voiceGuidanceEnabled,
    novaEnabled: novaEnabled ?? this.novaEnabled,
    novaMicEnabled: novaMicEnabled ?? this.novaMicEnabled,
    novaMediaVoiceEnabled: novaMediaVoiceEnabled ?? this.novaMediaVoiceEnabled,
    novaWhatsappReadingEnabled:
        novaWhatsappReadingEnabled ?? this.novaWhatsappReadingEnabled,
  );
}

class AppSettingsController extends StateNotifier<AppSettings> {
  AppSettingsController() : super(const AppSettings()) {
    _load();
  }

  static const _profilesKey = 'motorcycle_profiles_v1';
  static const _dashThemeKey = 'dash_theme_mode_v1';
  static const _dashStatsKey = 'dash_stats_v1';
  static const _dashSidePanelKey = 'dash_side_panel_mode_v1';
  static const _voiceGuidanceKey = 'voice_guidance_enabled_v1';
  static const _novaEnabledKey = 'nova_enabled_v1';
  static const _novaMicEnabledKey = 'nova_mic_enabled_v1';
  static const _novaMediaVoiceKey = 'nova_media_voice_enabled_v1';
  static const _novaWhatsappReadingKey = 'nova_whatsapp_reading_enabled_v1';

  SharedPreferences? _preferences;
  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    _preferences = prefs;
    if (!mounted) return;
    final loaded = _readProfiles(prefs.getString(_profilesKey));
    state = state.copyWith(
      showGearEstimate: prefs.getBool('show_gear_estimate'),
      uiScale: prefs.getDouble('ui_scale'),
      initialZoom: prefs.getDouble('initial_zoom'),
      followGps: prefs.getBool('follow_gps'),
      profiles: loaded.profiles,
      activeProfileId: loaded.activeProfileId,
      dashThemeMode: _readThemeMode(prefs.getString(_dashThemeKey)),
      dashStats: _readStats(prefs.getStringList(_dashStatsKey)),
      dashSidePanelMode: _readSidePanelMode(prefs.getString(_dashSidePanelKey)),
      voiceGuidanceEnabled: prefs.getBool(_voiceGuidanceKey) ?? false,
      novaEnabled: prefs.getBool(_novaEnabledKey) ?? true,
      novaMicEnabled: prefs.getBool(_novaMicEnabledKey) ?? true,
      novaMediaVoiceEnabled: prefs.getBool(_novaMediaVoiceKey) ?? true,
      novaWhatsappReadingEnabled:
          prefs.getBool(_novaWhatsappReadingKey) ?? false,
    );
  }

  DashThemeMode _readThemeMode(String? raw) => DashThemeMode.values.firstWhere(
    (mode) => mode.name == raw,
    orElse: () => DashThemeMode.auto,
  );

  DashSidePanelMode _readSidePanelMode(String? raw) =>
      DashSidePanelMode.values.firstWhere(
        (mode) => mode.name == raw,
        orElse: () => DashSidePanelMode.clean,
      );

  List<DashStat> _readStats(List<String>? raw) {
    if (raw == null || raw.length != 3) return defaultDashboardStats;
    final parsed = <DashStat>[];
    for (final name in raw) {
      final match = DashStat.values.where((stat) => stat.name == name);
      if (match.isEmpty || parsed.contains(match.first)) {
        return defaultDashboardStats;
      }
      parsed.add(match.first);
    }
    return List<DashStat>.unmodifiable(parsed);
  }

  ({List<MotorcycleProfile> profiles, String activeProfileId}) _readProfiles(
    String? raw,
  ) {
    if (raw == null || raw.isEmpty) {
      return (
        profiles: const [MotorcycleProfile.defaultProfile],
        activeProfileId: MotorcycleProfile.defaultId,
      );
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) throw const FormatException();
      final values = decoded['profiles'];
      if (values is! List) throw const FormatException();
      final profiles = <MotorcycleProfile>[];
      for (final value in values) {
        final profile = MotorcycleProfile.tryFromJson(value);
        if (profile != null) profiles.add(profile);
      }
      if (profiles.isEmpty) throw const FormatException();
      final requestedId = decoded['activeProfileId'];
      final activeId =
          requestedId is String &&
              profiles.any((profile) => profile.id == requestedId)
          ? requestedId
          : profiles.first.id;
      return (
        profiles: List<MotorcycleProfile>.unmodifiable(profiles),
        activeProfileId: activeId,
      );
    } on FormatException {
      return (
        profiles: const [MotorcycleProfile.defaultProfile],
        activeProfileId: MotorcycleProfile.defaultId,
      );
    }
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

  Future<void> _saveString(String key, String value) async {
    final prefs = _preferences ?? await SharedPreferences.getInstance();
    _preferences = prefs;
    await prefs.setString(key, value);
  }

  Future<void> _saveStringList(String key, List<String> value) async {
    final prefs = _preferences ?? await SharedPreferences.getInstance();
    _preferences = prefs;
    await prefs.setStringList(key, value);
  }

  Future<void> _saveProfiles() async {
    final prefs = _preferences ?? await SharedPreferences.getInstance();
    _preferences = prefs;
    await prefs.setString(
      _profilesKey,
      jsonEncode({
        'activeProfileId': state.activeProfileId,
        'profiles': state.profiles.map((profile) => profile.toJson()).toList(),
      }),
    );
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

  Future<void> setVoiceGuidanceEnabled(bool value) async {
    state = state.copyWith(voiceGuidanceEnabled: value);
    await _saveBool(_voiceGuidanceKey, value);
  }

  Future<void> setNovaEnabled(bool value) async {
    state = state.copyWith(novaEnabled: value);
    await _saveBool(_novaEnabledKey, value);
  }

  Future<void> setNovaMicEnabled(bool value) async {
    state = state.copyWith(novaMicEnabled: value);
    await _saveBool(_novaMicEnabledKey, value);
  }

  Future<void> setNovaMediaVoiceEnabled(bool value) async {
    state = state.copyWith(novaMediaVoiceEnabled: value);
    await _saveBool(_novaMediaVoiceKey, value);
  }

  Future<void> setNovaWhatsappReadingEnabled(bool value) async {
    state = state.copyWith(novaWhatsappReadingEnabled: value);
    await _saveBool(_novaWhatsappReadingKey, value);
  }

  Future<void> setDashThemeMode(DashThemeMode mode) async {
    state = state.copyWith(dashThemeMode: mode);
    await _saveString(_dashThemeKey, mode.name);
  }

  Future<void> setDashSidePanelMode(DashSidePanelMode mode) async {
    state = state.copyWith(dashSidePanelMode: mode);
    await _saveString(_dashSidePanelKey, mode.name);
  }

  Future<void> setDashStats(List<DashStat> stats) async {
    final unique = <DashStat>[];
    for (final stat in stats) {
      if (!unique.contains(stat)) unique.add(stat);
    }
    if (unique.length != 3) return;
    final next = List<DashStat>.unmodifiable(unique);
    state = state.copyWith(dashStats: next);
    await _saveStringList(
      _dashStatsKey,
      next.map((stat) => stat.name).toList(growable: false),
    );
  }

  Future<void> setActiveProfile(String id) async {
    if (!state.profiles.any((profile) => profile.id == id)) return;
    state = state.copyWith(activeProfileId: id);
    await _saveProfiles();
  }

  Future<void> saveProfile(MotorcycleProfile profile) async {
    if (!profile.isValid) return;
    final profiles = [...state.profiles];
    final index = profiles.indexWhere((item) => item.id == profile.id);
    if (index >= 0) {
      profiles[index] = profile;
    } else {
      profiles.add(profile);
    }
    state = state.copyWith(
      profiles: List<MotorcycleProfile>.unmodifiable(profiles),
      activeProfileId: profile.id,
    );
    await _saveProfiles();
  }

  Future<MotorcycleProfile> createProfile() async {
    final profile = MotorcycleProfile.defaultProfile.copyWith(
      id: 'profile_${DateTime.now().microsecondsSinceEpoch}',
      name: 'Perfil ${state.profiles.length + 1}',
    );
    final profiles = [...state.profiles, profile];
    state = state.copyWith(
      profiles: List<MotorcycleProfile>.unmodifiable(profiles),
      activeProfileId: profile.id,
    );
    await _saveProfiles();
    return profile;
  }

  Future<void> deleteProfile(String id) async {
    if (state.profiles.length <= 1) return;
    final profiles = state.profiles
        .where((profile) => profile.id != id)
        .toList(growable: false);
    if (profiles.isEmpty) return;
    state = state.copyWith(
      profiles: List<MotorcycleProfile>.unmodifiable(profiles),
      activeProfileId: state.activeProfileId == id
          ? profiles.first.id
          : state.activeProfileId,
    );
    await _saveProfiles();
  }
}

final appSettingsProvider =
    StateNotifierProvider<AppSettingsController, AppSettings>(
      (ref) => AppSettingsController(),
    );

final activeMotorcycleProfileProvider = Provider<MotorcycleProfile>(
  (ref) => ref.watch(
    appSettingsProvider.select((settings) => settings.activeProfile),
  ),
);
