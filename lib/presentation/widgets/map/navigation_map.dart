import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart' as geo;
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

import '../../../core/theme/adventure_colors.dart';

const kMapUserAgent = 'MotoDashAdventure/0.2.0 (Android motorcycle dashboard)';
const kOpenFreeMapDarkStyle = 'https://tiles.openfreemap.org/styles/dark';
const kOpenFreeMapLibertyStyle = 'https://tiles.openfreemap.org/styles/liberty';
const kOpenStreetMapCopyrightUrl = 'https://www.openstreetmap.org/copyright';
const kOpenFreeMapAttributionUrl = 'https://openfreemap.org';

const double kNavigationCameraTilt = 42;
const double kMapMinZoom = 2;
const double kMapMaxZoom = 19;

class NavigationMapData {
  const NavigationMapData({
    required this.initialZoom,
    this.position,
    this.headingDeg,
    this.cameraBearingDeg,
    this.route = const [],
    this.pendingRoute = const [],
    this.completedRoute = const [],
    this.trail = const [],
    this.destination,
    this.styleUrl = kOpenFreeMapLibertyStyle,
    this.followPosition = false,
    this.followZoom,
    this.followTilt = kNavigationCameraTilt,
    this.cameraLookAheadMeters = 110,
    this.resetToNorthUp = false,
    this.resetToken = 0,
  });

  final double initialZoom;
  final geo.LatLng? position;
  final double? headingDeg;
  final double? cameraBearingDeg;
  final List<geo.LatLng> route;
  final List<geo.LatLng> pendingRoute;
  final List<geo.LatLng> completedRoute;
  final List<geo.LatLng> trail;
  final geo.LatLng? destination;
  final String styleUrl;
  final bool followPosition;
  final double? followZoom;
  final double followTilt;
  final double cameraLookAheadMeters;
  final bool resetToNorthUp;
  final int resetToken;
}

class NavigationMapCallbacks {
  const NavigationMapCallbacks({
    required this.onReady,
    required this.onStyleLoadTimeout,
    required this.onGesture,
    this.onLongPress,
    this.onCameraChanged,
  });

  final VoidCallback onReady;
  final VoidCallback onStyleLoadTimeout;
  final VoidCallback onGesture;
  final ValueChanged<geo.LatLng>? onLongPress;
  final void Function(double bearing, double zoom, double tilt)?
  onCameraChanged;
}

class NavigationMapConfig {
  const NavigationMapConfig({
    required this.data,
    required this.callbacks,
    required this.handle,
    required this.expanded,
    required this.retryToken,
  });

  final NavigationMapData data;
  final NavigationMapCallbacks callbacks;
  final NavigationMapHandle handle;
  final bool expanded;
  final int retryToken;
}

typedef NavigationMapBuilder =
    Widget Function(BuildContext context, NavigationMapConfig config);

/// Permite sustituir el mapa nativo en pruebas sin crear una plataforma real.
final navigationMapBuilderProvider = Provider<NavigationMapBuilder>(
  (ref) =>
      (context, config) => NavigationMap(config: config),
);

class NavigationMapHandle {
  _NavigationMapState? _state;

  double? get zoom => _state?._zoom;
  double get bearing => _state?._cameraBearingDegrees ?? 0;
  double get tilt => _state?._cameraTiltDegrees ?? 0;

  Future<void> centerOn(
    geo.LatLng target, {
    double? zoom,
    double? bearing,
    double? tilt,
  }) async {
    await _state?._centerOn(target, zoom: zoom, bearing: bearing, tilt: tilt);
  }

  Future<void> zoomBy(double delta) async {
    await _state?._zoomBy(delta);
  }

  Future<void> fitRoute(List<geo.LatLng> points) async {
    await _state?._fitPoints(points);
  }

  Future<void> resetNorth({bool resetTilt = false, double? zoom}) async {
    await _state?._resetNorth(resetTilt: resetTilt, zoom: zoom);
  }

  void _attach(_NavigationMapState state) {
    _state = state;
  }

  void _detach(_NavigationMapState state) {
    if (identical(_state, state)) _state = null;
  }
}

class NavigationMap extends StatefulWidget {
  const NavigationMap({super.key, required this.config});

  final NavigationMapConfig config;

  @override
  State<NavigationMap> createState() => _NavigationMapState();
}

class _NavigationMapState extends State<NavigationMap> {
  static const _styleTimeout = Duration(seconds: 18);

  ml.MapLibreMapController? _controller;
  ml.Line? _routeLine;
  ml.Line? _completedLine;
  ml.Line? _trailLine;
  ml.Circle? _positionCircle;
  ml.Circle? _destinationCircle;
  Timer? _styleTimer;
  bool _styleReady = false;
  bool _syncing = false;
  bool _syncAgain = false;
  bool _disposed = false;
  double? _zoom;
  double _cameraBearingDegrees = 0;
  double _cameraTiltDegrees = 0;
  bool _animatingCamera = false;
  bool _followInitialized = false;

  NavigationMapData get _data => widget.config.data;

  @override
  void initState() {
    super.initState();
    widget.config.handle._attach(this);
    _startStyleTimer();
  }

  @override
  void didUpdateWidget(covariant NavigationMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.config.retryToken != widget.config.retryToken ||
        oldWidget.config.data.styleUrl != widget.config.data.styleUrl) {
      _resetMap();
      _startStyleTimer();
      return;
    }
    if (oldWidget.config.handle != widget.config.handle) {
      oldWidget.config.handle._detach(this);
      widget.config.handle._attach(this);
    }
    if (_styleReady) {
      final followJustEnabled =
          _data.followPosition && !oldWidget.config.data.followPosition;
      if (followJustEnabled) {
        unawaited(_scheduleSync());
      } else if (_data.resetToNorthUp &&
          _data.resetToken != oldWidget.config.data.resetToken) {
        unawaited(_resetNorth(resetTilt: true, zoom: _data.initialZoom));
      } else {
        unawaited(_scheduleSync());
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _styleTimer?.cancel();
    widget.config.handle._detach(this);
    super.dispose();
  }

  void _resetMap() {
    _styleTimer?.cancel();
    _styleReady = false;
    _zoom = null;
    _cameraBearingDegrees = 0;
    _cameraTiltDegrees = 0;
    _animatingCamera = false;
    _followInitialized = false;
    _routeLine = null;
    _completedLine = null;
    _trailLine = null;
    _positionCircle = null;
    _destinationCircle = null;
    _controller = null;
  }

  void _startStyleTimer() {
    _styleTimer?.cancel();
    _styleTimer = Timer(_styleTimeout, () {
      if (!mounted || _styleReady) return;
      widget.config.callbacks.onStyleLoadTimeout();
    });
  }

  Future<void> _onMapCreated(ml.MapLibreMapController controller) async {
    if (_disposed) return;
    _controller = controller;
    _startStyleTimer();
    try {
      await controller.setCustomHeaders(
        <String, String>{'User-Agent': kMapUserAgent},
        <String>[r'^https://tiles\.openfreemap\.org/'],
      );
    } on Object catch (error) {
      debugPrint('No se pudo configurar User-Agent del mapa: $error');
    }
  }

  void _onStyleLoaded() {
    _styleTimer?.cancel();
    if (_disposed) return;
    _styleReady = true;
    widget.config.callbacks.onReady();
    unawaited(_scheduleSync());
    if (_data.resetToNorthUp && !_data.followPosition && _data.resetToken > 0) {
      unawaited(_resetNorth(resetTilt: true, zoom: _data.initialZoom));
    }
  }

  Future<void> _scheduleSync() async {
    if (_disposed || !_styleReady || _controller == null) return;
    if (_syncing) {
      _syncAgain = true;
      return;
    }
    _syncing = true;
    try {
      do {
        _syncAgain = false;
        await _syncAnnotations();
      } while (_syncAgain && !_disposed);
    } on Object catch (error) {
      debugPrint('No se pudieron actualizar las capas del mapa: $error');
    } finally {
      _syncing = false;
    }
  }

  Future<void> _syncAnnotations() async {
    final controller = _controller;
    if (controller == null) return;

    final completedRoute = _data.completedRoute;
    if (completedRoute.length >= 2) {
      final options = ml.LineOptions(
        geometry: completedRoute.map(_toMapLatLng).toList(growable: false),
        lineColor: _hex(AdventureColors.graphite),
        lineWidth: 5,
        lineOpacity: 0.65,
        lineJoin: 'round',
      );
      final line = _completedLine;
      if (line == null) {
        _completedLine = await controller.addLine(options);
      } else {
        await controller.updateLine(line, options);
      }
    } else if (_completedLine != null) {
      await controller.removeLine(_completedLine!);
      _completedLine = null;
    }

    final route = _data.pendingRoute.isNotEmpty
        ? _data.pendingRoute
        : _data.route;
    if (route.length >= 2) {
      final options = ml.LineOptions(
        geometry: route.map(_toMapLatLng).toList(growable: false),
        lineColor: _hex(AdventureColors.iceBlue),
        lineWidth: 7,
        lineOpacity: 0.98,
        lineJoin: 'round',
      );
      final line = _routeLine;
      if (line == null) {
        _routeLine = await controller.addLine(options);
      } else {
        await controller.updateLine(line, options);
      }
    } else if (_routeLine != null) {
      await controller.removeLine(_routeLine!);
      _routeLine = null;
    }

    final trail = _data.trail;
    if (trail.length >= 2) {
      final options = ml.LineOptions(
        geometry: trail.map(_toMapLatLng).toList(growable: false),
        lineColor: _hex(AdventureColors.cyan),
        lineWidth: 4.5,
        lineOpacity: 0.9,
        lineJoin: 'round',
      );
      final line = _trailLine;
      if (line == null) {
        _trailLine = await controller.addLine(options);
      } else {
        await controller.updateLine(line, options);
      }
    } else if (_trailLine != null) {
      await controller.removeLine(_trailLine!);
      _trailLine = null;
    }

    final position = _data.position;
    if (position != null) {
      final options = ml.CircleOptions(
        geometry: _toMapLatLng(position),
        circleRadius: 7,
        circleColor: _hex(AdventureColors.cyan),
        circleStrokeWidth: 3,
        circleStrokeColor: _hex(AdventureColors.graphite),
        circleOpacity: 1,
        circleStrokeOpacity: 1,
      );
      final circle = _positionCircle;
      if (circle == null) {
        _positionCircle = await controller.addCircle(options);
      } else {
        await controller.updateCircle(circle, options);
      }
    } else if (_positionCircle != null) {
      await controller.removeCircle(_positionCircle!);
      _positionCircle = null;
    }

    final destination = _data.destination;
    if (destination != null) {
      final options = ml.CircleOptions(
        geometry: _toMapLatLng(destination),
        circleRadius: 6,
        circleColor: _hex(AdventureColors.orange),
        circleStrokeWidth: 3,
        circleStrokeColor: _hex(AdventureColors.graphite),
        circleOpacity: 0.95,
        circleStrokeOpacity: 1,
      );
      final circle = _destinationCircle;
      if (circle == null) {
        _destinationCircle = await controller.addCircle(options);
      } else {
        await controller.updateCircle(circle, options);
      }
    } else if (_destinationCircle != null) {
      await controller.removeCircle(_destinationCircle!);
      _destinationCircle = null;
    }

    if (_data.followPosition) {
      await _updateFollowCamera();
    }
  }

  Future<void> _updateFollowCamera() async {
    final controller = _controller;
    final position = _data.position;
    if (controller == null || position == null || _animatingCamera) return;

    final targetBearing = _data.cameraBearingDeg ?? _data.headingDeg ?? 0;
    final bearing = _followInitialized
        ? _smoothBearing(_cameraBearingDegrees, targetBearing, 0.22)
        : _normalizeBearing(targetBearing);
    _followInitialized = true;
    _cameraBearingDegrees = bearing;

    final target = _offsetAlongBearing(
      position,
      bearing,
      _data.cameraLookAheadMeters,
    );
    final zoom = (_data.followZoom ?? _zoom ?? _data.initialZoom)
        .clamp(kMapMinZoom, kMapMaxZoom)
        .toDouble();
    final tilt = _data.followTilt.clamp(0.0, 60.0).toDouble();

    _animatingCamera = true;
    try {
      await controller.animateCamera(
        ml.CameraUpdate.newCameraPosition(
          ml.CameraPosition(
            target: _toMapLatLng(target),
            bearing: bearing,
            tilt: tilt,
            zoom: zoom,
          ),
        ),
        duration: const Duration(milliseconds: 550),
      );
      _cameraTiltDegrees = tilt;
    } finally {
      _animatingCamera = false;
    }
  }

  Future<void> _centerOn(
    geo.LatLng target, {
    double? zoom,
    double? bearing,
    double? tilt,
  }) async {
    final controller = _controller;
    if (controller == null) return;
    final targetZoom = (zoom ?? _zoom ?? _data.initialZoom)
        .clamp(kMapMinZoom, kMapMaxZoom)
        .toDouble();
    final targetBearing = _normalizeBearing(bearing ?? _cameraBearingDegrees);
    final targetTilt = (tilt ?? _cameraTiltDegrees).clamp(0.0, 60.0).toDouble();
    _cameraBearingDegrees = targetBearing;
    _cameraTiltDegrees = targetTilt;
    _followInitialized = false;
    await controller.animateCamera(
      ml.CameraUpdate.newCameraPosition(
        ml.CameraPosition(
          target: _toMapLatLng(target),
          bearing: targetBearing,
          tilt: targetTilt,
          zoom: targetZoom,
        ),
      ),
      duration: const Duration(milliseconds: 400),
    );
  }

  Future<void> _zoomBy(double delta) async {
    final controller = _controller;
    if (controller == null) return;
    final current = _zoom ?? _data.initialZoom;
    final next = (current + delta).clamp(kMapMinZoom, kMapMaxZoom).toDouble();
    await controller.animateCamera(
      ml.CameraUpdate.zoomTo(next),
      duration: const Duration(milliseconds: 220),
    );
  }

  Future<void> _resetNorth({bool resetTilt = false, double? zoom}) async {
    final controller = _controller;
    if (controller == null) return;
    final camera = controller.cameraPosition;
    final target =
        camera?.target ??
        (_data.position != null
            ? _toMapLatLng(_data.position!)
            : _data.destination != null
            ? _toMapLatLng(_data.destination!)
            : null);
    if (target == null) return;
    final targetZoom = (zoom ?? camera?.zoom ?? _data.initialZoom)
        .clamp(kMapMinZoom, kMapMaxZoom)
        .toDouble();
    final targetTilt = resetTilt ? 0.0 : _cameraTiltDegrees;
    _cameraBearingDegrees = 0;
    _cameraTiltDegrees = targetTilt;
    _followInitialized = false;
    await controller.animateCamera(
      ml.CameraUpdate.newCameraPosition(
        ml.CameraPosition(
          target: target,
          bearing: 0,
          tilt: targetTilt,
          zoom: targetZoom,
        ),
      ),
      duration: const Duration(milliseconds: 420),
    );
  }

  Future<void> _fitPoints(List<geo.LatLng> points) async {
    final controller = _controller;
    if (controller == null || points.length < 2) return;
    var minLat = points.first.latitude;
    var maxLat = points.first.latitude;
    var minLng = points.first.longitude;
    var maxLng = points.first.longitude;
    for (final point in points.skip(1)) {
      minLat = point.latitude < minLat ? point.latitude : minLat;
      maxLat = point.latitude > maxLat ? point.latitude : maxLat;
      minLng = point.longitude < minLng ? point.longitude : minLng;
      maxLng = point.longitude > maxLng ? point.longitude : maxLng;
    }
    await controller.animateCamera(
      ml.CameraUpdate.newLatLngBounds(
        ml.LatLngBounds(
          southwest: ml.LatLng(minLat, minLng),
          northeast: ml.LatLng(maxLat, maxLng),
        ),
        left: 48,
        top: 48,
        right: 48,
        bottom: 48,
      ),
      duration: const Duration(milliseconds: 450),
    );
  }

  void _onCameraMove(ml.CameraPosition cameraPosition) {
    _zoom = cameraPosition.zoom;
    _cameraBearingDegrees = _normalizeBearing(cameraPosition.bearing);
    _cameraTiltDegrees = cameraPosition.tilt;
    widget.config.callbacks.onCameraChanged?.call(
      _cameraBearingDegrees,
      cameraPosition.zoom,
      cameraPosition.tilt,
    );
  }

  void _onCameraMoveStarted(ml.CameraMoveReason reason) {
    if (reason != ml.CameraMoveReason.gesture) return;
    _followInitialized = false;
    widget.config.callbacks.onGesture();
  }

  @override
  Widget build(BuildContext context) {
    final initialCenter =
        _data.position ?? _data.destination ?? const geo.LatLng(20, 0);
    final following = _data.followPosition;
    return ml.MapLibreMap(
      key: ValueKey<String>(
        '${widget.config.retryToken}:${widget.config.data.styleUrl}',
      ),
      styleString: widget.config.data.styleUrl,
      initialCameraPosition: ml.CameraPosition(
        target: _toMapLatLng(initialCenter),
        bearing: following ? (_data.cameraBearingDeg ?? 0) : 0,
        tilt: following ? _data.followTilt : 0,
        zoom: _data.initialZoom.clamp(kMapMinZoom, kMapMaxZoom).toDouble(),
      ),
      minMaxZoomPreference: const ml.MinMaxZoomPreference(
        kMapMinZoom,
        kMapMaxZoom,
      ),
      scrollGesturesEnabled: true,
      zoomGesturesEnabled: true,
      rotateGesturesEnabled: true,
      tiltGesturesEnabled: true,
      compassEnabled: false,
      logoEnabled: false,
      attributionEnabled: false,
      trackCameraPosition: true,
      foregroundLoadColor: _data.styleUrl == kOpenFreeMapLibertyStyle
          ? const Color(0xFFF3F6F9)
          : AdventureColors.graphite,
      onMapCreated: _onMapCreated,
      onStyleLoadedCallback: _onStyleLoaded,
      onCameraMove: _onCameraMove,
      onCameraMoveStarted: _onCameraMoveStarted,
      onMapLongClick: widget.config.expanded
          ? (_, coordinates) {
              widget.config.callbacks.onLongPress?.call(
                geo.LatLng(coordinates.latitude, coordinates.longitude),
              );
            }
          : null,
    );
  }
}

ml.LatLng _toMapLatLng(geo.LatLng point) =>
    ml.LatLng(point.latitude, point.longitude);

String _hex(Color color) {
  final value = color.toARGB32() & 0xFFFFFF;
  return '#${value.toRadixString(16).padLeft(6, '0')}';
}

double _normalizeBearing(double value) {
  final normalized = value % 360;
  return normalized < 0 ? normalized + 360 : normalized;
}

double _smoothBearing(double current, double target, double alpha) {
  final delta = ((target - current + 540) % 360) - 180;
  if (delta.abs() < 0.05) return _normalizeBearing(target);
  return _normalizeBearing(current + delta * alpha);
}

geo.LatLng _offsetAlongBearing(
  geo.LatLng origin,
  double bearingDeg,
  double distanceMeters,
) {
  const earthRadiusMeters = 6371000.0;
  final angularDistance = distanceMeters / earthRadiusMeters;
  final bearing = bearingDeg * math.pi / 180;
  final latitude = origin.latitude * math.pi / 180;
  final longitude = origin.longitude * math.pi / 180;

  final targetLatitude = math.asin(
    math.sin(latitude) * math.cos(angularDistance) +
        math.cos(latitude) * math.sin(angularDistance) * math.cos(bearing),
  );
  final targetLongitude =
      longitude +
      math.atan2(
        math.sin(bearing) * math.sin(angularDistance) * math.cos(latitude),
        math.cos(angularDistance) -
            math.sin(latitude) * math.sin(targetLatitude),
      );

  return geo.LatLng(
    targetLatitude * 180 / math.pi,
    targetLongitude * 180 / math.pi,
  );
}
