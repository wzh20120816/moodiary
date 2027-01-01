import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/src/amap.g.dart',
    dartPackageName: 'moodiary_native',
    kotlinOut: 'android/src/main/kotlin/cn/yooss/moodiary_native/Amap.g.kt',
    kotlinOptions: KotlinOptions(
      package: 'cn.yooss.moodiary_native',
      includeErrorClass: false,
    ),
  ),
)
class AmapPoint {
  AmapPoint({required this.latitude, required this.longitude});
  double latitude;
  double longitude;
}

class AmapMarkerPoint {
  AmapMarkerPoint({
    required this.id,
    required this.latitude,
    required this.longitude,
  });
  String id;
  double latitude;
  double longitude;
}

class AmapMarkerPosition {
  AmapMarkerPosition({required this.id, required this.x, required this.y});
  String id;
  double x;
  double y;
}

class AmapCircle {
  AmapCircle({
    required this.latitude,
    required this.longitude,
    required this.radius,
    required this.fillColor,
    required this.strokeColor,
    required this.strokeWidth,
  });
  double latitude;
  double longitude;
  double radius;
  int fillColor;
  int strokeColor;
  double strokeWidth;
}

class AmapPolyline {
  AmapPolyline({
    required this.points,
    required this.color,
    required this.width,
  });
  List<AmapPoint> points;
  int color;
  double width;
}

class AmapCamera {
  AmapCamera({
    required this.latitude,
    required this.longitude,
    required this.zoom,
    required this.byGesture,
    required this.markers,
  });
  double latitude;
  double longitude;
  double zoom;
  bool byGesture;
  List<AmapMarkerPosition> markers;
}

/// The native AMap view only draws the basemap and overlays. Markers stay in
/// Flutter and are positioned from [AmapCamera.markers], in logical pixels.
@HostApi()
abstract class AmapSdkApi {
  bool isConfigured();

  List<AmapMarkerPosition> setMarkers(
    int viewId,
    List<AmapMarkerPoint> markers,
  );

  void setOverlays(
    int viewId,
    List<AmapCircle> circles,
    List<AmapPolyline> polylines,
  );

  void moveCamera(int viewId, double latitude, double longitude, double zoom);

  void animateCamera(
    int viewId,
    double latitude,
    double longitude,
    double zoom,
    int durationMillis,
  );

  void setInteractive(int viewId, bool interactive);

  void setDarkMode(int viewId, bool dark);
}

@FlutterApi()
abstract class AmapMapEvents {
  void onMapReady();

  void onCameraChange(AmapCamera camera);
}
