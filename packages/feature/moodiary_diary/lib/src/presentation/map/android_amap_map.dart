import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:latlong2/latlong.dart';
import 'package:moodiary_native/moodiary_native.dart';

const _amapViewType = 'cn.yooss.moodiary/amap';

class AmapMapController {
  _AmapMapViewState? _state;

  bool get isReady => _state?._ready ?? false;

  LatLng? get center => _state?._center;

  double? get zoom => _state?._camera?.zoom;

  bool move(LatLng center, double zoom) =>
      _state?._moveCamera(center, zoom) ?? false;

  bool animateTo(LatLng center, double zoom, Duration duration) =>
      _state?._animateCamera(center, zoom, duration) ?? false;
}

/// Android 3D AMap basemap with Flutter-drawn markers on top. The native
/// view handles the map, circles and polylines; marker widgets stay in Flutter
/// and receive their projected positions from native camera events.
class AmapMapView extends StatefulWidget {
  final LatLng initialCenter;
  final double initialZoom;
  final bool dark;
  final bool interactive;
  final bool privacyAccepted;
  final List<AmapMarkerPoint> markers;
  final List<AmapCircle> circles;
  final List<AmapPolyline> polylines;
  final Size markerSize;
  final Widget Function(BuildContext context, String id)? markerBuilder;
  final AmapMapController? controller;
  final ValueChanged<AmapCamera>? onCamera;
  final VoidCallback? onReady;

  const AmapMapView({
    super.key,
    required this.initialCenter,
    required this.initialZoom,
    required this.privacyAccepted,
    this.dark = false,
    this.interactive = true,
    this.markers = const [],
    this.circles = const [],
    this.polylines = const [],
    this.markerSize = const Size(44, 44),
    this.markerBuilder,
    this.controller,
    this.onCamera,
    this.onReady,
  });

  @override
  State<AmapMapView> createState() => _AmapMapViewState();
}

class _AmapMapViewState extends State<AmapMapView> {
  final _api = AmapSdkApi();
  final _events = <int, _AmapEvents>{};
  int? _viewId;
  bool _ready = false;
  AmapCamera? _camera;
  List<AmapMarkerPosition> _positions = const [];
  String? _sentMarkers;
  String? _sentCircles;
  String? _sentPolylines;
  bool? _sentDark;
  bool? _sentInteractive;

  LatLng? get _center =>
      _camera == null ? null : LatLng(_camera!.latitude, _camera!.longitude);

  @override
  void initState() {
    super.initState();
    widget.controller?._state = this;
  }

  @override
  void didUpdateWidget(covariant AmapMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      if (oldWidget.controller?._state == this) {
        oldWidget.controller?._state = null;
      }
      widget.controller?._state = this;
    }
    _sync();
  }

  @override
  void dispose() {
    if (widget.controller?._state == this) widget.controller?._state = null;
    final id = _viewId;
    if (id != null) {
      AmapMapEvents.setUp(null, messageChannelSuffix: _suffix(id));
      _events.remove(id);
    }
    super.dispose();
  }

  static String _suffix(int id) => 'amap$id';

  static String _markerSignature(List<AmapMarkerPoint> markers) =>
      markers.map((m) => '${m.id}:${m.latitude}:${m.longitude}').join('|');

  static String _circleSignature(List<AmapCircle> circles) => circles
      .map(
        (c) =>
            '${c.latitude}:${c.longitude}:${c.radius}:${c.fillColor}:'
            '${c.strokeColor}:${c.strokeWidth}',
      )
      .join('|');

  static String _polylineSignature(List<AmapPolyline> polylines) => polylines
      .map(
        (p) =>
            '${p.color}:${p.width}:${p.points.map((e) => '${e.latitude},${e.longitude}').join(';')}',
      )
      .join('|');

  void _onPlatformViewCreated(int id) {
    if (!mounted || _viewId != null) return;
    _viewId = id;
    final events = _AmapEvents(this, id);
    _events[id] = events;
    AmapMapEvents.setUp(events, messageChannelSuffix: _suffix(id));
    _sync(force: true);
  }

  void _sync({bool force = false}) {
    final id = _viewId;
    if (id == null) return;

    final markerSignature = _markerSignature(widget.markers);
    if (force || markerSignature != _sentMarkers) {
      _sentMarkers = markerSignature;
      _fetchMarkers(id, markerSignature);
    }

    final circleSignature = _circleSignature(widget.circles);
    final polylineSignature = _polylineSignature(widget.polylines);
    if (force ||
        circleSignature != _sentCircles ||
        polylineSignature != _sentPolylines) {
      _sentCircles = circleSignature;
      _sentPolylines = polylineSignature;
      _ignore(_api.setOverlays(id, widget.circles, widget.polylines));
    }

    if (force || widget.dark != _sentDark) {
      _sentDark = widget.dark;
      _ignore(_api.setDarkMode(id, widget.dark));
    }

    if (force || widget.interactive != _sentInteractive) {
      _sentInteractive = widget.interactive;
      _ignore(_api.setInteractive(id, widget.interactive));
    }
  }

  Future<void> _fetchMarkers(int id, String signature) async {
    List<AmapMarkerPosition> result = const [];
    try {
      result = await _api.setMarkers(id, widget.markers);
    } catch (_) {
      // A destroyed platform view may reject the call.
    }
    if (!mounted || _viewId != id || _sentMarkers != signature) return;
    setState(() => _positions = result);
  }

  Future<void> _ignore(Future<void> future) async {
    try {
      await future;
    } catch (_) {
      // A destroyed platform view may reject the call.
    }
  }

  void _handleReady() {
    if (!mounted) return;
    _ready = true;
    _sync(force: true);
    widget.onReady?.call();
  }

  void _handleCamera(AmapCamera camera) {
    if (!mounted) return;
    setState(() {
      _camera = camera;
      _positions = camera.markers;
    });
    widget.onCamera?.call(camera);
  }

  bool _moveCamera(LatLng center, double zoom) {
    final id = _viewId;
    if (id == null || !_ready) return false;
    _ignore(_api.moveCamera(id, center.latitude, center.longitude, zoom));
    return true;
  }

  bool _animateCamera(LatLng center, double zoom, Duration duration) {
    final id = _viewId;
    if (id == null || !_ready) return false;
    _ignore(
      _api.animateCamera(
        id,
        center.latitude,
        center.longitude,
        zoom,
        duration.inMilliseconds,
      ),
    );
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final markerIds = {for (final m in widget.markers) m.id};
    final builder = widget.markerBuilder;
    final markers = builder == null
        ? const <Widget>[]
        : [
            for (final position in _positions)
              if (markerIds.contains(position.id))
                Positioned(
                  left: position.x - widget.markerSize.width / 2,
                  top: position.y - widget.markerSize.height / 2,
                  width: widget.markerSize.width,
                  height: widget.markerSize.height,
                  child: builder(context, position.id),
                ),
          ];

    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        AndroidView(
          viewType: _amapViewType,
          creationParams: {
            'lat': widget.initialCenter.latitude,
            'lng': widget.initialCenter.longitude,
            'zoom': widget.initialZoom,
            'dark': widget.dark,
            'interactive': widget.interactive,
            'privacyAccepted': widget.privacyAccepted,
          },
          creationParamsCodec: const StandardMessageCodec(),
          onPlatformViewCreated: _onPlatformViewCreated,
        ),
        ...markers,
      ],
    );
  }
}

class _AmapEvents implements AmapMapEvents {
  final _AmapMapViewState _state;
  final int _id;

  _AmapEvents(this._state, this._id);

  @override
  void onMapReady() {
    if (_state._viewId == _id) _state._handleReady();
  }

  @override
  void onCameraChange(AmapCamera camera) {
    if (_state._viewId == _id) _state._handleCamera(camera);
  }
}
