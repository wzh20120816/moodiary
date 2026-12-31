import 'package:latlong2/latlong.dart';
import 'package:moodiary_editor/src/data/geo_repository.dart';
import 'package:moodiary_editor/src/data/qweather_config.dart';
import 'package:moodiary_http/moodiary_http.dart';
import 'package:moodiary_models/moodiary_models.dart';
import 'package:mui/mui.dart';

typedef WeatherResult = ({DiaryWeather? weather, GeoFailure? failure});

class WeatherRepository {
  WeatherRepository(this._http);

  final IHttpClient _http;

  Future<WeatherResult> getWeather({
    required Locale locale,
    required LatLng coords,
    bool Function()? isCurrent,
  }) async {
    final credentials = await qweatherCredentials();
    if (credentials == null) {
      return (weather: null, failure: GeoFailure.notConfigured);
    }
    if (isCurrent?.call() == false) {
      return (weather: null, failure: GeoFailure.lookupFailed);
    }
    // QWeather retired the v7 "weather/now" endpoint; the current API is
    // GET /weather/v1/current/{latitude}/{longitude} with an API key header.
    final lat = coords.latitude.toStringAsFixed(2);
    final lon = coords.longitude.toStringAsFixed(2);
    final res = await _http.get(
      'https://${credentials.host}/weather/v1/current/$lat/$lon',
      query: {'localTime': 'true', 'lang': locale.languageCode},
      headers: {'X-QW-Api-Key': credentials.key},
    );
    final data = res.data as Map<String, dynamic>;
    final condition = data['condition'];
    final icon = condition is Map ? condition['code']?.toString() : null;
    final text = condition is Map ? condition['text']?.toString() : null;
    if (icon == null || text == null) {
      return (weather: null, failure: GeoFailure.lookupFailed);
    }
    final temperature = data['temperature'];
    final value = temperature is Map ? temperature['value'] : null;
    final temp = value is num
        ? value.round().toString()
        : value?.toString();
    return (
      weather: DiaryWeather(icon: icon, temp: temp, text: text),
      failure: null,
    );
  }
}
