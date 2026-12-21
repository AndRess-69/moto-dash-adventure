import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

import '../../core/theme/adventure_colors.dart';
import '../../domain/models/offline_map_region.dart';
import '../providers/offline_map_providers.dart';
import '../widgets/map/navigation_map.dart';

const _colombiaCenter = LatLng(4.5709, -74.2973);

class OfflineRegionPickerScreen extends ConsumerStatefulWidget {
  const OfflineRegionPickerScreen({super.key, this.initialCenter});

  final LatLng? initialCenter;

  @override
  ConsumerState<OfflineRegionPickerScreen> createState() =>
      _OfflineRegionPickerScreenState();
}

class _OfflineRegionPickerScreenState
    extends ConsumerState<OfflineRegionPickerScreen> {
  ml.MapLibreMapController? _mapController;
  LatLng? _southwest;
  LatLng? _northeast;
  final double _minZoom = 8;
  double _maxZoom = 14;
  bool _mapReady = false;
  bool _busy = false;
  Rect? _selectionRect;
  static const _minSelectionSize = 96.0;
  static const _handleSize = 34.0;

  LatLng get _initialCenter => widget.initialCenter ?? _colombiaCenter;

  Rect _defaultSelection(BoxConstraints constraints) => Rect.fromCenter(
    center: Offset(constraints.maxWidth / 2, constraints.maxHeight / 2),
    width: constraints.maxWidth * 0.74,
    height: constraints.maxHeight * 0.52,
  );

  Rect _clampSelection(Rect rect, BoxConstraints constraints) {
    if (constraints.maxWidth <= 0 || constraints.maxHeight <= 0) return rect;
    final width = rect.width
        .clamp(
          math.min(_minSelectionSize, constraints.maxWidth),
          constraints.maxWidth,
        )
        .toDouble();
    final height = rect.height
        .clamp(
          math.min(_minSelectionSize, constraints.maxHeight),
          constraints.maxHeight,
        )
        .toDouble();
    final left = rect.left
        .clamp(0.0, math.max(0.0, constraints.maxWidth - width))
        .toDouble();
    final top = rect.top
        .clamp(0.0, math.max(0.0, constraints.maxHeight - height))
        .toDouble();
    return Rect.fromLTWH(left, top, width, height);
  }

  void _moveSelection(DragUpdateDetails details, BoxConstraints constraints) {
    final current = _selectionRect;
    if (current == null) return;
    _updateSelectionRect(current.shift(details.delta), constraints);
  }

  void _resizeSelection(
    DragUpdateDetails details,
    BoxConstraints constraints, {
    required bool left,
    required bool top,
    required bool right,
    required bool bottom,
  }) {
    final current = _selectionRect;
    if (current == null) return;
    final delta = details.delta;
    var l = current.left;
    var t = current.top;
    var r = current.right;
    var b = current.bottom;
    final minSize = math.min(
      _minSelectionSize,
      math.min(constraints.maxWidth, constraints.maxHeight),
    );
    if (left) l = (l + delta.dx).clamp(0.0, r - minSize).toDouble();
    if (right) {
      r = (r + delta.dx).clamp(l + minSize, constraints.maxWidth).toDouble();
    }
    if (top) t = (t + delta.dy).clamp(0.0, b - minSize).toDouble();
    if (bottom) {
      b = (b + delta.dy).clamp(t + minSize, constraints.maxHeight).toDouble();
    }
    _updateSelectionRect(Rect.fromLTRB(l, t, r, b), constraints);
  }

  void _updateSelectionRect(Rect rect, BoxConstraints constraints) {
    setState(() {
      _selectionRect = _clampSelection(rect, constraints);
    });
  }

  void _commitSelection() {
    final rect = _selectionRect;
    if (rect != null) unawaited(_updateSelection(rect));
  }

  @override
  void dispose() {
    _mapController = null;
    super.dispose();
  }

  Future<void> _updateSelection(Rect rect) async {
    final controller = _mapController;
    if (controller == null) return;
    try {
      final sw = await controller.toLatLng(
        math.Point<double>(rect.left, rect.bottom),
      );
      final ne = await controller.toLatLng(
        math.Point<double>(rect.right, rect.top),
      );
      if (!mounted) return;
      setState(() {
        _southwest = LatLng(
          math.min(sw.latitude, ne.latitude),
          math.min(sw.longitude, ne.longitude),
        );
        _northeast = LatLng(
          math.max(sw.latitude, ne.latitude),
          math.max(sw.longitude, ne.longitude),
        );
      });
    } catch (_) {
      // La cámara aún no está disponible.
    }
  }

  OfflineDownloadEstimate? get _estimate {
    final sw = _southwest;
    final ne = _northeast;
    if (sw == null || ne == null) return null;
    return OfflineDownloadEstimator.estimateForBounds(
      southwest: sw,
      northeast: ne,
      minZoom: _minZoom,
      maxZoom: _maxZoom,
      styleCount: 2,
    );
  }

  Future<void> _download() async {
    final sw = _southwest;
    final ne = _northeast;
    final estimate = _estimate;
    if (sw == null || ne == null || estimate == null || !estimate.canDownload) {
      return;
    }
    setState(() => _busy = true);
    final centerLat = (sw.latitude + ne.latitude) / 2;
    final centerLon = (sw.longitude + ne.longitude) / 2;
    final error = await ref
        .read(offlineMapControllerProvider.notifier)
        .downloadBounds(
          southwest: sw,
          northeast: ne,
          minZoom: _minZoom,
          maxZoom: _maxZoom,
          name:
              'Zona ${centerLat.toStringAsFixed(2)}, '
              '${centerLon.toStringAsFixed(2)}',
        );
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(error ?? 'Descarga iniciada en estilo claro y oscuro.'),
      ),
    );
    if (error == null) Navigator.pop(context);
  }

  Future<void> _zoomBy(double delta) async {
    final controller = _mapController;
    if (controller == null) return;
    final current = controller.cameraPosition?.zoom ?? 6;
    final next = (current + delta).clamp(4.0, 15.0);
    await controller.animateCamera(
      ml.CameraUpdate.zoomTo(next),
      duration: const Duration(milliseconds: 220),
    );
  }

  @override
  Widget build(BuildContext context) {
    final estimate = _estimate;
    return Scaffold(
      backgroundColor: AdventureColors.graphite,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final rect = _clampSelection(
            _selectionRect ?? _defaultSelection(constraints),
            constraints,
          );
          _selectionRect = rect;
          return Stack(
            children: [
              Positioned.fill(
                child: ml.MapLibreMap(
                  styleString: kOpenFreeMapDarkStyle,
                  initialCameraPosition: ml.CameraPosition(
                    target: ml.LatLng(
                      _initialCenter.latitude,
                      _initialCenter.longitude,
                    ),
                    zoom: 6,
                  ),
                  minMaxZoomPreference: const ml.MinMaxZoomPreference(4, 15),
                  rotateGesturesEnabled: false,
                  tiltGesturesEnabled: false,
                  compassEnabled: false,
                  logoEnabled: false,
                  attributionEnabled: false,
                  onMapCreated: (controller) {
                    _mapController = controller;
                  },
                  onStyleLoadedCallback: () {
                    _mapReady = true;
                    unawaited(_updateSelection(_selectionRect ?? rect));
                  },
                  onCameraIdle: () =>
                      unawaited(_updateSelection(_selectionRect ?? rect)),
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: _SelectionPainter(rect: rect)),
                ),
              ),
              Positioned.fromRect(
                rect: rect,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onPanUpdate: (details) =>
                      _moveSelection(details, constraints),
                  onPanEnd: (_) => _commitSelection(),
                ),
              ),
              Positioned(
                left: rect.left - _handleSize / 2,
                top: rect.top - _handleSize / 2,
                child: _ResizeHandle(
                  onPanUpdate: (details) => _resizeSelection(
                    details,
                    constraints,
                    left: true,
                    top: true,
                    right: false,
                    bottom: false,
                  ),
                  onPanEnd: _commitSelection,
                ),
              ),
              Positioned(
                left: rect.right - _handleSize / 2,
                top: rect.top - _handleSize / 2,
                child: _ResizeHandle(
                  onPanUpdate: (details) => _resizeSelection(
                    details,
                    constraints,
                    left: false,
                    top: true,
                    right: true,
                    bottom: false,
                  ),
                  onPanEnd: _commitSelection,
                ),
              ),
              Positioned(
                left: rect.left - _handleSize / 2,
                top: rect.bottom - _handleSize / 2,
                child: _ResizeHandle(
                  onPanUpdate: (details) => _resizeSelection(
                    details,
                    constraints,
                    left: true,
                    top: false,
                    right: false,
                    bottom: true,
                  ),
                  onPanEnd: _commitSelection,
                ),
              ),
              Positioned(
                left: rect.right - _handleSize / 2,
                top: rect.bottom - _handleSize / 2,
                child: _ResizeHandle(
                  onPanUpdate: (details) => _resizeSelection(
                    details,
                    constraints,
                    left: false,
                    top: false,
                    right: true,
                    bottom: true,
                  ),
                  onPanEnd: _commitSelection,
                ),
              ),
              if (!_mapReady)
                const Positioned.fill(
                  child: ColoredBox(
                    color: Colors.black54,
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          IconButton.filledTonal(
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.close),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'SELECCIONAR ZONA OFFLINE',
                              style: TextStyle(
                                color: AdventureColors.white,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.1,
                              ),
                            ),
                          ),
                          _ZoomButton(
                            icon: Icons.add,
                            onTap: () => unawaited(_zoomBy(1)),
                          ),
                          const SizedBox(width: 6),
                          _ZoomButton(
                            icon: Icons.remove,
                            onTap: () => unawaited(_zoomBy(-1)),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AdventureColors.graphite.withValues(
                            alpha: 0.94,
                          ),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AdventureColors.cyan.withValues(alpha: .35),
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'Mueve y amplía el mapa hasta encuadrar la zona. '
                              'El rectángulo no depende del GPS.',
                              style: TextStyle(
                                color: AdventureColors.soft,
                                fontSize: 11,
                              ),
                            ),
                            if (_southwest != null && _northeast != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                'SW ${_southwest!.latitude.toStringAsFixed(3)}, '
                                '${_southwest!.longitude.toStringAsFixed(3)} · '
                                'NE ${_northeast!.latitude.toStringAsFixed(3)}, '
                                '${_northeast!.longitude.toStringAsFixed(3)}',
                                style: const TextStyle(
                                  color: AdventureColors.muted,
                                  fontSize: 9,
                                ),
                              ),
                            ],
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                const Text(
                                  'Zoom máximo',
                                  style: TextStyle(
                                    color: AdventureColors.white,
                                    fontSize: 11,
                                  ),
                                ),
                                Expanded(
                                  child: Slider(
                                    value: _maxZoom,
                                    min: 12,
                                    max: 14,
                                    divisions: 2,
                                    label: _maxZoom.round().toString(),
                                    activeColor: AdventureColors.cyan,
                                    onChanged: (value) =>
                                        setState(() => _maxZoom = value),
                                  ),
                                ),
                                Text(
                                  _maxZoom.round().toString(),
                                  style: const TextStyle(
                                    color: AdventureColors.cyan,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              estimate == null
                                  ? 'Calculando teselas…'
                                  : '${estimate.tileLabel} · '
                                        '${estimate.sizeLabel} · claro + oscuro',
                              style: TextStyle(
                                color: estimate?.canDownload ?? false
                                    ? AdventureColors.cyan
                                    : AdventureColors.orange,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (estimate != null && !estimate.canDownload)
                              const Text(
                                'Reduce el área o el zoom máximo para respetar '
                                'el límite de 3000 teselas / 50 MB.',
                                style: TextStyle(
                                  color: AdventureColors.orange,
                                  fontSize: 9,
                                ),
                              ),
                            const SizedBox(height: 8),
                            FilledButton.icon(
                              onPressed:
                                  !_busy &&
                                      (estimate?.canDownload ?? false) &&
                                      _southwest != null
                                  ? _download
                                  : null,
                              icon: _busy
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.download),
                              label: const Text('DESCARGAR ZONA'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ZoomButton extends StatelessWidget {
  const _ZoomButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AdventureColors.graphiteLight,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(icon, color: AdventureColors.cyan),
        ),
      ),
    );
  }
}

class _ResizeHandle extends StatelessWidget {
  const _ResizeHandle({required this.onPanUpdate, required this.onPanEnd});

  final ValueChanged<DragUpdateDetails> onPanUpdate;
  final VoidCallback onPanEnd;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanUpdate: onPanUpdate,
      onPanEnd: (_) => onPanEnd(),
      child: SizedBox(
        width: 34,
        height: 34,
        child: Center(
          child: Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              color: AdventureColors.cyan,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: AdventureColors.graphite, width: 2),
              boxShadow: const [
                BoxShadow(color: Colors.black45, blurRadius: 4),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SelectionPainter extends CustomPainter {
  const _SelectionPainter({required this.rect});

  final Rect rect;

  @override
  void paint(Canvas canvas, Size size) {
    final outside = ui.Path.combine(
      ui.PathOperation.difference,
      ui.Path()..addRect(Offset.zero & size),
      ui.Path()..addRect(rect),
    );
    canvas.drawPath(
      outside,
      Paint()..color = Colors.black.withValues(alpha: 0.36),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = AdventureColors.cyan,
    );
  }

  @override
  bool shouldRepaint(covariant _SelectionPainter oldDelegate) =>
      oldDelegate.rect != rect;
}
