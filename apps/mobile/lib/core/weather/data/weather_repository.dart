import 'package:atlas_api/atlas_api.dart' show WeatherResponseWeather;

import '../../network/api_client.dart';
import '../domain/weather.dart';
import 'location.dart';

/// GET /api/v1/weather/current — only ever with a [RoundedLocation].
class WeatherRepository {
  WeatherRepository(this._client);
  final AtlasApiClient _client;

  Future<Weather> current(RoundedLocation location) async => _weatherOf(
    (await _client.call((api) => api.getWeatherApi().getCurrentWeather(lat: location.lat, lon: location.lon))).weather,
  );

  static Weather _weatherOf(WeatherResponseWeather w) => Weather(
    temperature: w.temperature,
    feelsLike: w.feelsLike,
    condition: w.condition,
    conditionLabel: w.conditionLabel,
    precipitationProbability: w.precipitationProbability,
    humidity: w.humidity,
    windSpeed: w.windSpeed,
    uvIndex: w.uvIndex,
    source: w.source_,
    fetchedAt: w.fetchedAt,
    cached: w.cached,
  );
}
