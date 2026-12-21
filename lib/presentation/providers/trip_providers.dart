import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/policies/gps_policies.dart';
import '../../data/device/live_gps_telemetry.dart';
import '../../domain/models/service_state.dart';
import '../../domain/models/trip_session.dart';
import 'dashboard_providers.dart';

class ManualTripController extends StateNotifier<TripSession> {
  ManualTripController({
    DateTime Function()? now,
    Future<SharedPreferences> Function()? preferences,
  }) : _now = now ?? DateTime.now,
       _preferences = preferences ?? SharedPreferences.getInstance,
       super(const TripSession.idle()) {
    unawaited(_ensureLoaded());
  }

  static const _storageKey = 'manual_trip_session_v1';
  static const _distanceCalc = Distance();

  final DateTime Function() _now;
  final Future<SharedPreferences> Function() _preferences;
  SharedPreferences? _prefs;
  Future<void>? _loadFuture;
  bool _loaded = false;
  LatLng? _lastPoint;
  DateTime? _lastPointAt;
  DateTime? _lastSavedAt;
  double _lastSavedDistanceKm = -1;

  Future<void> _ensureLoaded() {
    if (_loaded) return Future<void>.value();
    return _loadFuture ??= _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await _preferences();
      _prefs = prefs;
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final parsed = TripSession.tryFromJson(jsonDecode(raw));
        if (parsed != null) {
          var restored = parsed;
          if (parsed.status == TripSessionStatus.running &&
              parsed.runningSince != null) {
            final lastKnown =
                parsed.updatedAt ?? parsed.runningSince ?? parsed.startedAt;
            final added = lastKnown == null
                ? Duration.zero
                : lastKnown.difference(parsed.runningSince!);
            restored = parsed.copyWith(
              status: TripSessionStatus.paused,
              accumulated:
                  parsed.accumulated +
                  (added.isNegative ? Duration.zero : added),
              clearRunningSince: true,
              updatedAt: _now(),
            );
          }
          if (mounted) state = restored;
        }
      }
    } on Object {
      // Una lectura corrupta no debe impedir iniciar un viaje nuevo.
    } finally {
      _loaded = true;
      _lastSavedAt = _now();
      _lastSavedDistanceKm = state.distanceKm;
      if (mounted && state.updatedAt == null) {
        state = state.copyWith(updatedAt: _now());
      }
    }
  }

  Future<void> start() async {
    await _ensureLoaded();
    if (!mounted || state.status == TripSessionStatus.running) return;
    if (state.status == TripSessionStatus.paused) {
      return resume();
    }
    final now = _now();
    _lastPoint = null;
    _lastPointAt = null;
    state = TripSession(
      status: TripSessionStatus.running,
      distanceKm: 0,
      maxSpeedKmh: 0,
      accumulated: Duration.zero,
      startedAt: now,
      runningSince: now,
      updatedAt: now,
    );
    await _save();
  }

  Future<void> pause() async {
    await _ensureLoaded();
    if (!mounted || state.status != TripSessionStatus.running) return;
    final now = _now();
    _lastPoint = null;
    _lastPointAt = null;
    state = state.copyWith(
      status: TripSessionStatus.paused,
      accumulated: state.elapsedAt(now),
      clearRunningSince: true,
      updatedAt: now,
    );
    await _save();
  }

  Future<void> resume() async {
    await _ensureLoaded();
    if (!mounted || state.status != TripSessionStatus.paused) return;
    final now = _now();
    _lastPoint = null;
    _lastPointAt = null;
    state = state.copyWith(
      status: TripSessionStatus.running,
      runningSince: now,
      updatedAt: now,
    );
    await _save();
  }

  Future<void> finish() async {
    await _ensureLoaded();
    if (!mounted || !state.hasTrip || state.isFinished) return;
    final now = _now();
    _lastPoint = null;
    _lastPointAt = null;
    state = state.copyWith(
      status: TripSessionStatus.finished,
      accumulated: state.elapsedAt(now),
      clearRunningSince: true,
      finishedAt: now,
      updatedAt: now,
    );
    await _save();
  }

  Future<void> resetTrip() async {
    await _ensureLoaded();
    if (!mounted) return;
    final now = _now();
    _lastPoint = null;
    _lastPointAt = null;
    state = TripSession.idle().copyWith(updatedAt: now);
    await _save();
  }

  void ingest(LiveGpsSnapshot? snapshot) {
    if (!_loaded || !mounted || state.status != TripSessionStatus.running) {
      return;
    }
    final position = snapshot?.currentLatLng;
    if (snapshot == null ||
        snapshot.status != ServiceStatus.ready ||
        position == null ||
        !GpsPolicies.isFresh(snapshot.lastPositionAge) ||
        !GpsPolicies.hasAcceptableAccuracy(
          snapshot.accuracyMeters,
          GpsPolicies.trailMaxAccuracyMeters,
        )) {
      return;
    }

    final now = _now();
    final previous = _lastPoint;
    final previousAt = _lastPointAt;
    if (previous == null || previousAt == null) {
      _lastPoint = position;
      _lastPointAt = now;
      return;
    }

    final deltaMeters = _distanceCalc.as(LengthUnit.Meter, previous, position);
    final elapsedSeconds = (now.difference(previousAt)).inMilliseconds / 1000.0;
    final derivedKmh = elapsedSeconds <= 0
        ? 0.0
        : (deltaMeters / elapsedSeconds) * 3.6;
    final acceptableJump =
        derivedKmh <= GpsPolicies.maxDerivedSpeedKmh || deltaMeters < 35;
    final baselineRejected = !acceptableJump;
    if (baselineRejected) {
      _lastPoint = position;
      _lastPointAt = now;
    }
    var distanceKm = state.distanceKm;
    if (!baselineRejected &&
        deltaMeters >= GpsPolicies.trailMinDistanceMeters) {
      distanceKm += deltaMeters / 1000.0;
      _lastPoint = position;
      _lastPointAt = now;
    } else if (!baselineRejected && deltaMeters > 0) {
      _lastPoint = position;
      _lastPointAt = now;
    }

    final speedKmh = snapshot.telemetry.speed.kmh;
    final maxSpeedKmh =
        speedKmh.isFinite &&
            speedKmh >= 0 &&
            speedKmh <= GpsPolicies.maxDerivedSpeedKmh &&
            speedKmh > state.maxSpeedKmh
        ? speedKmh
        : state.maxSpeedKmh;

    if (distanceKm != state.distanceKm || maxSpeedKmh != state.maxSpeedKmh) {
      state = state.copyWith(
        distanceKm: distanceKm,
        maxSpeedKmh: maxSpeedKmh,
        updatedAt: now,
      );
      _maybeSave(now);
    }
  }

  void _maybeSave(DateTime now) {
    final lastSaved = _lastSavedAt;
    final distanceChanged =
        (state.distanceKm - _lastSavedDistanceKm).abs() >= 0.02;
    if (lastSaved == null ||
        now.difference(lastSaved) >= const Duration(seconds: 5) ||
        distanceChanged) {
      unawaited(_save());
    }
  }

  Future<void> _save() async {
    final prefs = _prefs ?? await _preferences();
    _prefs = prefs;
    final now = _now();
    final snapshot = state.copyWith(updatedAt: now);
    _lastSavedAt = now;
    _lastSavedDistanceKm = snapshot.distanceKm;
    await prefs.setString(_storageKey, jsonEncode(snapshot.toJson()));
  }
}

final manualTripProvider =
    StateNotifierProvider<ManualTripController, TripSession>((ref) {
      final controller = ManualTripController();
      ref.listen<AsyncValue<LiveGpsSnapshot>>(liveGpsSnapshotProvider, (
        _,
        next,
      ) {
        controller.ingest(next.asData?.value);
      });
      return controller;
    });
