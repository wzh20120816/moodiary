import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:moodiary_diary/src/presentation/map/amap_coordinates.dart';

void main() {
  group('AmapCoordinates', () {
    test('WGS84 转 GCJ02 与参考值一致', () {
      final converted = AmapCoordinates.wgs84ToGcj02(
        const LatLng(39.915, 116.404),
      );
      expect(converted.latitude, closeTo(39.91640428150164, 1e-8));
      expect(converted.longitude, closeTo(116.41024449916938, 1e-8));
    });

    test('GCJ02 转回 WGS84 后还原原坐标', () {
      const original = LatLng(26.8938, 112.5719);
      final roundTrip = AmapCoordinates.gcj02ToWgs84(
        AmapCoordinates.wgs84ToGcj02(original),
      );
      expect(roundTrip.latitude, closeTo(original.latitude, 1e-7));
      expect(roundTrip.longitude, closeTo(original.longitude, 1e-7));
    });

    test('境外坐标不做转换', () {
      const tokyo = LatLng(35.6762, 139.6503);
      final forward = AmapCoordinates.wgs84ToGcj02(tokyo);
      expect(forward.latitude, tokyo.latitude);
      expect(forward.longitude, tokyo.longitude);
      final backward = AmapCoordinates.gcj02ToWgs84(tokyo);
      expect(backward.latitude, tokyo.latitude);
      expect(backward.longitude, tokyo.longitude);
    });
  });
}
