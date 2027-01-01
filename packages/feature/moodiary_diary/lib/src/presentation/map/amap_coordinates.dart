import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

/// Keeps the app's WGS-84 coordinates compatible with AMap's GCJ-02 basemap.
abstract final class AmapCoordinates {
  static const double _a = 6378245;
  static const double _ee = 0.00669342162296594323;

  /// Converts WGS-84 to GCJ-02; coordinates outside the GCJ-02 bounds stay
  /// unchanged.
  static LatLng wgs84ToGcj02(LatLng point) {
    if (_outOfChina(point)) return point;

    var dLat = _offsetLatitude(point.longitude - 105, point.latitude - 35);
    var dLng = _offsetLongitude(point.longitude - 105, point.latitude - 35);
    final radLat = point.latitude / 180 * math.pi;
    var magic = math.sin(radLat);
    magic = 1 - _ee * magic * magic;
    final sqrtMagic = math.sqrt(magic);
    dLat = (dLat * 180) / ((_a * (1 - _ee)) / (magic * sqrtMagic) * math.pi);
    dLng = (dLng * 180) / (_a / sqrtMagic * math.cos(radLat) * math.pi);
    return LatLng(point.latitude + dLat, point.longitude + dLng);
  }

  /// Converts GCJ-02 back to WGS-84; coordinates outside the GCJ-02 bounds
  /// stay unchanged.
  static LatLng gcj02ToWgs84(LatLng point) {
    if (_outOfChina(point)) return point;

    var result = point;
    for (var i = 0; i < 5; i++) {
      final gcj = wgs84ToGcj02(result);
      result = LatLng(
        result.latitude - (gcj.latitude - point.latitude),
        result.longitude - (gcj.longitude - point.longitude),
      );
    }
    return result;
  }

  static bool _outOfChina(LatLng point) =>
      point.longitude < 72.004 ||
      point.longitude > 137.8347 ||
      point.latitude < 0.8293 ||
      point.latitude > 55.8271;

  static double _offsetLatitude(double x, double y) {
    var result =
        -100 +
        2 * x +
        3 * y +
        0.2 * y * y +
        0.1 * x * y +
        0.2 * math.sqrt(x.abs());
    result +=
        (20 * math.sin(6 * x * math.pi) + 20 * math.sin(2 * x * math.pi)) *
        2 /
        3;
    result +=
        (20 * math.sin(y * math.pi) + 40 * math.sin(y / 3 * math.pi)) * 2 / 3;
    result +=
        (160 * math.sin(y / 12 * math.pi) + 320 * math.sin(y * math.pi / 30)) *
        2 /
        3;
    return result;
  }

  static double _offsetLongitude(double x, double y) {
    var result =
        300 + x + 2 * y + 0.1 * x * x + 0.1 * x * y + 0.1 * math.sqrt(x.abs());
    result +=
        (20 * math.sin(6 * x * math.pi) + 20 * math.sin(2 * x * math.pi)) *
        2 /
        3;
    result +=
        (20 * math.sin(x * math.pi) + 40 * math.sin(x / 3 * math.pi)) * 2 / 3;
    result +=
        (150 * math.sin(x / 12 * math.pi) + 300 * math.sin(x / 30 * math.pi)) *
        2 /
        3;
    return result;
  }
}
